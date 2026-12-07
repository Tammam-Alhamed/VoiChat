import 'session_user.dart';
import 'user_device.dart';

/// Everything the app needs to know about the current session: the user,
/// badge counters and the user's active devices.
class SessionData {
  SessionUser? user;
  bool isBlocked;
  String country;
  int unseen;
  int unReadMessages;
  List<UserDevice> userDevices;

  List<UserDevice> get linkedDevices {
    final devices = <(String, String, String, String), UserDevice>{};
    for (final device in userDevices) {
      final key = _linkedDeviceKey(device);
      final previous = devices[key];
      if (previous == null ||
          device.lastActivityAt.isAfter(previous.lastActivityAt)) {
        devices[key] = device;
      }
    }
    return devices.values.toList();
  }

  (String, String, String, String) _linkedDeviceKey(UserDevice device) {
    final type = device.deviceType?.trim().toLowerCase() ?? '';
    final deviceId = device.deviceId?.trim() ?? '';
    final token = device.fcmToken?.trim() ?? '';
    final hasDeviceId =
        deviceId.isNotEmpty &&
        deviceId.toLowerCase() != 'unknown' &&
        deviceId.toLowerCase() != 'null';
    final hasToken = token.isNotEmpty && token != 'null' && token != 'unknown';

    // Android historically sent its build ID. A push token distinguishes
    // installations that share that build identifier when one is available.
    if (hasToken && (type == 'android' || !hasDeviceId)) {
      return (device.userId, 'installation', type, token);
    }
    if (hasDeviceId) {
      final model = type == 'android'
          ? device.deviceName?.trim().toLowerCase() ?? ''
          : '';
      return (device.userId, 'device', '$type:$model', deviceId);
    }
    return (device.userId, 'record', type, device.id);
  }

  SessionData({
    this.user,
    required this.isBlocked,
    required this.country,
    required this.unseen,
    required this.unReadMessages,
    required this.userDevices,
  });
}
