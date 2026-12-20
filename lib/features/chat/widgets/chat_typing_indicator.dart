import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/themes/app_dark_colors.dart';

class ChatTypingIndicator extends StatefulWidget {
  const ChatTypingIndicator({super.key});

  @override
  State<ChatTypingIndicator> createState() => _ChatTypingIndicatorState();
}

class _ChatTypingIndicatorState extends State<ChatTypingIndicator>
    with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _animation.reset();
    } else if (!_animation.isAnimating) {
      _animation.repeat();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'messages_typing'.tr,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.themedColor(
            const Color(0xFFEDEDED),
            AppDarkColors.card,
          ),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(14),
            topRight: Radius.circular(14),
            bottomRight: Radius.circular(14),
          ),
        ),
        child: RepaintBoundary(
          child: CustomPaint(
            size: const Size(58, 32),
            painter: _TypingDots(_animation, context.shellTextSecondary),
          ),
        ),
      ),
    );
  }
}

class _TypingDots extends CustomPainter {
  _TypingDots(this.animation, this.color) : super(repaint: animation);

  final Animation<double> animation;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (var dot = 0; dot < 3; dot++) {
      final phase = (animation.value - dot * 0.15) % 1;
      final lift = phase < 0.55 ? math.sin(math.pi * phase / 0.55) : 0.0;
      paint.color = color.withValues(alpha: 0.6 + 0.4 * lift);
      canvas.drawCircle(
        Offset(size.width / 2 + (dot - 1) * 11, size.height / 2 - 4 * lift),
        3,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_TypingDots oldDelegate) =>
      color != oldDelegate.color || animation != oldDelegate.animation;
}
