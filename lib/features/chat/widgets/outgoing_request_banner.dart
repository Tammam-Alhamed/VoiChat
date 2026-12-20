import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/themes/app_dark_colors.dart';

class OutgoingRequestBanner extends StatelessWidget {
  const OutgoingRequestBanner({super.key, required this.onUpgrade});

  final VoidCallback onUpgrade;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final titleStyle = textTheme.bodyMedium?.copyWith(
      color: context.shellTextPrimary,
      fontWeight: FontWeight.w600,
    );
    final bodyStyle = textTheme.bodySmall?.copyWith(
      color: context.shellTextSecondary,
      fontWeight: FontWeight.w400,
    );
    final actionStyle = textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final bodySize = bodyStyle?.fontSize;
    final largeText =
        bodySize != null &&
        MediaQuery.textScalerOf(context).scale(bodySize) > bodySize * 1.35;
    final accent = context.themedColor(
      const Color(0xFF6044FF),
      const Color(0xFFD8B6FF),
    );
    final description = 'message_request_sent_desc'.tr;
    const plan = 'SVIP';
    final planIndex = description.indexOf(plan);

    final clock = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .08),
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.schedule_rounded, size: 20, color: accent),
    );
    final message = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('message_request_sent_title'.tr, style: titleStyle),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            text: planIndex < 0
                ? description
                : description.substring(0, planIndex),
            children: [
              if (planIndex >= 0) ...[
                TextSpan(
                  text: plan,
                  style: TextStyle(
                    color: accent,
                    fontWeight: actionStyle?.fontWeight,
                  ),
                ),
                TextSpan(text: description.substring(planIndex + plan.length)),
              ],
            ],
          ),
          style: bodyStyle,
        ),
      ],
    );
    final upgrade = TextButton(
      onPressed: onUpgrade,
      style: TextButton.styleFrom(
        foregroundColor: accent,
        textStyle: actionStyle,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Flexible(child: Text('svip_upgrade'.tr)),
          const SizedBox(width: 2),
          const Icon(Icons.chevron_right_rounded, size: 16),
        ],
      ),
    );
    final divider = VerticalDivider(
      width: 12,
      indent: 4,
      endIndent: 4,
      color: context.shellDivider,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Material(
        color: context.themedColor(const Color(0xFFF5F2FF), AppDarkColors.card),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 290 || largeText) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        clock,
                        const SizedBox(width: 10),
                        Expanded(child: message),
                      ],
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: upgrade,
                    ),
                  ],
                );
              }

              return IntrinsicHeight(
                child: Row(
                  children: [
                    clock,
                    divider,
                    Expanded(child: message),
                    divider,
                    SizedBox(width: 90, child: upgrade),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
