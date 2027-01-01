// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;

class WebPushBridge {
  static bool _listenerAttached = false;

  /// Registers the Firebase Messaging web push service worker (`/firebase-messaging-sw.js`)
  /// and listens for `notificationclick` messages posted from the service worker.
  static Future<void> initialize({
    required void Function(Map<String, dynamic> data) onNotificationClick,
  }) async {
    try {
      final sw = html.window.navigator.serviceWorker;
      if (sw == null) return;
      try {
        await sw.register('/app/firebase-messaging-sw.js');
      } catch (_) {
        try {
          await sw.register('/firebase-messaging-sw.js');
        } catch (_) {
          // Registration may fail on non-HTTPS non-localhost origins; ignore gracefully.
        }
      }
      if (_listenerAttached) return;
      _listenerAttached = true;
      sw.addEventListener('message', (html.Event event) {
        if (event is html.MessageEvent && event.data is Map) {
          final payload = Map<String, dynamic>.from(event.data as Map);
          if (payload['source'] == 'lovecloud_push_click' &&
              payload['data'] is Map) {
            onNotificationClick(
              Map<String, dynamic>.from(payload['data'] as Map),
            );
          }
        }
      });
    } catch (_) {}
  }

  static Uri? currentUri() {
    try {
      return Uri.tryParse(html.window.location.href);
    } catch (_) {
      return null;
    }
  }
}
