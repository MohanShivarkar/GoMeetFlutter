import 'package:dating/core/app_toast.dart';
import 'package:dating/core/error_tracker.dart';
import 'package:dating/core/feature_flag_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ErrorTracker security & redaction', () {
    setUp(() {
      ErrorTracker.instance.clearBuffer();
      ErrorTracker.instance.onReport = null;
    });

    test('redacts sensitive map keys and inline Bearer/JWT tokens', () {
      final redacted = ErrorTracker.redactSensitive({
        'uid': 101,
        'password': 'SuperSecretPassword!',
        'auth_token': 'abc123xyz',
        'razorpay_signature': 'deadbeef',
        'otp': '123456',
        'note':
            'Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.signatureVal123',
        'nested': {'api_key': 'rzp_test_secret', 'ok': 'visible'},
      }) as Map<String, dynamic>;

      expect(redacted['uid'], 101);
      expect(redacted['password'], '[REDACTED]');
      expect(redacted['auth_token'], '[REDACTED]');
      expect(redacted['razorpay_signature'], '[REDACTED]');
      expect(redacted['otp'], '[REDACTED]');
      expect(redacted['note'], isNot(contains('eyJhbGci')));
      expect((redacted['nested'] as Map)['api_key'], '[REDACTED]');
      expect((redacted['nested'] as Map)['ok'], 'visible');
    });

    test('generates unique correlation IDs and bounds ring buffer size', () {
      final id1 = ErrorTracker.instance.generateCorrelationId();
      final id2 = ErrorTracker.instance.generateCorrelationId();
      expect(id1, startsWith('lc-'));
      expect(id1, isNot(equals(id2)));

      for (int i = 0; i < ErrorTracker.maxBufferedRecords + 15; i++) {
        ErrorTracker.instance.captureError(
          Exception('Error #$i password=leak$i'),
          null,
          source: 'unit_test',
        );
      }

      final records = ErrorTracker.instance.recentErrors;
      expect(records.length, ErrorTracker.maxBufferedRecords);
      expect(records.last.message, isNot(contains('leak')));
      expect(records.last.message, contains('password=[REDACTED]'));
    });
  });

  group('FeatureFlagService safe defaults and payload application', () {
    setUp(() {
      FeatureFlagService.instance.resetToDefaults();
    });

    test('exposes safe defaults before network fetch', () {
      final svc = FeatureFlagService.instance;
      expect(svc.isEnabled('video_calling'), isTrue);
      expect(svc.isEnabled('totp_mfa'), isTrue);
      expect(svc.isEnabled('experimental_ui'), isFalse);
      expect(svc.isCacheFresh, isFalse);
    });

    test('applies valid server flags and ignores malformed payloads safely', () {
      final svc = FeatureFlagService.instance;
      svc.applyServerPayload('not-valid-json');
      expect(svc.isEnabled('video_calling'), isTrue);

      svc.applyServerPayload({
        'Result': 'true',
        'flags': {
          'video_calling': false,
          'experimental_ui': '1',
        },
      });
      expect(svc.isEnabled('video_calling'), isFalse);
      expect(svc.isEnabled('experimental_ui'), isTrue);
      expect(svc.isCacheFresh, isTrue);
    });
  });

  group('AppToast feedback & safe Undo snackbar', () {
    setUp(() {
      AppToast.resetDedupeForTest();
    });

    testWidgets('shows Undo snackbar and invokes callback on tap',
        (WidgetTester tester) async {
      bool undone = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  AppToast.withUndo(
                    context,
                    message: 'Notification dismissed',
                    onUndo: () => undone = true,
                  );
                },
                child: const Text('Dismiss'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.text('Notification dismissed'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(undone, isTrue);
    });
  });
}
