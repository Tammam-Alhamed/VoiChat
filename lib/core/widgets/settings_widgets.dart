import 'package:flutter/material.dart';
import '../localization/localization_service.dart';
import '../themes/app_dark_colors.dart';

extension SettingsDirection on Widget {
  /// Gives the settings content its Arabic reading direction.
  Widget withSettingsDirection() => LocalizationService.isArabic
      ? Directionality(textDirection: TextDirection.rtl, child: this)
      : this;
}

/// Shared building blocks for the settings-style screens (Account, Privacy,
/// Notifications, Account Center...). Shares row spacing and the gap
/// between icons and text.
///
/// The matching top bar lives in `settings_app_bar.dart` (SettingsAppBar).

class SettingsMetrics {
  SettingsMetrics._();

  /// Horizontal padding used by every settings page body.
  static const double pagePadding = 18;

  /// Gap between a leading icon/avatar and the title text in a settings row.
  static const double iconTextGap = 12;

  /// Vertical padding inside a settings row (tappable area height).
  static const double rowVerticalPadding = 10;

  /// Standard toggle (Switch) size — identical on every page.
  static const double switchScale = 0.85;

  /// Grey used for section headers, subtitles and secondary text.
  static const Color secondaryText = Color(0xFF7A7A7A);

  static TextStyle? rowTitleStyle(BuildContext context, {Color? color}) {
    return Theme.of(context).textTheme.titleMedium?.copyWith(
      color: color ?? context.shellTextPrimary,
      fontWeight: FontWeight.w400,
    );
  }
}

/// The app's settings toggle with one fixed size everywhere
/// (Privacy page vs Notifications page must look identical).
class SettingsSwitch extends StatelessWidget {
  const SettingsSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      child: SizedBox(
        width: 64,
        height: 40,
        child: Transform.scale(
          scale: SettingsMetrics.switchScale,
          child: Switch(
            value: value,
            activeTrackColor: const Color(0xFF7B13E2),
            inactiveTrackColor: const Color(0xFFE3E3E3),
            thumbColor: WidgetStateProperty.all(Colors.white),
            trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}


/// Small grey caption that groups the rows below it.
class SettingsSectionHeader extends StatelessWidget {
  const SettingsSectionHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: context.shellTextSecondary),
      ),
    );
  }
}

/// A single settings row: optional leading icon, title, optional subtitle,
/// optional trailing widget (chevron / lock / add) and tap handler.
/// Used on Account, Privacy and any other option-list page.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleDirection,
    this.leadingIcon,
    this.trailing,
    this.onTap,
    this.titleColor,
    this.titleStyle,
  });

  final String title;
  final String? subtitle;
  final TextDirection? subtitleDirection;
  final IconData? leadingIcon;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? titleColor;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final effectiveTitleStyle =
        titleStyle ?? SettingsMetrics.rowTitleStyle(context, color: titleColor);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          vertical: SettingsMetrics.rowVerticalPadding,
        ),
        child: Row(
          children: [
            if (leadingIcon != null) ...[
              Icon(leadingIcon, size: 24),
              const SizedBox(width: SettingsMetrics.iconTextGap),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: effectiveTitleStyle),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      textDirection: subtitleDirection,
                      textAlign: Directionality.of(context) == TextDirection.rtl
                          ? TextAlign.right
                          : TextAlign.left,
                      style: textTheme.bodyMedium?.copyWith(
                        color: context.shellTextSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: SettingsMetrics.iconTextGap),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Standard right chevron used as the trailing of navigation rows.
class SettingsChevron extends StatelessWidget {
  const SettingsChevron({super.key});

  @override
  Widget build(BuildContext context) {
    return const Icon(
      Icons.chevron_right,
      size: 24,
      color: SettingsMetrics.secondaryText,
    );
  }
}
