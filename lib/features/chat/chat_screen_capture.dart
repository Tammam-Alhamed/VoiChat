import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class ChatScreenCapture {
  static const _channel = MethodChannel('com.voi.chat/chat_capture');
  static final supportsSecureThumbnails = Platform.isAndroid
      ? _invoke('supportsSecureThumbnails')
      : Future.value(false);
  static final supportsSecureInlineVideo = Platform.isAndroid
      ? _invoke('supportsSecureInlineVideo')
      : Future.value(false);
  static int _viewerCount = 0;

  static Future<bool> openViewer(
    BuildContext context,
    PageRoute<void> route,
  ) async {
    final source = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    _viewerCount++;
    try {
      if (Platform.isAndroid && !await _invoke('protectViewer', true)) {
        return false;
      }
      if (!context.mounted || source?.isCurrent == false) return true;
      await navigator.push(route);
      await route.completed;
      return true;
    } finally {
      _viewerCount--;
      if (Platform.isAndroid && _viewerCount == 0) {
        await _invoke('protectViewer', false);
      }
    }
  }

  static Future<bool> _invoke(String method, [Object? argument]) async {
    try {
      return await _channel.invokeMethod<bool>(method, argument) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
