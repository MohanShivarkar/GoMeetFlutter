import 'package:dating/core/web_call_helper.dart';

/// Web NotificationService implementation backed by the Browser Notification API.
class NotificationService {
  Future<void> initialize() async {
    WebCallHelper.requestNotificationPermission();
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    WebCallHelper.showWebNotification(title, body);
  }

  Future<void> cancelNotification(int id) async {}

  Future<void> cancelAllNotifications() async {}
}
