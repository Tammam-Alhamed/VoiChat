import 'package:flutter/material.dart';
import 'package:shoeebapk/core/themes/app_dark_colors.dart';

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
    return Scaffold(
      backgroundColor: context.shellBackground,
      appBar: AppBar(
        leadingWidth: 44,
        titleSpacing: 4,
        backgroundColor: context.shellBackground,
        elevation: 0,
        foregroundColor: context.shellTextPrimary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new),
          onPressed: () {
            Navigator.pop(context);
          },
        ),
        title: Text(
          "Linked Device",
          style: TextStyle(
            color: context.shellTextPrimary,
            fontSize: 22,
            fontFamily: 'Roboto',
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),

            const Text(
              "Current Device",
              style: TextStyle(
                color: Color(0xFF7A7A7A),
                fontSize: 12,
                fontFamily: 'SF Pro',
                fontWeight: FontWeight.w500,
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
                          style: const TextStyle(
                            fontSize: 18,
                            fontFamily: 'Open Sans',
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            ipAddress == null || ipAddress.isEmpty
                                ? date
                                : '$date - $ipAddress',
                            style: TextStyle(
                              color: context.shellTextSecondary,
                              fontSize: 12,
                              fontFamily: 'SF Pro',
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
      ),
    );
  }
}
