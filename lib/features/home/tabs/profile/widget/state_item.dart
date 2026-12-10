import 'package:flutter/material.dart';

import '../../../../../core/themes/app_dark_colors.dart';
import '../../../../../core/widgets/button_label.dart';

class StatItem extends StatelessWidget {
  final String number;
  final String label;

  const StatItem({super.key, required this.number, required this.label});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ButtonLabel(
          number,
          alignment: AlignmentDirectional.centerStart,
          scaleWithSystem: true,
          style: textTheme.titleLarge?.copyWith(
            color: context.shellTextPrimary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: textTheme.bodySmall?.copyWith(
            color: context.shellTextSecondary,
          ),
        ),
      ],
    );
  }
}
