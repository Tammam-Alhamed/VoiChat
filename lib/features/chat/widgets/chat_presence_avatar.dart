import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/themes/app_dark_colors.dart';

class ChatPresenceAvatar extends StatelessWidget {
  const ChatPresenceAvatar({
    super.key,
    required this.diameter,
    required this.isOnline,
    required this.child,
  });

  final double diameter;
  final bool isOnline;
  final Widget child;

  static const _dotSize = 12.0;

  @override
  Widget build(BuildContext context) {
    if (!isOnline) return child;
    // Center the dot on the lower diagonal edge of the circular avatar.
    final inset = (diameter * (1 - 1 / math.sqrt2) - _dotSize) / 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          end: inset,
          bottom: inset,
          child: IgnorePointer(
            child: Semantics(
              label: 'chat_online'.tr,
              child: Container(
                width: _dotSize,
                height: _dotSize,
                decoration: BoxDecoration(
                  color: const Color(0xFF4CAF50),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: context.shellBackground,
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
