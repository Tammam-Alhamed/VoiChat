import 'package:flutter/material.dart';

/// Fits the full action label within its existing button bounds.
class ButtonLabel extends StatelessWidget {
  const ButtonLabel(
    this.label, {
    super.key,
    this.style,
    this.alignment = Alignment.center,
    this.textDirection,
    this.scaleWithSystem = false,
  });

  final String label;
  final TextStyle? style;
  final AlignmentGeometry alignment;
  final TextDirection? textDirection;

  /// Enables system scaling inside a button with a bounded width and height.
  final bool scaleWithSystem;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Text(
        label,
        style: style,
        textDirection: textDirection,
        maxLines: 1,
        softWrap: false,
        textScaler: scaleWithSystem ? null : TextScaler.noScaling,
      ),
    );
  }
}

/// Keeps Material's text-dependent button padding at its design size.
class FixedButtonLayout extends StatelessWidget {
  const FixedButtonLayout({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withNoTextScaling(child: child);
  }
}
