import 'package:flutter/material.dart';
import 'app_download_helper_stub.dart'
    if (dart.library.html) 'app_download_helper_web.dart';

class AppDownloadHelper {
  static void downloadApk({String url = '/app/lovecloud.apk', String filename = 'lovecloud.apk'}) {
    downloadApkImpl(url: url, filename: filename);
  }

  static bool triggerPwaInstall() {
    return triggerPwaInstallImpl();
  }

  static bool get isStandalone => isPwaStandaloneImpl();

  static bool get canPromptInstall => canPromptPwaInstallImpl();

  static String get platform => getPwaPlatformImpl();

  static void showInstallDialog(
    BuildContext context, {
    bool? isStandaloneOverride,
    bool? canPromptOverride,
    String? platformOverride,
  }) {
    final installed = isStandaloneOverride ?? isStandalone;
    final canPrompt = canPromptOverride ?? canPromptInstall;
    final currentPlatform = platformOverride ?? platform;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161224),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withOpacity(0.12)),
        ),
        contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        titlePadding: EdgeInsets.zero,
        title: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFFFF9933), Color(0xFFFF4458)]),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: Row(
            children: [
              Icon(
                installed ? Icons.check_circle_rounded : Icons.install_mobile_rounded,
                color: Colors.white,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  installed ? "LoveCloud Installed" : "Install LoveCloud App",
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        content: SingleChildScrollView(
          child: installed
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.verified_rounded, color: Color(0xFF00A884), size: 22),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            "You're already using the installed LoveCloud app!",
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 10),
                    Text(
                      "You have full-screen mode, faster startup, and push notification support enabled.",
                      style: TextStyle(fontSize: 13, color: Colors.white70, height: 1.4),
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    const Text(
                      "Install LoveCloud on your device for full-screen mode, faster loading, and instant notifications:",
                      style: TextStyle(fontSize: 13, color: Colors.white70, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    if (currentPlatform == 'ios') ...[
                      _iosCard(highlighted: true),
                      const SizedBox(height: 14),
                      _androidCard(ctx, canPrompt: canPrompt, highlighted: false),
                    ] else ...[
                      _androidCard(ctx, canPrompt: canPrompt, highlighted: true),
                      const SizedBox(height: 14),
                      _iosCard(highlighted: false),
                    ],
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Close", style: TextStyle(color: Colors.white70)),
          ),
        ],
      ),
    );
  }

  static Widget _androidCard(
    BuildContext ctx, {
    required bool canPrompt,
    required bool highlighted,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(highlighted ? 0.10 : 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlighted
              ? const Color(0xFF4CAF50).withOpacity(0.6)
              : Colors.white.withOpacity(0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.android_rounded, color: Color(0xFF4CAF50), size: 22),
              SizedBox(width: 8),
              Text(
                "Android / Chrome",
                style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white, fontSize: 14),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            canPrompt
                ? "Tap 'Install Web App Now' below to add LoveCloud directly to your Home screen."
                : "1. Open Chrome menu (⋮) in the top right\n2. Tap 'Install app' or 'Add to Home screen'\n3. Tap 'Install' to confirm",
            style: const TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
          ),
          if (canPrompt) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 38,
              child: ElevatedButton.icon(
                onPressed: () {
                  triggerPwaInstall();
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF4CAF50),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                ),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text(
                  "Install Web App Now",
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Widget _iosCard({required bool highlighted}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(highlighted ? 0.10 : 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlighted
              ? const Color(0xFFFF4458).withOpacity(0.6)
              : Colors.white.withOpacity(0.1),
        ),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.apple_rounded, color: Colors.white, size: 22),
              SizedBox(width: 8),
              Text(
                "iPhone / iPad (Safari)",
                style: TextStyle(fontWeight: FontWeight.w700, color: Colors.white, fontSize: 14),
              ),
            ],
          ),
          SizedBox(height: 6),
          Text(
            "1. Open LoveCloud in Safari\n2. Tap the Share button (⍐) at the bottom\n3. Scroll & tap 'Add to Home Screen'\n4. Tap 'Add' in the top right (enables iOS notifications)",
            style: TextStyle(fontSize: 12, color: Colors.white70, height: 1.4),
          ),
        ],
      ),
    );
  }
}
