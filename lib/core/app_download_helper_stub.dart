void downloadApkImpl({String url = '/app/lovecloud.apk', String filename = 'lovecloud.apk'}) {
  // No-op on mobile native
}

bool triggerPwaInstallImpl() => false;

bool isPwaStandaloneImpl() => false;

bool canPromptPwaInstallImpl() => false;

String getPwaPlatformImpl() => 'desktop';
