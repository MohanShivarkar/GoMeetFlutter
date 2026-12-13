// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:js' as js;

void downloadApkImpl({String url = '/app/lovecloud.apk', String filename = 'lovecloud.apk'}) {
  if (triggerPwaInstallImpl()) {
    return;
  }

  final anchor = html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..target = '_blank';
  html.document.body?.children.add(anchor);
  anchor.click();
  anchor.remove();
}

bool triggerPwaInstallImpl() {
  try {
    if (js.context.hasProperty('installLoveCloudPwa')) {
      final res = js.context.callMethod('installLoveCloudPwa');
      return res?.toString() == 'prompted';
    }
  } catch (_) {}
  return false;
}

bool isPwaStandaloneImpl() {
  try {
    if (js.context.hasProperty('isLoveCloudStandalone')) {
      return js.context.callMethod('isLoveCloudStandalone') == true;
    }
  } catch (_) {}
  return false;
}

bool canPromptPwaInstallImpl() {
  try {
    if (js.context.hasProperty('canPromptLoveCloudInstall')) {
      return js.context.callMethod('canPromptLoveCloudInstall') == true;
    }
  } catch (_) {}
  return false;
}

String getPwaPlatformImpl() {
  try {
    if (js.context.hasProperty('getLoveCloudPlatform')) {
      final p = js.context.callMethod('getLoveCloudPlatform')?.toString();
      if (p == 'ios' || p == 'android' || p == 'desktop') {
        return p!;
      }
    }
  } catch (_) {}
  return 'desktop';
}
