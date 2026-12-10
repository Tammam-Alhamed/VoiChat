import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shoeebapk/core/widgets/button_label.dart';

/// Asks the host whether to go back to a live that is still running.
/// Pops with true (resume) or false (end it).
class ResumeLiveDialog extends StatelessWidget {
  const ResumeLiveDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return AlertDialog(
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text('Your live is still on', style: textTheme.titleLarge),
      content: Text(
        'You were disconnected from your live stream. Go back to it? Your goal and progress are saved.',
        style: textTheme.bodyMedium,
      ),
      actions: [
        FixedButtonLayout(
          child: TextButton(
            onPressed: () => Get.back(result: false),
            child: ButtonLabel(
              'End live',
              style: textTheme.labelLarge?.copyWith(color: Colors.redAccent),
            ),
          ),
        ),
        FixedButtonLayout(
          child: TextButton(
            onPressed: () => Get.back(result: true),
            child: ButtonLabel(
              'Resume',
              style: textTheme.labelLarge?.copyWith(
                color: const Color(0xFF6A3BF5),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
