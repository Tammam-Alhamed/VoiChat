import 'package:flutter/material.dart';
import 'package:shoeebapk/core/themes/app_dark_colors.dart';
import 'package:shoeebapk/core/widgets/settings_app_bar.dart';
import 'package:shoeebapk/core/widgets/settings_widgets.dart';

import 'package:get/get.dart';
import '../session/presentation/controllers/session_controller.dart';

class LinkedDeviceScreen extends StatefulWidget {
  const LinkedDeviceScreen({super.key});

  @override
  State<LinkedDeviceScreen> createState() => _LinkedDeviceScreenState();
}

class _LinkedDeviceScreenState extends State<LinkedDeviceScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Get.find<SessionController>().verifySessionOrBlock();
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: context.shellBackground,
      appBar: SettingsAppBar(
        title: 'linked_device'.tr,
        useSettingsDirection: true,
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),

            Text(
              "Current Device",
              style: textTheme.bodySmall?.copyWith(
                color: context.shellTextSecondary,
              ),
            ),

            const SizedBox(height: 20),

            Expanded(
              child: GetBuilder<SessionController>(
                builder: (controller) {
                  final devices = controller.session?.linkedDevices ?? [];
                  return ListView.builder(
                    itemCount: devices.length,
                    itemBuilder: (context, index) {
                      final device = devices[index];
                      final title = [device.deviceName, device.deviceType]
                          .whereType<String>()
                          .where((text) => text.isNotEmpty)
                          .join(' - ');
                      final date = device.lastActivityAt
                          .toIso8601String()
                          .split('T')
                          .first;
                      final ipAddress = device.ipAddress;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.smartphone, size: 26),
                        title: Text(
                          title.isEmpty ? 'unknown' : title,
                          style: SettingsMetrics.rowTitleStyle(context),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            ipAddress == null || ipAddress.isEmpty
                                ? date
                                : '$date - $ipAddress',
                            textDirection: TextDirection.ltr,
                            textAlign: Directionality.of(context) ==
                                    TextDirection.rtl
                                ? TextAlign.right
                                : TextAlign.left,
                            style: textTheme.bodySmall?.copyWith(
                              color: context.shellTextSecondary,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ).withSettingsDirection(),
    );
  }
}
