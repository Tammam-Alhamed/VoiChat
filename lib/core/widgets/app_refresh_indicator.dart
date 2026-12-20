import 'package:flutter/material.dart';

/// The pull-to-refresh indicator shared by Home and the other screens.
class AppRefreshIndicator extends RefreshIndicator {
  const AppRefreshIndicator({
    super.key,
    required super.onRefresh,
    required super.child,
  }) : super(color: const Color(0xFFB862E1));
}
