import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

import '../../../core/helpers/media_picker_helper.dart';
import '../../../core/helpers/toast_helper.dart';
import 'chat_media_gallery.dart';

class ChatCameraScreen extends StatefulWidget {
  const ChatCameraScreen({super.key, required this.videoLimit});

  final Duration videoLimit;

  static Future<PickedMedia?> open(BuildContext context, Duration videoLimit) {
    return Navigator.of(context).push<PickedMedia>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ChatCameraScreen(videoLimit: videoLimit),
      ),
    );
  }

  @override
  State<ChatCameraScreen> createState() => _ChatCameraScreenState();
}

enum _CaptureMode { photo, video }

class _ChatCameraScreenState extends State<ChatCameraScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const _accent = Color(0xFF6044FF);
  static const _recentMediaCount = 18;
  late final AnimationController _recordingProgress;
  late Future<List<AssetEntity>> _recents;
  List<CameraDescription> _cameras = const [];
  CameraDescription? _lens;
  CameraController? _camera;
  VideoPlayerController? _reviewPlayer;
  Future<void>? _reviewReady;
  Future<void> _task = Future.value();
  Timer? _recordingLimit;
  PickedMedia? _capture;
  _CaptureMode _mode = _CaptureMode.photo;
  double _minZoom = 1;
  double _maxZoom = 1;
  double _zoomLevel = 1;
  double _pinchStartZoom = 1;
  bool _zoomQueued = false;
  bool _foreground = true;
  bool _busy = false;
  bool _openingGallery = false;
  bool _holdingShutter = false;
  bool _heldRecording = false;
  bool _torchOn = false;
  String? _errorKey;

  bool get _recording => _camera?.value.isRecordingVideo ?? false;
  bool get _video => _mode == _CaptureMode.video;

  @override
  void initState() {
    super.initState();
    _recordingProgress = AnimationController(
      vsync: this,
      duration: widget.videoLimit,
      animationBehavior: AnimationBehavior.preserve,
    );
    _recents = ChatMediaGallery.loadRecents(count: _recentMediaCount);
    WidgetsBinding.instance.addObserver(this);
    _run(_openCamera);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // On Android, a system overlay can take focus while the camera is visible.
    if (state == AppLifecycleState.inactive &&
        (Platform.isAndroid || _camera == null)) {
      return;
    }
    final foreground = state == AppLifecycleState.resumed;
    final visibilityChanged = _foreground != foreground;
    _foreground = foreground;
    if (_openingGallery) return;
    if (foreground) {
      setState(() {
        _recents = ChatMediaGallery.loadRecents(count: _recentMediaCount);
      });
      if (!visibilityChanged) return;
      _enqueue(() async {
        if (mounted &&
            _foreground &&
            !_openingGallery &&
            _capture == null &&
            _camera == null &&
            ModalRoute.of(context)?.isCurrent == true) {
          _errorKey = null;
          await _openCamera();
          if (mounted) setState(() {});
        }
      });
    } else if (visibilityChanged) {
      _holdingShutter = false;
      _enqueue(() async {
        await _reviewPlayer?.pause();
        await _releaseCamera();
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _recordingLimit?.cancel();
    _recordingProgress.dispose();
    _enqueue(() async {
      await _releaseCamera();
      await _reviewPlayer?.dispose();
    });
    super.dispose();
  }

  void _enqueue(Future<void> Function() action) {
    _task = _task.then((_) async {
      try {
        await action();
      } on CameraException catch (error) {
        _showCameraError(error.code);
      } on PlatformException catch (error) {
        _showCameraError(error.code);
      } on MissingPluginException {
        _showCameraError('missing-plugin');
      } on Exception catch (error) {
        _showCameraError(error.runtimeType.toString());
      }
    });
  }

  void _showCameraError(String code) {
    if (!mounted) return;
    assert(() {
      debugPrint('Chat camera error: $code');
      return true;
    }());
    final key = switch (code) {
      'CameraAccessDenied' ||
      'CameraAccessDeniedWithoutPrompt' ||
      'CameraAccessRestricted' => 'chat_camera_permission',
      'AudioAccessDenied' ||
      'AudioAccessDeniedWithoutPrompt' ||
      'AudioAccessRestricted' => 'chat_camera_mic_permission',
      'channel-error' || 'missing-plugin' => 'chat_camera_update_required',
      _ => _camera == null ? 'chat_camera_open_failed' : 'something_went_wrong',
    };
    setState(() => _errorKey = key);
  }

  void _run(Future<void> Function() action) {
    if (_busy || !_foreground) return;
    setState(() {
      _busy = true;
      _errorKey = null;
    });
    _enqueue(() async {
      try {
        if (mounted && _foreground) await action();
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    });
  }

  Future<void> _openCamera({bool? enableAudio}) async {
    await _releaseCamera();
    if (!mounted || !_foreground) return;
    if (_cameras.isEmpty) _cameras = await availableCameras();
    if (!mounted || !_foreground) return;
    if (_cameras.isEmpty) {
      _errorKey = 'chat_camera_unavailable';
      return;
    }
    _lens ??= _cameras.firstWhere(
      (camera) => camera.lensDirection == CameraLensDirection.back,
      orElse: () => _cameras.first,
    );
    final camera = CameraController(
      _lens!,
      ResolutionPreset.high,
      enableAudio: enableAudio ?? _video,
    );
    try {
      await camera.initialize();
      if (!_video && enableAudio != true) await _loadZoomRange(camera);
    } on Exception {
      await camera.dispose();
      rethrow;
    }
    if (!mounted || !_foreground) {
      await camera.dispose();
      return;
    }
    _camera = camera;
    if (_torchOn) await _setTorch(camera, true);
  }

  Future<void> _releaseCamera() async {
    _recordingLimit?.cancel();
    if (mounted) _recordingProgress.reset();
    _heldRecording = false;
    _minZoom = _maxZoom = _zoomLevel = _pinchStartZoom = 1;
    final camera = _camera;
    _camera = null;
    await camera?.dispose();
  }

  Future<void> _loadZoomRange(CameraController camera) async {
    try {
      final [min, max] = await Future.wait([
        camera.getMinZoomLevel(),
        camera.getMaxZoomLevel(),
      ]);
      if (!min.isFinite || !max.isFinite || min <= 0 || max <= min) return;
      _minZoom = min;
      _maxZoom = max;
      _zoomLevel = 1.0.clamp(min, max).toDouble();
    } on Exception {
      // The device can still take photos if zoom is unavailable.
    }
  }

  void _updatePhotoZoom(ScaleUpdateDetails details) {
    final camera = _camera;
    if (details.pointerCount < 2 ||
        _busy ||
        !_foreground ||
        _video ||
        _recording ||
        camera == null) {
      return;
    }
    final previousZoom = _zoomLevel;
    _zoomLevel = (_pinchStartZoom * details.scale)
        .clamp(_minZoom, _maxZoom)
        .toDouble();
    if (_zoomQueued || _zoomLevel == previousZoom) return;

    // Apply the latest level before the next capture without queuing every frame.
    _zoomQueued = true;
    _enqueue(() async {
      var appliedZoom = previousZoom;
      try {
        while (mounted && _foreground && identical(camera, _camera)) {
          final target = _zoomLevel;
          if (target == appliedZoom) break;
          await camera.setZoomLevel(target);
          appliedZoom = target;
        }
      } on Exception {
        _zoomLevel = appliedZoom;
      } finally {
        _zoomQueued = false;
      }
    });
  }

  void _setMode(_CaptureMode mode) {
    if (_mode == mode || _recording) return;
    _run(() async {
      _mode = mode;
      await _openCamera();
    });
  }

  void _flipCamera() {
    final index = _cameras.indexOf(_lens!);
    _run(() async {
      _lens = _cameras[(index + 1) % _cameras.length];
      _torchOn = false;
      await _openCamera();
    });
  }

  void _shutter() {
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) return;
    _run(() async {
      if (camera.value.isRecordingVideo) {
        await _stopVideo(camera);
      } else if (!_video) {
        await _review(await camera.takePicture());
      } else {
        await _startVideo(camera);
      }
    });
  }

  void _startHold() {
    if (_busy || !_foreground || _recording || _camera == null) return;
    _holdingShutter = true;
    _run(() async {
      final initialCamera = _camera;
      if (!_holdingShutter || initialCamera == null) return;
      if (!initialCamera.enableAudio) await _openCamera(enableAudio: true);
      final camera = _camera;
      if (!mounted || !_foreground || camera == null) return;
      if (!_holdingShutter) {
        if (!_video) await _openCamera();
        return;
      }
      _heldRecording = true;
      await _startVideo(camera);
      // Release may arrive while the native recorder is still starting.
      if (mounted && _foreground && !_holdingShutter) {
        await _stopVideo(camera);
      }
    });
  }

  void _endHold() {
    _holdingShutter = false;
    if (_heldRecording && _recording && !_busy) _shutter();
  }

  Future<void> _startVideo(CameraController camera) async {
    await camera.startVideoRecording();
    if (mounted && _foreground) {
      _recordingProgress.forward(from: 0);
      _recordingLimit = Timer(
        widget.videoLimit - const Duration(milliseconds: 500),
        _shutter,
      );
    }
  }

  Future<void> _stopVideo(CameraController camera) async {
    final video = await camera.stopVideoRecording();
    _recordingLimit?.cancel();
    if (mounted) _recordingProgress.stop();
    await _review(video);
  }

  Future<void> _setTorch(CameraController camera, bool enabled) async {
    try {
      await camera.setFlashMode(enabled ? FlashMode.torch : FlashMode.off);
      _torchOn = enabled;
    } on CameraException {
      _torchOn = camera.value.flashMode == FlashMode.torch;
      if (mounted) {
        ToastHelper.showErrorToast(message: 'chat_camera_flash_unavailable'.tr);
      }
    }
  }

  void _toggleTorch() {
    final camera = _camera;
    if (camera != null) _run(() => _setTorch(camera, !_torchOn));
  }

  Future<void> _review(XFile capture) async {
    if (!mounted) return;
    final media = await MediaPickerHelper.resolve(context, capture);
    if (media != null && mounted) await _reviewMedia(media);
  }

  Future<void> _reviewMedia(PickedMedia media) async {
    await _releaseCamera();
    if (!mounted) return;
    _capture = media;
    if (media.isVideo) {
      final player = VideoPlayerController.file(File(media.path));
      _reviewPlayer = player;
      _reviewReady = player.initialize();
    }
  }

  void _retake() {
    _run(() async {
      _capture = null;
      final player = _reviewPlayer;
      _reviewPlayer = null;
      _reviewReady = null;
      await player?.dispose();
      await _openCamera();
    });
  }

  void _openGallery({bool preferAndroidPhotoPicker = true}) {
    _run(() async {
      _openingGallery = true;
      try {
        await _releaseCamera();
        if (!mounted) return;
        setState(() {});
        if (Platform.isAndroid && preferAndroidPhotoPicker) {
          final media = await MediaPickerHelper.pick(
            context,
            preferAndroidPhotoPicker: true,
          );
          if (mounted && media != null) await _reviewMedia(media);
        } else {
          final asset = await Navigator.of(context).push<AssetEntity>(
            MaterialPageRoute(builder: (_) => const ChatMediaGallery()),
          );
          if (mounted && asset != null) await _reviewAsset(asset);
        }
        if (mounted) {
          _recents = ChatMediaGallery.loadRecents(count: _recentMediaCount);
        }
      } finally {
        _openingGallery = false;
        if (mounted && _capture == null && _foreground) await _openCamera();
      }
    });
  }

  Future<void> _reviewAsset(AssetEntity asset) async {
    File? file;
    try {
      file = await asset.file;
    } on Exception {
      // The original may be unavailable even when the thumbnail exists.
    }
    if (!mounted) return;
    if (file == null) {
      ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
      return;
    }
    await _review(XFile(file.path, mimeType: asset.mimeType));
  }

  void _openDeviceCamera() {
    final previousError = _errorKey;
    _run(() async {
      await _releaseCamera();
      if (!mounted) return;
      final media = await MediaPickerHelper.pick(
        context,
        source: _video ? MediaSource.cameraVideo : MediaSource.cameraPhoto,
        videoLimit: widget.videoLimit,
      );
      if (!mounted) return;
      if (media != null) {
        Navigator.pop(context, media);
      } else {
        _errorKey = previousError;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final capture = _capture;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _buildToolbar(context, reviewing: capture != null),
      body: SafeArea(
        top: false,
        child: capture == null
            ? Stack(
                fit: StackFit.expand,
                children: [
                  _buildCameraPreview(context),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: _buildCaptureControls(),
                  ),
                ],
              )
            : Column(
                children: [
                  Expanded(child: _buildReview(capture)),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: _busy ? null : _retake,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                          child: Text('chat_camera_retake'.tr),
                        ),
                        FilledButton.icon(
                          onPressed: _busy
                              ? null
                              : () => Navigator.pop(context, capture),
                          style: FilledButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: Colors.white,
                          ),
                          icon: const Icon(Icons.send_rounded),
                          label: Text('message_composer_send'.tr),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  AppBar _buildToolbar(BuildContext context, {required bool reviewing}) {
    return AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      centerTitle: true,
      title: !reviewing && _recording ? _buildRecordingTimer() : null,
      leading: IconButton(
        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
        onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.close),
      ),
      actions: [
        if (!reviewing)
          IconButton(
            tooltip:
                (_torchOn ? 'chat_camera_flash_off' : 'chat_camera_flash_on')
                    .tr,
            onPressed: _busy || _recording || _camera == null
                ? null
                : _toggleTorch,
            color: Colors.white,
            disabledColor: Colors.white38,
            icon: Icon(
              _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
            ),
          ),
      ],
    );
  }

  Widget _buildCameraPreview(BuildContext context) {
    if (_errorKey case final key?) {
      return _buildError(
        context,
        key,
        retry: () => _run(_openCamera),
        deviceCamera: _camera == null,
      );
    }
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) {
      return const Center(child: CircularProgressIndicator(color: _accent));
    }
    final preview = ValueListenableBuilder<CameraValue>(
      valueListenable: camera,
      child: CameraPreview(camera),
      builder: (context, value, preview) {
        final size = value.previewSize;
        if (size == null) return const SizedBox.shrink();
        final orientation =
            value.recordingOrientation ??
            value.previewPauseOrientation ??
            value.lockedCaptureOrientation ??
            value.deviceOrientation;
        final landscape =
            orientation == DeviceOrientation.landscapeLeft ||
            orientation == DeviceOrientation.landscapeRight;
        return FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: landscape ? size.width : size.height,
            height: landscape ? size.height : size.width,
            child: preview,
          ),
        );
      },
    );
    if (_video || _recording || _minZoom == _maxZoom) return preview;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onScaleStart: (_) => _pinchStartZoom = _zoomLevel,
      onScaleUpdate: _updatePhotoZoom,
      child: preview,
    );
  }

  Widget _buildCaptureControls() {
    final recording = _recording;
    final ready = !_busy && _camera != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: 72, child: recording ? null : _buildRecentsStrip()),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton.filled(
                    tooltip: 'choose_from_gallery'.tr,
                    onPressed: _busy || recording ? null : _openGallery,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                    ),
                    icon: const Icon(
                      Icons.photo_library_outlined,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              _buildShutter(ready, recording),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: IconButton.filled(
                    tooltip: 'chat_camera_flip'.tr,
                    onPressed: !ready || recording || _cameras.length < 2
                        ? null
                        : _flipCamera,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black54,
                    ),
                    icon: const Icon(
                      Icons.cameraswitch_outlined,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Visibility(
            visible: !recording,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _modeButton(_CaptureMode.photo, 'chat_camera_photo'.tr),
                _modeButton(_CaptureMode.video, 'chat_camera_video'.tr),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecentsStrip() {
    return FutureBuilder<List<AssetEntity>>(
      future: _recents,
      builder: (context, snapshot) {
        final assets = snapshot.data ?? const <AssetEntity>[];
        if (assets.isEmpty) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox.shrink();
          }
          return Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => _openGallery(preferAndroidPhotoPicker: false),
              style: TextButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
              ),
              icon: const Icon(Icons.photo_library_outlined, size: 18),
              label: Text('chat_gallery_recents'.tr),
            ),
          );
        }
        return ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: assets.length,
          separatorBuilder: (_, _) => const SizedBox(width: 4),
          itemBuilder: (context, index) {
            final asset = assets[index];
            return SizedBox.square(
              dimension: 72,
              child: ChatMediaThumbnail(
                key: ValueKey(asset.id),
                asset: asset,
                thumbnailSize: 192,
                onTap: _busy ? null : () => _run(() => _reviewAsset(asset)),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRecordingTimer() {
    return AnimatedBuilder(
      animation: _recordingProgress,
      builder: (context, _) {
        final seconds = (_recordingProgress.value * widget.videoLimit.inSeconds)
            .floor();
        final time = formatChatMediaTime(seconds);
        return Semantics(
          label: '${'chat_camera_recording'.tr} $time',
          excludeSemantics: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white12,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.fiber_manual_record,
                    color: Colors.redAccent,
                    size: 10,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    time,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildShutter(bool ready, bool recording) {
    final label = recording
        ? 'chat_camera_stop'
        : _video
        ? 'chat_camera_record'
        : 'chat_camera_shutter_hint';
    final color = recording || _video ? Colors.redAccent : _accent;
    return Semantics(
      button: true,
      enabled: ready,
      label: label.tr,
      onTap: ready ? _shutter : null,
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: ready ? _shutter : null,
        onLongPressStart: (_) => _startHold(),
        onLongPressEnd: (_) => _endHold(),
        onLongPressCancel: _endHold,
        child: SizedBox(
          width: 74,
          height: 74,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (recording)
                AnimatedBuilder(
                  animation: _recordingProgress,
                  builder: (context, _) => ExcludeSemantics(
                    child: CircularProgressIndicator(
                      value: _recordingProgress.value,
                      strokeWidth: 3,
                      strokeCap: StrokeCap.round,
                      strokeAlign: CircularProgressIndicator.strokeAlignInside,
                      trackGap: 0,
                      backgroundColor: Colors.white38,
                      color: Colors.redAccent,
                    ),
                  ),
                )
              else
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ready ? Colors.white : Colors.white38,
                      width: 2,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: ready || recording
                        ? color
                        : color.withValues(alpha: .55),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    recording
                        ? Icons.stop_rounded
                        : _video
                        ? Icons.videocam_rounded
                        : Icons.camera_alt_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeButton(_CaptureMode mode, String label) {
    final selected = _mode == mode;
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: _busy || selected ? null : () => _setMode(mode),
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          disabledForegroundColor: selected ? Colors.white : Colors.white38,
          backgroundColor: selected ? Colors.white24 : Colors.transparent,
          disabledBackgroundColor: selected
              ? Colors.white24
              : Colors.transparent,
        ),
        child: Text(label),
      ),
    );
  }

  Widget _buildReview(PickedMedia capture) {
    final player = _reviewPlayer;
    if (player == null) {
      return Image.file(
        File(capture.path),
        fit: BoxFit.contain,
        errorBuilder: (context, _, _) =>
            _buildError(context, 'something_went_wrong'),
      );
    }
    return FutureBuilder<void>(
      future: _reviewReady,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _buildError(context, 'something_went_wrong');
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator(color: _accent));
        }
        return Center(
          child: AspectRatio(
            aspectRatio: player.value.aspectRatio,
            child: Stack(
              alignment: Alignment.center,
              children: [
                VideoPlayer(player),
                ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: player,
                  builder: (context, value, _) => IconButton(
                    tooltip:
                        (value.isPlaying ? 'pause_video' : 'play_video').tr,
                    color: Colors.white,
                    iconSize: 54,
                    onPressed: value.isPlaying ? player.pause : player.play,
                    icon: Icon(
                      value.isPlaying ? Icons.pause_circle : Icons.play_circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildError(
    BuildContext context,
    String key, {
    VoidCallback? retry,
    bool deviceCamera = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              key.tr,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: Colors.white),
            ),
            if (retry != null)
              TextButton(
                onPressed: _busy ? null : retry,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: Text('retry'.tr),
              ),
            if (deviceCamera)
              TextButton(
                onPressed: _busy ? null : _openDeviceCamera,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: Text('chat_camera_open_device'.tr),
              ),
          ],
        ),
      ),
    );
  }
}
