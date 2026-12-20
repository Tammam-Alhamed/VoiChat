import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../core/themes/app_dark_colors.dart';
import '../../core/widgets/settings_widgets.dart';

Future<void> showFollowVisibilitySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.shellSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) {
      final textTheme = Theme.of(context).textTheme;
      final inactiveColor = context.shellTextSecondary;
      final radio = ExcludeSemantics(
        child: Icon(Icons.radio_button_unchecked, color: inactiveColor),
      );

      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.themedColor(
                      Colors.grey.shade300,
                      AppDarkColors.border,
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'follow_visibility_title'.tr,
                textAlign: TextAlign.center,
                style: textTheme.headlineSmall?.copyWith(
                  color: context.shellTextPrimary,
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                enabled: false,
                child: SettingsRow(
                  leadingIcon: Icons.language_rounded,
                  title: 'follow_visibility_everyone'.tr,
                  subtitle: 'follow_visibility_everyone_desc'.tr,
                  titleColor: inactiveColor,
                  trailing: radio,
                ),
              ),
              Divider(height: 1, color: context.shellDivider),
              Semantics(
                enabled: false,
                child: SettingsRow(
                  leadingIcon: Icons.lock_outline_rounded,
                  title: 'follow_visibility_only_me'.tr,
                  subtitle: 'follow_visibility_only_me_desc'.tr,
                  titleColor: inactiveColor,
                  trailing: radio,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'follow_visibility_unavailable'.tr,
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(color: inactiveColor),
              ),
            ],
          ),
        ),
      );
    },
  );
}
