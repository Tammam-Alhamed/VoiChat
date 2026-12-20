import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart' as record;

bool get supportsChatWaveforms =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS);

enum ChatVoicePhase { idle, starting, recording, finishing, discarding }

String formatChatVoiceTime(Duration duration) {
  final minutes = duration.inMinutes.toString().padLeft(2, '0');
  final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

class ChatVoiceDraft {
  const ChatVoiceDraft(this.path, this.duration, this.waveform);

  final String path;
  final Duration duration;
  final List<double> waveform;
}

class ChatVoiceRecorder extends ChangeNotifier {
  ChatVoiceRecorder({required this.onError});

  final ValueChanged<String> onError;
  static const limit = Duration(minutes: 5);
  static const _recorderTimeout = Duration(seconds: 5);
  static const _permissionTimeout = Duration(seconds: 45);
  static const _androidCapture = MethodChannel('com.voi.chat/chat_voice');
  // audio_waveforms shares one native recorder across its Dart controllers.
  static bool _waveformStopFailed = false;
  // record serializes native calls app-wide. A new controller cannot bypass a
  // timed-out native call, so use the other recorder until it settles.
  static Future<void>? _recordRecovery;
  RecorderController? _waveformRecorder;
  record.AudioRecorder? _fallback;
  final _amplitudeSamples = <double>[];
  final _amplitudeWaveform = ValueNotifier<int>(0);
  StreamSubscription<record.Amplitude>? _fallbackAmplitude;
  Timer? _androidAmplitudeTimer;
  bool _readingAndroidAmplitude = false;
  final _clock = Stopwatch();
  Timer? _ticker;
  Future<void>? _operation;
  String? _capturePath;
  bool _disposed = false;

  ChatVoicePhase _phase = ChatVoicePhase.idle;
  ChatVoiceDraft? _draft;

  ChatVoicePhase get phase => _phase;
  ChatVoiceDraft? get draft => _draft;
  Duration get elapsed => _clock.elapsed;
  bool get _usesAndroidCapture =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  RecorderController? get _recordingWaveformController =>
      _usesAndroidCapture ? null : _waveformRecorder;
  Listenable get waveformChanges =>
      _recordingWaveformController ?? _amplitudeWaveform;

  List<double> readWaveformSamples() =>
      _recordingWaveformController?.waveData ?? _amplitudeSamples;

  Future<void> start({
    required AsyncCallback prepare,
    required ValueGetter<bool> canCapture,
  }) async {
    // A tap during discard can start a new take once the microphone is free.
    // Recheck the state after the wait so rapid taps start only one take.
    if (_phase == ChatVoicePhase.discarding) await _operation;
    if (_disposed ||
        _phase != ChatVoicePhase.idle ||
        _draft != null ||
        !canCapture()) {
      return;
    }
    _clock.reset();
    _amplitudeSamples.clear();
    _setPhase(ChatVoicePhase.starting);
    await (_operation = _start(prepare, canCapture));
  }

  Future<void> _start(AsyncCallback prepare, ValueGetter<bool> canCapture) async {
    try {
      await prepare();
      if (_disposed || !canCapture()) return;

      final useWaveforms = supportsChatWaveforms && !_waveformStopFailed;
      final needsWaveformController = _usesAndroidCapture || useWaveforms;
      if (!needsWaveformController) {
        _waveformRecorder?.dispose();
        _waveformRecorder = null;
        if (_recordRecovery != null) {
          throw StateError('Voice recorder is still recovering');
        }
      }
      final waveforms = needsWaveformController
          ? _waveformRecorder ??= RecorderController()
          : null;
      final fallback = waveforms == null
          ? _fallback ??= record.AudioRecorder()
          : null;
      final permission = waveforms == null
          ? fallback!.hasPermission()
          : waveforms.checkPermission();
      final allowed = await permission.timeout(
        _permissionTimeout,
        onTimeout: () {
          if (fallback != null) _recoverRecord(fallback, permission);
          return false;
        },
      );
      if (_disposed || !canCapture()) return;
      if (!allowed) {
        onError('chat_voice_permission');
        return;
      }
      final temp = await getTemporaryDirectory().timeout(_recorderTimeout);
      if (_disposed || !canCapture()) return;
      final path =
          '${temp.path}/voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
      _capturePath = path;
      if (_usesAndroidCapture) {
        final start = _androidCommand<void>('start', path);
        await start.timeout(
          _recorderTimeout,
          onTimeout: () {
            _capturePath = null;
            unawaited(_discardLateAndroidCapture(path));
            throw TimeoutException('Voice recorder did not start');
          },
        );
        if (!_disposed) {
          _androidAmplitudeTimer = Timer.periodic(
            const Duration(milliseconds: 80),
            (_) => unawaited(_sampleAndroid(path)),
          );
        }
      } else if (waveforms == null) {
        final start = fallback!.start(
          const record.RecordConfig(
            encoder: record.AudioEncoder.aacLc,
            sampleRate: 44100,
            numChannels: 1,
            bitRate: 128000,
          ),
          path: path,
        );
        await start.timeout(
          _recorderTimeout,
          onTimeout: () {
            _capturePath = null;
            _recoverRecord(fallback, start, capturePath: path);
            throw TimeoutException('Voice recorder did not start');
          },
        );
        if (!_disposed) {
          _fallbackAmplitude = fallback
              .onAmplitudeChanged(const Duration(milliseconds: 80))
              .listen(_onFallbackAmplitude, onError: (Object _) {});
        }
      } else {
        final start = waveforms.record(path: path);
        await start.timeout(
          _recorderTimeout,
          onTimeout: () {
            _capturePath = null;
            _waveformRecorder = null;
            _waveformStopFailed = true;
            unawaited(
              _releaseAfterStop(start, path, () async {
                await waveforms.stop().timeout(_recorderTimeout);
                waveforms.dispose();
              }),
            );
            throw TimeoutException('Voice recorder did not start');
          },
        );
        if (!waveforms.isRecording) {
          throw StateError('Voice recorder did not start');
        }
      }
      if (_disposed) return;
      _clock.start();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (elapsed >= limit) {
          unawaited(finish());
        } else if (!_disposed) {
          notifyListeners();
        }
      });
      _setPhase(ChatVoicePhase.recording);
    } catch (_) {
      await _stopAndDeleteCapture();
      if (!_disposed) onError('chat_voice_record_failed');
    } finally {
      if (!_disposed && _phase == ChatVoicePhase.starting) {
        _setPhase(ChatVoicePhase.idle);
      }
    }
  }

  Future<void> finishWhenReady() async {
    if (_phase == ChatVoicePhase.starting) await _operation;
    await finish();
  }

  Future<void> finish({bool discard = false}) async {
    if (_disposed || phase != ChatVoicePhase.recording) return;
    _ticker?.cancel();
    _clock.stop();
    _stopAmplitudeSampling();
    _setPhase(discard ? ChatVoicePhase.discarding : ChatVoicePhase.finishing);
    await (_operation = _finish(discard));
  }

  Future<void> _finish(bool discard) async {
    final capturePath = _capturePath;
    _capturePath = null;
    final waveforms = _recordingWaveformController;
    final samples = discard
        ? const <double>[]
        : _previewSamples(readWaveformSamples());
    try {
      final path = await _stopNative(
        discard: discard,
        capturePath: capturePath,
      );
      if (_disposed || discard) return;
      if (path == null ||
          await File(path).length().timeout(_recorderTimeout) == 0) {
        throw StateError('Voice recording is empty');
      }
      if (_disposed) return;
      final duration = waveforms?.recordedDuration ?? Duration.zero;
      _draft = ChatVoiceDraft(
        path,
        duration > Duration.zero ? duration : elapsed,
        samples,
      );
    } catch (_) {
      if (!_disposed && !discard) onError('chat_voice_record_failed');
    } finally {
      if (_draft == null) unawaited(_deleteFile(capturePath));
      _setPhase(ChatVoicePhase.idle);
    }
  }

  ChatVoiceDraft? takeDraft() {
    final draft = _draft;
    if (draft == null) return null;
    _draft = null;
    if (!_disposed) notifyListeners();
    return draft;
  }

  Future<void> discardDraft() => _deleteFile(takeDraft()?.path);

  void _onFallbackAmplitude(record.Amplitude amplitude) {
    if (_disposed || _phase != ChatVoicePhase.recording) return;
    final decibels = amplitude.current;
    final level = decibels.isFinite
        ? math.pow(10, decibels.clamp(-160.0, 0.0) / 20).toDouble()
        : 0.0;
    _addAmplitude(level);
  }

  void _addAmplitude(double level) {
    _amplitudeSamples.add(level);
    _amplitudeWaveform.value++;
  }

  Future<T?> _androidCommand<T>(String method, String path) => _androidCapture
      .invokeMethod<T>(method, {'name': File(path).uri.pathSegments.last});

  Future<void> _discardLateAndroidCapture(String path) async {
    try {
      await _androidCommand<void>('discard', path).timeout(_recorderTimeout);
    } on Exception {
      // The native capture is also released when its engine closes.
    }
  }

  Future<void> _sampleAndroid(String path) async {
    if (_readingAndroidAmplitude) return;
    _readingAndroidAmplitude = true;
    try {
      final peak = await _androidCommand<int>('amplitude', path);
      if (!_disposed &&
          _phase == ChatVoicePhase.recording &&
          _capturePath == path) {
        _addAmplitude((peak ?? 0) / 32768.0);
      }
    } on Exception {
      // Sampling is optional and does not affect the recording file.
    } finally {
      _readingAndroidAmplitude = false;
    }
  }

  void _stopAmplitudeSampling() {
    _androidAmplitudeTimer?.cancel();
    _androidAmplitudeTimer = null;
    unawaited(_fallbackAmplitude?.cancel());
    _fallbackAmplitude = null;
  }

  List<double> _previewSamples(List<double> input) {
    const barCount = 32;
    if (input.length <= barCount) return List<double>.unmodifiable(input);
    return List.generate(barCount, (bar) {
      final start = bar * input.length ~/ barCount;
      final end = (bar + 1) * input.length ~/ barCount;
      var peak = 0.0;
      for (var sample = start; sample < end; sample++) {
        peak = math.max(peak, input[sample]);
      }
      return peak;
    }, growable: false);
  }

  Future<String?> _stopNative({
    required bool discard,
    required String? capturePath,
  }) async {
    if (_usesAndroidCapture) {
      if (capturePath == null) return null;
      return _androidCommand<String>(
        discard ? 'discard' : 'stop',
        capturePath,
      ).timeout(_recorderTimeout);
    }
    final waveforms = _waveformRecorder;
    if (waveforms != null) {
      final stop = waveforms.stop();
      try {
        return await stop.timeout(_recorderTimeout);
      } catch (_) {
        // A failed stop can leave the Dart controller in its recording state.
        // Disposing it immediately would issue another stop on the same plugin.
        _waveformRecorder = null;
        _waveformStopFailed = true;
        unawaited(_releaseAfterStop(stop, capturePath, waveforms.dispose));
        rethrow;
      }
    }

    final fallback = _fallback;
    if (fallback == null) return null;
    final stop = discard
        ? fallback.cancel().then<String?>((_) => null)
        : fallback.stop();
    try {
      return await stop.timeout(_recorderTimeout);
    } on TimeoutException {
      _recoverRecord(fallback, stop, capturePath: capturePath);
      rethrow;
    }
  }

  void _recoverRecord(
    record.AudioRecorder recorder,
    Future<void> pending, {
    String? capturePath,
  }) {
    _fallback = null;
    final settled = pending.then<void>((_) {}, onError: (Object _) {});
    final recovery = _releaseAfterStop(settled, capturePath, () async {
      // A timed-out start can finish later, leaving the recorder active.
      if (await recorder.isRecording()) await recorder.stop();
      await recorder.dispose();
    });
    _recordRecovery = recovery;
    unawaited(
      recovery.whenComplete(() {
        if (identical(_recordRecovery, recovery)) _recordRecovery = null;
      }),
    );
  }

  Future<void> _releaseAfterStop(
    Future<void> stop,
    String? capturePath,
    FutureOr<void> Function() release,
  ) async {
    try {
      await stop;
      await release();
    } catch (_) {
      // A rejected stop may still be reported as recording by the controller.
    } finally {
      await _deleteFile(capturePath);
    }
  }

  Future<void> _stopAndDeleteCapture() async {
    final capturePath = _capturePath;
    _capturePath = null;
    if (capturePath == null) return;
    try {
      await _stopNative(discard: true, capturePath: capturePath);
    } catch (_) {
      // Cleanup also covers a recorder that failed before creating a file.
    } finally {
      await _deleteFile(capturePath);
    }
  }

  Future<void> _deleteFile(String? path) async {
    if (path == null) return;
    try {
      await File(path).delete();
    } on FileSystemException {
      // Temporary files may already have been removed by the recorder or OS.
    }
  }

  void _setPhase(ChatVoicePhase value) {
    _phase = value;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _stopAmplitudeSampling();
    _amplitudeWaveform.dispose();
    unawaited(_release());
    super.dispose();
  }

  Future<void> _release() async {
    await _operation;
    await _stopAndDeleteCapture();
    await _deleteFile(_draft?.path);
    _waveformRecorder?.dispose();
    await _fallback?.dispose();
  }
}
