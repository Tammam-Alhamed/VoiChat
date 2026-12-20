import 'dart:async';

import 'package:audio_waveforms/audio_waveforms.dart'
    show WaveformExtractionController;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:get/get.dart';

import '../../../core/helpers/toast_helper.dart';
import '../../../core/themes/app_dark_colors.dart';
import 'chat_voice_composer_timeline.dart';
import 'chat_voice_recorder.dart';
import 'chat_voice_waveform.dart';

class AudioPlayerWidget extends StatelessWidget {
  const AudioPlayerWidget({
    super.key,
    required this.url,
    required this.isMe,
    required this.isTemp,
    this.width = 210,
    this.duration = Duration.zero,
    this.waveform = const [],
    this.isComposerPreview = false,
  });

  final String url;
  final bool isMe;
  final bool isTemp;
  final double? width;
  final Duration duration;
  final List<double> waveform;
  final bool isComposerPreview;

  static Future<void> pauseActive() => _VoicePlayerState.pauseActive();

  @override
  Widget build(BuildContext context) =>
      _VoicePlayer(key: ValueKey((url, isTemp)), audio: this);
}

class _VoicePlayer extends StatefulWidget {
  const _VoicePlayer({required super.key, required this.audio});

  final AudioPlayerWidget audio;

  @override
  State<_VoicePlayer> createState() => _VoicePlayerState();
}

typedef _VoicePlaybackPosition = ({Duration position, double? scrubbing});

class _VoicePlayerState extends State<_VoicePlayer> {
  static AudioPlayer? _activePlayer;
  static const _sampleCount = 32;
  static const _waveCacheSize = 64;
  static final _waveCache = <String, List<double>>{};
  static final _audioCache = CacheManager(
    Config(
      'chatVoiceMedia',
      stalePeriod: const Duration(days: 7),
      maxNrOfCacheObjects: 24,
    ),
  );

  AudioPlayer? _player;
  Source? _source;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  WaveformExtractionController? _extractor;
  bool _busy = false;
  bool _ready = false;
  bool _playing = false;
  final _playbackPosition = ValueNotifier<_VoicePlaybackPosition>((
    position: Duration.zero,
    scrubbing: null,
  ));
  late Duration _duration;
  late List<double> _waves;

  AudioPlayerWidget get audio => widget.audio;

  static Future<void> pauseActive() async {
    final player = _activePlayer;
    _activePlayer = null;
    try {
      await player?.pause();
    } catch (_) {
      // The active voice note can leave the list while it is being paused.
    }
  }

  @override
  void initState() {
    super.initState();
    _duration = audio.duration;
    final cached = _waveCache.remove(audio.url);
    if (cached != null) _waveCache[audio.url] = cached;
    _waves = audio.waveform.isNotEmpty ? audio.waveform : cached ?? const [];
  }

  AudioPlayer _createPlayer() {
    final player = AudioPlayer();
    _subscriptions.addAll([
      player.onPlayerStateChanged.listen((state) {
        if (mounted) setState(() => _playing = state == PlayerState.playing);
      }),
      player.onPositionChanged.listen((position) {
        if (mounted) _updatePosition(position);
      }),
      player.onDurationChanged.listen((duration) {
        if (mounted) setState(() => _duration = duration);
      }),
      player.onPlayerComplete.listen((_) {
        if (_activePlayer == player) _activePlayer = null;
        if (mounted) _updatePosition(Duration.zero);
      }),
    ]);
    return player;
  }

  Future<void> _togglePlayback() async {
    if (_busy || audio.isTemp) return;
    setState(() => _busy = true);
    final player = _player ??= _createPlayer();
    try {
      if (_playing) {
        await player.pause();
        if (_activePlayer == player) _activePlayer = null;
        return;
      }
      final source = _source ??= await _resolveSource();
      if (!mounted) return;
      final previous = _activePlayer;
      _activePlayer = player;
      if (previous != null && previous != player) await previous.pause();
      if (!mounted || _activePlayer != player) return;
      if (!_ready) {
        await player.setReleaseMode(ReleaseMode.stop);
        if (!mounted || _activePlayer != player) return;
      }
      if (player.state == PlayerState.paused) {
        await player.resume();
      } else {
        final position = _playbackPosition.value.position;
        await player.play(
          source,
          position: position > Duration.zero ? position : null,
        );
      }
      _ready = true;
      if (source is DeviceFileSource &&
          _waves.isEmpty &&
          supportsChatWaveforms) {
        unawaited(_extractWaveform(source.path));
      }
    } catch (_) {
      if (_activePlayer == player) _activePlayer = null;
      if (mounted) {
        ToastHelper.showErrorToast(message: 'chat_voice_play_failed'.tr);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<Source> _resolveSource() async {
    final uri = Uri.tryParse(audio.url);
    if (uri == null || (!uri.isScheme('https') && !uri.isScheme('http'))) {
      return DeviceFileSource(audio.url);
    }
    if (supportsChatWaveforms) {
      try {
        final file = await _audioCache.getSingleFile(audio.url);
        return DeviceFileSource(file.path);
      } catch (_) {
        // Streaming can still play a URL that the file cache cannot store.
      }
    }
    return UrlSource(audio.url);
  }

  Future<void> _extractWaveform(String path) async {
    if (!mounted || _extractor != null) return;
    final extractor = WaveformExtractionController();
    _extractor = extractor;
    try {
      final data = await extractor.extractWaveformData(
        path: path,
        noOfSamples: _sampleCount,
      );
      if (!mounted || data.isEmpty) return;
      if (audio.url.startsWith('http')) {
        if (_waveCache.length >= _waveCacheSize) {
          _waveCache.remove(_waveCache.keys.first);
        }
        _waveCache[audio.url] = data;
      }
      setState(() => _waves = data);
    } catch (_) {
      // Waveform extraction is optional. The voice note remains playable.
    } finally {
      _extractor = null;
    }
  }

  Future<void> _seek(double value) async {
    try {
      await _player?.seek(Duration(milliseconds: value.round()));
      if (mounted) {
        _updatePosition(Duration(milliseconds: value.round()));
      }
    } catch (_) {
      if (mounted) {
        ToastHelper.showErrorToast(message: 'chat_voice_play_failed'.tr);
      }
    } finally {
      if (mounted) _updateScrubbing(null);
    }
  }

  void _updatePosition(Duration position) {
    _playbackPosition.value = (
      position: position,
      scrubbing: _playbackPosition.value.scrubbing,
    );
  }

  void _updateScrubbing(double? scrubbing) {
    _playbackPosition.value = (
      position: _playbackPosition.value.position,
      scrubbing: scrubbing,
    );
  }

  @override
  void dispose() {
    final player = _player;
    if (_activePlayer == player) _activePlayer = null;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    if (player != null) unawaited(player.dispose());
    final extractor = _extractor;
    if (extractor != null) unawaited(_stopExtraction(extractor));
    _playbackPosition.dispose();
    super.dispose();
  }

  Future<void> _stopExtraction(WaveformExtractionController extractor) async {
    try {
      await extractor.stopWaveformExtraction();
    } catch (_) {
      // The native extractor can already be finished when this widget leaves.
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = audio.isMe
        ? Colors.white
        : audio.isComposerPreview
        ? context.themedColor(const Color(0xFF6044FF), const Color(0xFFB9A8FF))
        : const Color(0xFF6044FF);
    final labelColor = audio.isMe
        ? Colors.white
        : audio.isComposerPreview
        ? context.shellTextPrimary
        : Colors.black87;

    return SizedBox(
      width: audio.width,
      height: 48,
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          IconButton(
            tooltip: (_playing ? 'chat_voice_pause' : 'chat_voice_play').tr,
            onPressed: _busy || audio.isTemp ? null : _togglePlayback,
            color: accent,
            style: IconButton.styleFrom(
              fixedSize: const Size.square(48),
              shape: const CircleBorder(),
              backgroundColor: accent.withValues(alpha: 0.1),
            ),
            icon: _busy || audio.isTemp
                ? SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      color: accent,
                      strokeWidth: 2,
                    ),
                  )
                : Icon(
                    _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 24,
                  ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ValueListenableBuilder<_VoicePlaybackPosition>(
              valueListenable: _playbackPosition,
              builder: (context, position, _) => _buildTimeline(
                context,
                position,
                accent: accent,
                labelColor: labelColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeline(
    BuildContext context,
    _VoicePlaybackPosition position, {
    required Color accent,
    required Color labelColor,
  }) {
    final track = accent.withValues(alpha: .28);
    final maximum = _duration.inMilliseconds.toDouble().clamp(
      1.0,
      double.infinity,
    );
    final value =
        (position.scrubbing ?? position.position.inMilliseconds.toDouble())
            .clamp(0.0, maximum);
    final durationLabel = _playing || position.scrubbing != null
        ? Duration(milliseconds: value.round())
        : _duration;
    final slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: _waves.isEmpty ? 3 : 0,
        thumbShape: _waves.isEmpty
            ? const RoundSliderThumbShape(enabledThumbRadius: 5)
            : SliderComponentShape.noThumb,
      ),
      child: Slider(
        max: maximum,
        value: value,
        activeColor: _waves.isEmpty ? accent : Colors.transparent,
        inactiveColor: _waves.isEmpty ? track : Colors.transparent,
        onChanged: !_ready || _duration == Duration.zero
            ? null
            : _updateScrubbing,
        onChangeEnd: _ready ? _seek : null,
      ),
    );
    final timeline = Stack(
      alignment: Alignment.center,
      children: [
        if (_waves.isNotEmpty)
          Positioned.fill(
            child: CustomPaint(
              painter: ChatVoiceWaveformPainter.playback(
                samples: _waves,
                progress: value / maximum,
                played: accent,
                upcoming: accent.withValues(alpha: .40),
              ),
            ),
          ),
        slider,
      ],
    );
    final durationText = Text(
      _duration == Duration.zero ? '–:–' : formatChatVoiceTime(durationLabel),
      textDirection: TextDirection.ltr,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: labelColor,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );

    if (audio.isComposerPreview) {
      return ChatVoiceComposerTimeline(
        duration: durationText,
        waveform: timeline,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 18,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: durationText,
          ),
        ),
        SizedBox(height: 26, child: timeline),
      ],
    );
  }
}
