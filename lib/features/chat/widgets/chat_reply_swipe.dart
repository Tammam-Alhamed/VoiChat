import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class ChatReplySwipe extends StatefulWidget {
  const ChatReplySwipe({
    super.key,
    required this.onReply,
    required this.icon,
    required this.alignment,
    required this.padding,
    required this.child,
  });

  final VoidCallback? onReply;
  final Widget icon;
  final Alignment alignment;
  final EdgeInsets padding;
  final Widget child;

  @override
  State<ChatReplySwipe> createState() => _ChatReplySwipeState();
}

class _ChatReplySwipeState extends State<ChatReplySwipe>
    with SingleTickerProviderStateMixin {
  static const _maxTravel = 72.0;
  static const _replyThreshold = 48.0;

  late final _travel = AnimationController(vsync: this, upperBound: _maxTravel);
  bool _thresholdReached = false;

  @override
  void dispose() {
    _travel.dispose();
    super.dispose();
  }

  void _startDrag(DragStartDetails details) {
    _travel.value = 0;
    _thresholdReached = false;
  }

  void _updateDrag(DragUpdateDetails details) {
    final delta = details.delta.dx;
    final resistance = _travel.value >= _replyThreshold && delta > 0 ? 0.4 : 1;
    _travel.value = (_travel.value + delta * resistance).clamp(0, _maxTravel);
    if (!_thresholdReached && _travel.value >= _replyThreshold) {
      _thresholdReached = true;
      HapticFeedback.selectionClick();
    }
  }

  void _endDrag(DragEndDetails details) {
    final reply = _travel.value >= _replyThreshold;
    _reset();
    if (reply) widget.onReply?.call();
  }

  void _reset() {
    if (_travel.value == 0 || _travel.isAnimating) return;

    if (MediaQuery.disableAnimationsOf(context)) {
      _travel.value = 0;
    } else {
      _travel.animateTo(
        0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        if (widget.onReply != null)
          _ReplyDragRecognizer:
              GestureRecognizerFactoryWithHandlers<_ReplyDragRecognizer>(
                _ReplyDragRecognizer.new,
                (recognizer) => recognizer
                  ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                  ..onStart = _startDrag
                  ..onUpdate = _updateDrag
                  ..onEnd = _endDrag
                  ..onCancel = _reset,
              ),
      },
      child: Padding(
        padding: widget.padding,
        child: Align(
          alignment: widget.alignment,
          child: AnimatedBuilder(
            animation: _travel,
            child: widget.child,
            builder: (context, child) {
              final progress = (_travel.value / _replyThreshold).clamp(
                0.0,
                1.0,
              );
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  if (progress > 0)
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: 6,
                      child: IgnorePointer(
                        child: Center(
                          child: Opacity(
                            opacity: progress,
                            child: Transform.scale(
                              scale: 0.7 + 0.3 * progress,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF6044FF,
                                  ).withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(7),
                                  child: widget.icon,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Transform.translate(
                    offset: Offset(_travel.value, 0),
                    child: child,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ReplyDragRecognizer extends HorizontalDragGestureRecognizer {
  _ReplyDragRecognizer() {
    dragStartBehavior = DragStartBehavior.down;
    onlyAcceptDragOnThreshold = true;
    onDown = (details) => _startY = details.globalPosition.dy;
  }

  double _startY = 0;

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) {
    final verticalDistance = (lastPosition.global.dy - _startY).abs();
    // Give the list priority for diagonal drags that are close to vertical.
    return globalDistanceMoved > verticalDistance * 1.5 &&
        super.hasSufficientGlobalDistanceToAccept(
          pointerDeviceKind,
          deviceTouchSlop,
        );
  }
}
