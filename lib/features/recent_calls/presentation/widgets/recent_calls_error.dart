import 'package:flutter/material.dart';

import '../../../../core/widgets/app_state_view.dart';

class RecentCallsError extends StatelessWidget {
  final String errorMessage;
  final bool isOffline;
  final VoidCallback onRetry;

  const RecentCallsError({
    super.key,
    required this.errorMessage,
    this.isOffline = false,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return AppStateView.error(
      message: errorMessage,
      isOffline: isOffline,
      onRetry: onRetry,
    );
  }
}
