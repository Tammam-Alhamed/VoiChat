import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/helpers/store_helper.dart';
import '../../core/themes/app_dark_colors.dart';
import '../../core/widgets/settings_app_bar.dart';
import '../../core/widgets/settings_widgets.dart';
import '../../app/di/injection_container.dart';

class NotificationsSettingsScreen extends StatefulWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen> {
  static const _settingsChannel = MethodChannel('com.voi.chat/settings');
  final StoreHelper _storeHelper = sl<StoreHelper>();

  late bool _inAppSound;
  late bool _vibrations;

  @override
  void initState() {
    super.initState();
    _inAppSound = _storeHelper.getInAppSoundEnabled();
    _vibrations = _storeHelper.getVibrationsEnabled();
  }

  Future<void> _openNotificationSettings() async {
    bool opened;
    try {
      opened =
          await _settingsChannel.invokeMethod<bool>(
            'openNotificationSettings',
          ) ??
          false;
    } on PlatformException {
      opened = false;
    } on MissingPluginException {
      opened = false;
    }

    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('device_notification_settings_error'.tr)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.shellBackground,
      appBar: SettingsAppBar(
        title: "notifications".tr,
        useSettingsDirection: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: SettingsMetrics.pagePadding,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),

            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
              SettingsRow(
                title: 'device_notification_settings'.tr,
                trailing: const SettingsChevron(),
                onTap: _openNotificationSettings,
              ),
              const SizedBox(height: 25),
            ],

            /// Other Section
            SettingsSectionHeader(title: "other".tr),
            const SizedBox(height: 6),

            /// In-App Sound
            _settingSwitchRow(
              title: 'notification_play_sound_in_app'.tr,
              value: _inAppSound,
              onChanged: (value) {
                setState(() => _inAppSound = value);
                _storeHelper.setInAppSoundEnabled(value);
              },
            ),

            /// Vibrations
            _settingSwitchRow(
              title: 'notification_vibrate_in_app'.tr,
              value: _vibrations,
              onChanged: (value) {
                setState(() => _vibrations = value);
                _storeHelper.setVibrationsEnabled(value);
              },
            ),
          ],
        ),
      ).withSettingsDirection(),
    );
  }

  Widget _settingSwitchRow({
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SettingsRow(
      title: title,
      onTap: () => onChanged(!value),
      trailing: SettingsSwitch(value: value, onChanged: onChanged),
    );
  }
}
