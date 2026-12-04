// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:html' as html;

/// Opens a live front-facing browser video MediaStream via `getUserMedia`.
/// Returns `null` when unsupported, insecure context, or camera permission is denied.
Future<dynamic> openBrowserCameraStream() async {
  try {
    final mediaDevices = html.window.navigator.mediaDevices;
    if (mediaDevices == null) return null;
    return await mediaDevices.getUserMedia({
      'video': {'facingMode': 'user'},
      'audio': false,
    });
  } catch (_) {
    return null;
  }
}
