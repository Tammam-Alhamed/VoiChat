import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../../core/helpers/toast_helper.dart';
import '../chat_screen_capture.dart';
import '../viewmodel/chat_viewmodel.dart';
import 'chat_media_thumbnail.dart';

class ChatVideoBubble extends StatefulWidget {
  /// Local file path while the message is still sending, the server URL
  /// once it's confirmed.
  final String videoUrl;

  /// Preview image uploaded alongside the video. Null while sending (no
  /// server thumbnail yet) or for older messages sent before thumbnails
  /// existed.
  final String? thumbnailUrl;

  final bool isTemp;

  final String messageId;
  final double cornerRadius;

  const ChatVideoBubble({
    super.key,
    required this.messageId,
    required this.videoUrl,
    required this.isTemp,
    required this.cornerRadius,
    this.thumbnailUrl,
  });

  @override
  State<ChatVideoBubble> createState() => _ChatVideoBubbleState();
}

class _ChatVideoBubbleState extends State<ChatVideoBubble> {
  static const _inlineViewType = 'com.voi.chat/secure_video';

  MethodChannel? _inlineChannel;
  AppLifecycleListener? _lifecycle;
  bool _showInline = false;
  bool _loadingInline = false;
  bool _playingInline = false;
  bool _inlineReady = false;
  bool _inlineFailed = false;
  bool _openingViewer = false;
  bool _routeVisible = true;

  bool get _inlineVisible {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return _routeVisible &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _routeVisible = ModalRoute.isCurrentOf(context) ?? true;
    _syncInlineVisibility();
  }

  @override
  void dispose() {
    _detachInline();
    super.dispose();
  }

  void _detachInline() {
    _inlineChannel?.setMethodCallHandler(null);
    _inlineChannel = null;
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  Future<T?> _callInline<T>(String method, [Object? arguments]) async {
    try {
      return await _inlineChannel?.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  void _syncInlineVisibility() {
    unawaited(_callInline<void>('setVisible', _inlineVisible));
  }

  void _connectInlineView(int viewId) {
    final channel = MethodChannel('$_inlineViewType/$viewId');
    _inlineChannel?.setMethodCallHandler(null);
    _inlineChannel = channel;
    channel.setMethodCallHandler((call) async {
      if (!mounted || _inlineChannel != channel) return;
      if (call.method == 'playback') {
        final playing = call.arguments == true;
        if (_playingInline != playing) setState(() => _playingInline = playing);
      } else if (call.method == 'readyForDisplay' && !_inlineReady) {
        setState(() {
          _inlineReady = true;
          _loadingInline = false;
        });
      } else if (call.method == 'playbackError') {
        _inlinePlaybackFailed();
      }
    });
  }

  void _inlinePlaybackFailed() {
    _detachInline();
    setState(() {
      _showInline = false;
      _playingInline = false;
      _loadingInline = false;
      _inlineReady = false;
      _inlineFailed = true;
    });
    ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
  }

  Future<void> _toggleInline() async {
    if (widget.isTemp || _loadingInline || _openingViewer) return;
    if (_showInline) {
      await _callInline<void>(_playingInline ? 'pause' : 'play');
      return;
    }
    setState(() => _loadingInline = true);
    final supported = await ChatScreenCapture.supportsSecureInlineVideo;
    if (!mounted) return;
    if (_openingViewer) {
      setState(() => _loadingInline = false);
      return;
    }
    if (!supported || _inlineFailed) {
      setState(() => _loadingInline = false);
      await _openViewer();
      return;
    }
    _lifecycle = AppLifecycleListener(
      onStateChange: (_) => _syncInlineVisibility(),
    );
    setState(() => _showInline = true);
  }

  Future<void> _openViewer() async {
    if (widget.isTemp || _openingViewer) return;
    _openingViewer = true;
    final url = widget.videoUrl;
    final inlineChannel = _inlineChannel;
    final resumeInline = _playingInline || (_showInline && !_inlineReady);
    var position = Duration.zero;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      if (inlineChannel != null) {
        final positionMs = await _callInline<int>('pauseForViewer') ?? 0;
        position = Duration(milliseconds: positionMs);
      }
      if (!mounted) return;
      final opened = await ChatScreenCapture.openViewer(
        context,
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => _FullscreenChatVideo(
            url: url,
            startAt: position,
            onCloseAt: (value) => position = value,
          ),
        ),
      );
      if (!opened && mounted) {
        ToastHelper.showErrorToast(message: 'something_went_wrong'.tr);
      }
    } finally {
      if (mounted && inlineChannel != null && _inlineChannel == inlineChannel) {
        await _callInline<void>('restore', {
          'position': position.inMilliseconds,
          'playing': resumeInline,
        });
      }
      _openingViewer = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.isTemp
        ? context.read<ChatViewModel>().progressFor(widget.messageId)
        : null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.isTemp ? null : _openViewer,
      child: ColoredBox(
        color: Colors.black87,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_showInline)
              ChatSecureSurface(
                viewType: _inlineViewType,
                parameters: {'url': widget.videoUrl, 'visible': _inlineVisible},
                onViewCreating: _connectInlineView,
                onViewCreationFailed: (id) {
                  if (mounted &&
                      _inlineChannel?.name == '$_inlineViewType/$id') {
                    _inlinePlaybackFailed();
                  }
                },
              ),
            if (!_inlineReady && widget.thumbnailUrl != null)
              ChatMediaThumbnail(
                key: ValueKey(widget.thumbnailUrl),
                url: widget.thumbnailUrl,
                radius: widget.cornerRadius,
                aboveVideo: true,
              ),
            if (progress != null)
              ValueListenableBuilder<MediaUploadProgress>(
                valueListenable: progress,
                builder: (_, value, _) => _ProgressOverlay(progress: value),
              )
            else if (!widget.isTemp) ...[
              if (_loadingInline)
                const Center(
                  child: SizedBox.square(
                    dimension: 34,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 3,
                    ),
                  ),
                )
              else if (_playingInline)
                PositionedDirectional(
                  top: 4,
                  start: 4,
                  child: _actionButton(
                    tooltip: 'pause_video'.tr,
                    icon: Icons.pause_rounded,
                    onPressed: _toggleInline,
                  ),
                )
              else
                Center(
                  child: _actionButton(
                    tooltip: 'play_video'.tr,
                    icon: Icons.play_arrow_rounded,
                    onPressed: _toggleInline,
                    size: 44,
                    iconSize: 30,
                  ),
                ),
              PositionedDirectional(
                top: 4,
                end: 4,
                child: _actionButton(
                  tooltip: 'chat_video_fullscreen'.tr,
                  icon: Icons.fullscreen_rounded,
                  onPressed: _openViewer,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actionButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    double size = 38,
    double iconSize = 20,
  }) {
    return IconButton.filled(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: Colors.black45,
        foregroundColor: Colors.white,
        minimumSize: Size.square(size),
      ),
      icon: Icon(icon, size: iconSize),
    );
  }
}

class _FullscreenChatVideo extends StatefulWidget {
  const _FullscreenChatVideo({
    required this.url,
    required this.startAt,
    required this.onCloseAt,
  });

  final String url;
  final Duration startAt;
  final ValueChanged<Duration> onCloseAt;

  @override
  State<_FullscreenChatVideo> createState() => _FullscreenChatVideoState();
}

class _FullscreenChatVideoState extends State<_FullscreenChatVideo> {
  VideoPlayerController? _controller;
  late final _ready = _startPlayback();

  Future<void> _startPlayback() async {
    final url = widget.url;
    final controller = url.startsWith('http')
        ? VideoPlayerController.networkUrl(Uri.parse(url))
        : VideoPlayerController.file(File(url));
    _controller = controller;
    await controller.initialize();
    if (!mounted) return;
    if (widget.startAt > Duration.zero) {
      await controller.seekTo(widget.startAt);
    }
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      await controller.play();
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      widget.onCloseAt(controller.value.position);
    }
    unawaited(controller?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        leading: const CloseButton(),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<void>(
          future: _ready,
          builder: (_, snapshot) {
            if (snapshot.hasError) return const _VideoPlaybackError();
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            }
            final controller = _controller!;
            return Column(
              children: [
                Expanded(
                  child: ValueListenableBuilder<VideoPlayerValue>(
                    valueListenable: controller,
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: controller.value.aspectRatio,
                        child: VideoPlayer(controller),
                      ),
                    ),
                    builder: (_, value, video) =>
                        value.hasError ? const _VideoPlaybackError() : video!,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 16, 8),
                  child: Row(
                    children: [
                      ValueListenableBuilder<VideoPlayerValue>(
                        valueListenable: controller,
                        builder: (_, value, _) {
                          final playing = value.isPlaying;
                          return IconButton(
                            tooltip:
                                (playing ? 'pause_video' : 'play_video').tr,
                            color: Colors.white,
                            onPressed: value.hasError
                                ? null
                                : (playing
                                      ? controller.pause
                                      : controller.play),
                            icon: Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                          );
                        },
                      ),
                      Expanded(
                        child: VideoProgressIndicator(
                          controller,
                          allowScrubbing: true,
                          colors: const VideoProgressColors(
                            playedColor: Color(0xFF6044FF),
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _VideoPlaybackError extends StatelessWidget {
  const _VideoPlaybackError();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        'something_went_wrong'.tr,
        style: const TextStyle(color: Colors.white),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _ProgressOverlay extends StatelessWidget {
  final MediaUploadProgress? progress;

  const _ProgressOverlay({this.progress});

  @override
  Widget build(BuildContext context) {
    final value = progress?.value ?? 0.0;
    final label = progress?.phase == 'uploading'
        ? 'Uploading…'
        : 'Compressing…';

    return Container(
      color: Colors.black.withValues(alpha: 0.4),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 3,
                value: value > 0 ? value : null,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
