import 'package:dating/core/otp_service.dart';
import 'package:dating/presentation/widgets/otp_verification_sheet.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OtpService phone normalization', () {
    test('normalizeCountryCode strips extra pluses and non-digits', () {
      expect(OtpService.normalizeCountryCode('91'), '+91');
      expect(OtpService.normalizeCountryCode('+91'), '+91');
      expect(OtpService.normalizeCountryCode('++91'), '+91');
      expect(OtpService.normalizeCountryCode(' +1 '), '+1');
      expect(OtpService.normalizeCountryCode(''), '+91');
    });

    test('normalizeMobileDigits strips spaces and duplicate country prefix', () {
      expect(OtpService.normalizeMobileDigits('98765 43210', '+91'), '9876543210');
      expect(OtpService.normalizeMobileDigits('919876543210', '+91'), '9876543210');
      expect(OtpService.normalizeMobileDigits('+91-98765-43210', '91'), '9876543210');
    });

    test('formatE164 and formatDisplayPhone never produce double plus', () {
      expect(OtpService.formatE164('9876543210', '++91'), '+919876543210');
      expect(OtpService.formatDisplayPhone('9876543210', '++91'), '+91 9876543210');
    });
  });

  group('OtpService validation & error mapping', () {
    test('sendOtp rejects short phone numbers before network call', () async {
      final service = OtpService();
      final res = await service.sendOtp(
        mobile: '123',
        ccode: '+91',
        purpose: OtpPurpose.register,
      );
      expect(res.success, isFalse);
      expect(res.message, contains('valid mobile number'));
    });

    test('verifyOtp rejects non-6-digit codes before network call', () async {
      final service = OtpService();
      final res = await service.verifyOtp(
        mobile: '9876543210',
        ccode: '+91',
        purpose: OtpPurpose.forgotPassword,
        smsCode: '123',
        sendResult: const OtpSendResult(
          success: true,
          provider: 'Msg91',
          phoneE164: '+919876543210',
        ),
      );
      expect(res.success, isFalse);
      expect(res.message, contains('6-digit'));
    });

    test('friendlyFirebaseAuthError maps common codes to clear copy', () {
      expect(
        OtpService.friendlyFirebaseAuthError(
          FirebaseAuthException(code: 'operation-not-allowed'),
        ),
        contains('Firebase Console'),
      );
      expect(
        OtpService.friendlyFirebaseAuthError(
          FirebaseAuthException(code: 'unauthorized-domain'),
        ),
        contains('authorized'),
      );
      expect(
        OtpService.friendlyFirebaseAuthError(
          FirebaseAuthException(code: 'invalid-verification-code'),
        ),
        contains('Invalid OTP'),
      );
    });
  });

  group('showOtpVerificationSheet widget', () {
    testWidgets('renders normalized phone, resend countdown, and validates empty submit',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showOtpVerificationSheet(
                    context: context,
                    mobile: '9876543210',
                    ccode: '++91',
                    purpose: OtpPurpose.forgotPassword,
                    initialSendResult: const OtpSendResult(
                      success: true,
                      provider: 'Msg91',
                      phoneE164: '+919876543210',
                      cooldownSeconds: 30,
                    ),
                  );
                },
                child: const Text('Open OTP'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open OTP'));
      await tester.pumpAndSettle();

      expect(find.textContaining('+91 9876543210', findRichText: true), findsOneWidget);
      expect(find.text('Resend OTP in 30s'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.text('Please enter the 6-digit OTP code.'), findsOneWidget);

      // Dismiss cleanly so timer is disposed.
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
    });
  });
}
