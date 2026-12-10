import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';
import '../themes/app_dark_colors.dart';

/// Shared empty, error, and offline states for page content.
class AppStateView extends StatelessWidget {
  final IconData? icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? iconColor;
  final bool _contentStyle;
  final bool _offlineStyle;

  const AppStateView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.iconColor,
    bool contentStyle = false,
  }) : _contentStyle = contentStyle,
       _offlineStyle = false;

  AppStateView.offline({super.key, required VoidCallback onRetry})
    : icon = Icons.wifi_off_rounded,
      title = 'no_internet_connection'.tr,
      message = 'no_internet_connection_desc'.tr,
      actionLabel = 'retry'.tr,
      onAction = onRetry,
      iconColor = null,
      _contentStyle = false,
      _offlineStyle = true;

  /// A failed request — same icon and "Retry" button everywhere.
  factory AppStateView.error({
    Key? key,
    String? title,
    String? message,
    bool isOffline = false,
    required VoidCallback onRetry,
  }) {
    if (isOffline) return AppStateView.offline(key: key, onRetry: onRetry);

    return AppStateView(
      key: key,
      icon: Icons.wifi_off_rounded,
      title: title ?? 'something_went_wrong'.tr,
      message: message ?? 'check_connection_retry'.tr,
      actionLabel: 'retry'.tr,
      onAction: onRetry,
    );
  }

  /// Nothing to show. The action is optional — omit it for a plain empty
  /// list, pass onGoBack for a dead-end screen (banned/blocked/not found).
  factory AppStateView.empty({
    Key? key,
    IconData? icon = Icons.inbox_rounded,
    String? title,
    String? message,
    String? actionLabel,
    VoidCallback? onGoBack,
  }) {
    return AppStateView(
      key: key,
      icon: icon,
      title: title ?? 'nothing_here_yet'.tr,
      message: message,
      actionLabel: onGoBack != null ? (actionLabel ?? 'go_back'.tr) : null,
      onAction: onGoBack,
    );
  }

  /// Centers the title and message in an empty content area.
  factory AppStateView.centeredEmpty({
    Key? key,
    required String title,
    required String message,
  }) {
    return AppStateView(
      key: key,
      icon: null,
      title: title,
      message: message,
      contentStyle: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_offlineStyle) return _buildOffline(context);

    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(_contentStyle ? 24 : 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: (iconColor ?? Colors.black).withOpacity(0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 40, color: iconColor ?? Colors.black),
              ),
              const SizedBox(height: 20),
            ],
            Text(
              title,
              textAlign: TextAlign.center,
              style: textTheme.titleLarge?.copyWith(
                color: context.shellTextPrimary,
              ),
            ),
            if (message != null) ...[
              SizedBox(height: _contentStyle ? 11 : 8),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(
                  color: context.shellTextSecondary,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              SizedBox(
                width: 200,
                height: 46,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(30),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(30),
                      onTap: onAction,
                      child: Center(
                        child: ButtonLabel(
                          actionLabel!,
                          scaleWithSystem: true,
                          style: textTheme.labelLarge?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOffline(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accent = context.themedColor(
      const Color(0xFF7B13E2),
      AppDarkColors.accent,
    );

    return ColoredBox(
      color: context.shellBackground,
      child: Center(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 68, color: context.shellTextPrimary),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: textTheme.headlineSmall?.copyWith(
                  fontSize: 22,
                  color: context.shellTextPrimary,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: textTheme.bodyLarge?.copyWith(
                    color: context.shellTextSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: 172,
                height: 44,
                child: OutlinedButton(
                  onPressed: onAction,
                  style: OutlinedButton.styleFrom(
                    shape: const StadiumBorder(),
                    side: BorderSide(color: accent, width: 1.4),
                    foregroundColor: accent,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: ButtonLabel(actionLabel!, scaleWithSystem: true),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
