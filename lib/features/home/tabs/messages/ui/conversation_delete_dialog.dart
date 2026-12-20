import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../../core/themes/app_dark_colors.dart';

Future<bool> confirmConversationDeletion(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: context.shellCard,
      title: Text('messages_delete_chat'.tr),
      content: Text('messages_delete_chat_desc'.tr),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('cancel'.tr),
        ),
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('delete'.tr),
        ),
      ],
    ),
  );
  return confirmed == true;
}
