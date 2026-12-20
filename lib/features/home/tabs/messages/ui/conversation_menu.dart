import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../../../core/themes/app_dark_colors.dart';

Future<T?> showConversationMenu<T>({
  required BuildContext context,
  required Rect anchor,
  required WidgetBuilder previewBuilder,
  required List<PopupMenuEntry<T>> items,
  Alignment? bubbleAlignment,
  VoidCallback? onClosing,
}) async {
  final navigator = Navigator.of(context);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final route = RawDialogRoute<T>(
    barrierColor: Colors.transparent,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    transitionDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 165),
    transitionBuilder: (_, _, _, child) => child,
    pageBuilder: (context, animation, _) => themes.wrap(
      _ConversationMenu(
        anchor: anchor,
        animation: animation.drive(CurveTween(curve: Curves.easeInOut)),
        previewBuilder: previewBuilder,
        items: items,
        bubbleAlignment: bubbleAlignment,
      ),
    ),
  );

  final result = await navigator.push(route);
  // Restore the source bubble while the preview is still on screen.
  onClosing?.call();
  await route.completed;
  return result;
}

class _ConversationMenu extends StatelessWidget {
  const _ConversationMenu({
    required this.anchor,
    required this.animation,
    required this.previewBuilder,
    required this.items,
    this.bubbleAlignment,
  });

  final Rect anchor;
  final Animation<double> animation;
  final WidgetBuilder previewBuilder;
  final List<Widget> items;
  final Alignment? bubbleAlignment;

  static const _menuWidth = 228.0;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.viewPaddingOf(context);
    final insets =
        padding.copyWith(
          bottom: math.max(
            padding.bottom,
            MediaQuery.viewInsetsOf(context).bottom,
          ),
        ) +
        const EdgeInsets.all(12);

    final bubbleAlignment = this.bubbleAlignment;
    final preview = Builder(builder: previewBuilder);
    final previewHeight = math.max(
      64.0,
      MediaQuery.sizeOf(context).height -
          insets.vertical -
          items.length * kMinInteractiveDimension -
          16,
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final progress = animation.value;
              return BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: 6 * progress,
                  sigmaY: 6 * progress,
                ),
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: (context.isAppDarkMode ? 0.34 : 0.18) * progress,
                  ),
                ),
              );
            },
          ),
        ),
        CustomSingleChildLayout(
          delegate: _ConversationMenuLayout(
            anchor,
            insets,
            animation,
            minWidth: bubbleAlignment == null ? 0 : _menuWidth,
            alignment: bubbleAlignment ?? Alignment.center,
          ),
          child: FadeTransition(
            opacity: bubbleAlignment == null
                ? animation
                : const AlwaysStoppedAnimation(1.0),
            child: SingleChildScrollView(
              primary: false,
              hitTestBehavior: HitTestBehavior.deferToChild,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  IgnorePointer(
                    child: ScaleTransition(
                      scale: animation.drive(Tween(begin: 0.98, end: 1.0)),
                      child: bubbleAlignment == null
                          ? Material(
                              color: context.shellCard,
                              elevation: 4,
                              borderRadius: BorderRadius.circular(18),
                              clipBehavior: Clip.antiAlias,
                              child: preview,
                            )
                          : AnimatedBuilder(
                              animation: animation,
                              builder: (context, child) => Opacity(
                                opacity: animation.status.isForwardOrCompleted
                                    ? 1
                                    : animation.value,
                                child: child,
                              ),
                              child: Align(
                                alignment: bubbleAlignment,
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: previewHeight,
                                  ),
                                  child: SizedBox(
                                    width: anchor.width,
                                    child: SingleChildScrollView(
                                      primary: false,
                                      physics:
                                          const NeverScrollableScrollPhysics(),
                                      child: ExcludeSemantics(
                                        child: HeroMode(
                                          enabled: false,
                                          child: Material(
                                            type: MaterialType.transparency,
                                            child: preview,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  FadeTransition(
                    opacity: bubbleAlignment == null
                        ? const AlwaysStoppedAnimation(1.0)
                        : animation,
                    child: Align(
                      alignment:
                          bubbleAlignment ?? AlignmentDirectional.centerStart,
                      child: SlideTransition(
                        position: animation.drive(
                          Tween(
                            begin: const Offset(0, -0.07),
                            end: Offset.zero,
                          ),
                        ),
                        child: SizedBox(
                          width: _menuWidth,
                          child: Material(
                            color: context.shellCard,
                            surfaceTintColor: Colors.transparent,
                            elevation: 10,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(color: context.shellDivider),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: items,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ConversationMenuLayout extends SingleChildLayoutDelegate {
  _ConversationMenuLayout(
    this.anchor,
    this.insets,
    this.animation, {
    required this.minWidth,
    required this.alignment,
  }) : super(relayout: animation);

  final Rect anchor;
  final EdgeInsets insets;
  final Animation<double> animation;
  final double minWidth;
  final Alignment alignment;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final width = math.min(
      math.max(anchor.width, minWidth),
      math.max(0.0, constraints.maxWidth - insets.horizontal),
    );
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: math.max(0.0, constraints.maxHeight - insets.vertical),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final horizontalFactor = (alignment.x + 1) / 2;
    final start = Offset(
      anchor.left + (anchor.width - childSize.width) * horizontalFactor,
      anchor.top,
    );
    final end = Offset(
      start.dx.clamp(
        insets.left,
        math.max(insets.left, size.width - insets.right - childSize.width),
      ),
      start.dy.clamp(
        insets.top,
        math.max(insets.top, size.height - insets.bottom - childSize.height),
      ),
    );
    return Offset.lerp(start, end, animation.value)!;
  }

  @override
  bool shouldRelayout(_ConversationMenuLayout oldDelegate) =>
      anchor != oldDelegate.anchor ||
      insets != oldDelegate.insets ||
      minWidth != oldDelegate.minWidth ||
      alignment != oldDelegate.alignment ||
      animation != oldDelegate.animation;
}
