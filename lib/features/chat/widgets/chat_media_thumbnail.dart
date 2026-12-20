import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import '../../../core/assets_manager.dart';
import '../../../core/themes/app_dark_colors.dart';
import '../chat_screen_capture.dart';

class ChatMediaThumbnail extends StatefulWidget {
  const ChatMediaThumbnail({
    required this.url,
    required this.radius,
    this.placeholder = const SizedBox.expand(),
    this.aboveVideo = false,
    super.key,
  });

  final String? url;
  final double radius;
  final Widget placeholder;
  final bool aboveVideo;

  @override
  State<ChatMediaThumbnail> createState() => _ChatMediaThumbnailState();
}

class _ChatMediaThumbnailState extends State<ChatMediaThumbnail> {
  late final _filePath = _loadFilePath();
  ScrollPosition? _scrollPosition;
  Completer<void>? _scrollIdle;

  Future<String?> _loadFilePath() async {
    final url = widget.url;
    if (url == null ||
        url.isEmpty ||
        !await ChatScreenCapture.supportsSecureThumbnails ||
        !mounted) {
      return null;
    }

    await _deferDuringFastScroll();
    if (!mounted) return null;
    final path = url.startsWith('http')
        ? (await CachedNetworkImageProvider.defaultCacheManager.getSingleFile(
            url,
          )).path
        : url;
    if (mounted) await _deferDuringFastScroll();
    return mounted ? path : null;
  }

  Future<void> _deferDuringFastScroll() async {
    if (!Scrollable.recommendDeferredLoadingForContext(context)) return;
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null || !position.isScrollingNotifier.value) return;

    final idle = Completer<void>();
    _scrollIdle = idle;
    _scrollPosition = position;
    position.isScrollingNotifier.addListener(_onScrollActivityChanged);
    await idle.future;
  }

  void _onScrollActivityChanged() {
    if (_scrollPosition?.isScrollingNotifier.value == false) {
      _finishScrollWait();
    }
  }

  void _finishScrollWait() {
    _scrollPosition?.isScrollingNotifier.removeListener(
      _onScrollActivityChanged,
    );
    _scrollPosition = null;
    _scrollIdle?.complete();
    _scrollIdle = null;
  }

  @override
  void dispose() {
    _finishScrollWait();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _filePath,
      builder: (context, snapshot) {
        final path = snapshot.data;
        if (path == null) return widget.placeholder;

        return ChatSecureSurface(
          viewType: 'com.voi.chat/secure_thumbnail',
          parameters: {
            'path': path,
            'radius': widget.radius,
            'aboveVideo': widget.aboveVideo,
          },
        );
      },
    );
  }
}

class ChatSecureSurface extends StatelessWidget {
  const ChatSecureSurface({
    required this.viewType,
    required this.parameters,
    this.onViewCreating,
    this.onViewCreationFailed,
    super.key,
  });

  final String viewType;
  final Map<String, Object> parameters;
  final ValueChanged<int>? onViewCreating;
  final ValueChanged<int>? onViewCreationFailed;

  Future<void> _createView(AndroidViewController controller, int id) async {
    try {
      await controller.create();
    } on PlatformException {
      final onFailure = onViewCreationFailed;
      if (onFailure == null) rethrow;
      onFailure(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PlatformViewLink(
      viewType: viewType,
      surfaceFactory: (_, controller) => AndroidViewSurface(
        controller: controller as AndroidViewController,
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
        gestureRecognizers: const {},
      ),
      onCreatePlatformView: (params) {
        // Hybrid composition keeps protected pixels out of Flutter's texture.
        final controller = PlatformViewsService.initExpensiveAndroidView(
          id: params.id,
          viewType: viewType,
          layoutDirection: Directionality.of(context),
          creationParams: parameters,
          creationParamsCodec: const StandardMessageCodec(),
          onFocus: () => params.onFocusChanged(true),
        );
        onViewCreating?.call(params.id);
        controller.addOnPlatformViewCreatedListener(
          params.onPlatformViewCreated,
        );
        unawaited(_createView(controller, params.id));
        return controller;
      },
    );
  }
}

class ChatPhotoPlaceholder extends StatelessWidget {
  const ChatPhotoPlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    final color = context.shellTextSecondary;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            AssetsManager.chatGallery,
            width: 28,
            height: 28,
            colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
          ),
          const SizedBox(height: 8),
          Text(
            'chat_camera_photo'.tr,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
