import 'package:flutter/material.dart';

/// Shared text roles for both application themes.
abstract final class AppTypography {
  static const _roles = TextTheme(
    displaySmall: TextStyle(
      fontSize: 40,
      height: 48 / 40,
      letterSpacing: 0,
      fontWeight: FontWeight.w700,
      fontFeatures: [FontFeature.tabularFigures()],
    ),
    headlineSmall: TextStyle(
      fontSize: 24,
      height: 30 / 24,
      letterSpacing: 0,
      fontWeight: FontWeight.w700,
    ),
    titleLarge: TextStyle(
      fontSize: 18,
      height: 24 / 18,
      letterSpacing: 0,
      fontWeight: FontWeight.w600,
    ),
    titleMedium: TextStyle(
      fontSize: 16,
      height: 22 / 16,
      letterSpacing: 0,
      fontWeight: FontWeight.w600,
    ),
    bodyLarge: TextStyle(
      fontSize: 16,
      height: 24 / 16,
      letterSpacing: 0,
      fontWeight: FontWeight.w400,
    ),
    bodyMedium: TextStyle(
      fontSize: 14,
      height: 20 / 14,
      letterSpacing: 0,
      fontWeight: FontWeight.w400,
    ),
    bodySmall: TextStyle(
      fontSize: 12,
      height: 16 / 12,
      letterSpacing: 0,
      fontWeight: FontWeight.w500,
    ),
    labelLarge: TextStyle(
      fontSize: 15,
      height: 20 / 15,
      letterSpacing: 0,
      fontWeight: FontWeight.w600,
    ),
  );

  static TextTheme apply(TextTheme base, {required Color color}) {
    return base.merge(_roles).apply(
      fontFamily: 'Roboto',
      fontFamilyFallback: const ['NotoSansArabic'],
      bodyColor: color,
      displayColor: color,
    );
  }
}
