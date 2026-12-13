import 'web_connectivity_bridge_stub.dart'
    if (dart.library.html) 'web_connectivity_bridge_web.dart';

class WebConnectivityBridge {
  static bool get isOnline => isBrowserOnlineImpl();
  static Stream<bool> get onStatusChanged => browserOnlineStreamImpl();
}
