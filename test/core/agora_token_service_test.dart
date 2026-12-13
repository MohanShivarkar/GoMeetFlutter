import 'package:dating/core/agora_token_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AgoraTokenService', () {
    test('rejects empty channel before network call', () async {
      final service = AgoraTokenService();
      final res = await service.fetchToken(
        channel: '   ',
        callType: 'video',
        fallbackAppId: '970CA35de60c44645bbae8a215061b33',
      );
      expect(res.success, isFalse);
      expect(res.message, contains('Invalid call channel'));
    });

    test('AgoraTokenResult defaults to testing mode with uid 0', () {
      const res = AgoraTokenResult(success: true, appId: 'abc');
      expect(res.mode, 'testing');
      expect(res.token, isEmpty);
      expect(res.uid, 0);
      expect(res.expiresIn, 3600);
    });
  });
}
