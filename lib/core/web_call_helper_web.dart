// Web implementation of WebCallHelper
// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;
import 'dart:js' as js;

class WebCallHelper {
  static void requestNotificationPermission() {
    try {
      if (js.context.hasProperty('agoraWebBridge')) {
        js.context['agoraWebBridge'].callMethod('requestNotificationPermission');
      }
    } catch (_) {}
  }

  static void showWebNotification(String title, String body, [String icon = '']) {
    try {
      if (js.context.hasProperty('agoraWebBridge')) {
        js.context['agoraWebBridge'].callMethod('showWebNotification', [title, body, icon]);
      }
    } catch (_) {}
  }

  static void playRingtone() {
    try {
      if (js.context.hasProperty('agoraWebBridge')) {
        js.context['agoraWebBridge'].callMethod('playRingtone');
      }
    } catch (_) {}
  }

  static void stopRingtone() {
    try {
      if (js.context.hasProperty('agoraWebBridge')) {
        js.context['agoraWebBridge'].callMethod('stopRingtone');
      }
    } catch (_) {}
  }

  static void openUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return;
    try {
      html.window.open(trimmed, '_blank', 'noopener,noreferrer');
      return;
    } catch (_) {}
    try {
      final anchor = html.AnchorElement(href: trimmed)
        ..target = '_blank'
        ..rel = 'noopener noreferrer'
        ..style.display = 'none';
      html.document.body?.append(anchor);
      anchor.click();
      anchor.remove();
    } catch (_) {
      try {
        html.window.location.href = trimmed;
      } catch (_) {}
    }
  }

  static void trackUserPresence(String uid) {
    try {
      if (js.context.hasProperty('agoraWebBridge')) {
        js.context['agoraWebBridge'].callMethod('trackUserPresence', [uid]);
      }
    } catch (_) {}
  }
}
