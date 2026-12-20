import 'dart:async';

import 'package:dating/core/api.dart';
import 'package:dating/core/api_result.dart';
import 'package:dating/core/config.dart';
import 'package:dating/features/auth/services/phone_auth_web_service.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

enum OtpPurpose {
  register('register'),
  forgotPassword('forgot_password'),
  changeMobile('change_mobile');

  final String apiValue;
  const OtpPurpose(this.apiValue);
}

class OtpSendResult {
  final bool success;
  final bool otpRequired;
  final String provider;
  final String phoneE164;
  final int cooldownSeconds;
  final int expiresInSeconds;
  final int retryAfterSeconds;
  final String message;
  final ConfirmationResult? webConfirmationResult;
  final String? mobileVerificationId;

  const OtpSendResult({
    required this.success,
    this.otpRequired = true,
    this.provider = '',
    this.phoneE164 = '',
    this.cooldownSeconds = 30,
    this.expiresInSeconds = 300,
    this.retryAfterSeconds = 0,
    this.message = '',
    this.webConfirmationResult,
    this.mobileVerificationId,
  });
}

class OtpVerifyResult {
  final bool success;
  final String otpToken;
  final String message;

  const OtpVerifyResult({
    required this.success,
    this.otpToken = '',
    this.message = '',
  });
}

/// Unified Phone/SMS OTP service supporting Firebase Phone Auth, MSG91, and Twilio
/// with server-side verification and single-use `otp_token` issuance.
class OtpService {
  final Api _api;
  final PhoneAuthWebService? _webPhoneAuthOverride;

  OtpService({
    Api? api,
    PhoneAuthWebService? webPhoneAuth,
  })  : _api = api ?? Api(),
        _webPhoneAuthOverride = webPhoneAuth;

  static String normalizeCountryCode(String raw, {String fallback = '+91'}) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return fallback;
    return '+$digits';
  }

  static String normalizeMobileDigits(String rawMobile, String ccode) {
    var digits = rawMobile.replaceAll(RegExp(r'[^0-9]'), '');
    final codeDigits = ccode.replaceAll(RegExp(r'[^0-9]'), '');
    if (codeDigits.isNotEmpty &&
        digits.length > 10 &&
        digits.startsWith(codeDigits)) {
      digits = digits.substring(codeDigits.length);
    }
    return digits;
  }

  static String formatE164(String mobile, String ccode) {
    final normalizedCode = normalizeCountryCode(ccode);
    final normalizedMobile = normalizeMobileDigits(mobile, normalizedCode);
    return '$normalizedCode$normalizedMobile';
  }

  static String formatDisplayPhone(String mobile, String ccode) {
    final normalizedCode = normalizeCountryCode(ccode);
    final normalizedMobile = normalizeMobileDigits(mobile, normalizedCode);
    return '$normalizedCode $normalizedMobile';
  }

  static String friendlyFirebaseAuthError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-phone-number':
          return 'Please enter a valid mobile number with country code.';
        case 'too-many-requests':
          return 'Too many OTP attempts. Please wait a few minutes and try again.';
        case 'quota-exceeded':
          return 'SMS quota temporarily reached. Please try again later.';
        case 'captcha-check-failed':
          return 'reCAPTCHA verification failed. Please refresh and try again.';
        case 'operation-not-allowed':
          final msg = (error.message ?? '').toLowerCase();
          if (msg.contains('region')) {
            return 'SMS is not enabled for this country/region in Firebase Console (SMS region policy).';
          }
          if (msg.contains('billing')) {
            return 'Firebase Blaze billing is required to send real SMS to this number.';
          }
          return 'Phone sign-in is not enabled in Firebase Console yet.';
        case 'billing-not-enabled':
          return 'Firebase Blaze billing is required to send real SMS to this number.';
        case 'unauthorized-domain':
          return 'This domain is not authorized in Firebase Auth settings.';
        case 'invalid-verification-code':
          return 'Invalid OTP code. Please check and try again.';
        case 'code-expired':
        case 'session-expired':
          return 'OTP has expired. Please tap Resend OTP.';
        default:
          return error.message ?? 'Phone verification failed (${error.code}).';
      }
    }
    return 'Unable to complete phone verification. Please try again.';
  }

  Future<OtpSendResult> sendOtp({
    required String mobile,
    required String ccode,
    required OtpPurpose purpose,
  }) async {
    final normalizedCode = normalizeCountryCode(ccode);
    final normalizedMobile = normalizeMobileDigits(mobile, normalizedCode);
    if (normalizedMobile.length < 6 || normalizedMobile.length > 15) {
      return const OtpSendResult(
        success: false,
        message: 'Please enter a valid mobile number.',
      );
    }

    try {
      final Response response = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.otpSendApi}',
        data: {
          'mobile': normalizedMobile,
          'ccode': normalizedCode,
          'purpose': purpose.apiValue,
        },
      );

      final parsed = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to send OTP right now.',
      );
      if (!parsed.success) {
        final retryAfter = int.tryParse(
              (parsed.data['retry_after'] ?? '0').toString(),
            ) ??
            0;
        return OtpSendResult(
          success: false,
          retryAfterSeconds: retryAfter,
          message: parsed.message,
        );
      }

      final otpRequired = parsed.data['otp_required'] != false;
      final provider = (parsed.data['provider'] ?? '').toString().trim();
      final phoneE164 = (parsed.data['phone_e164'] ??
              formatE164(normalizedMobile, normalizedCode))
          .toString()
          .trim();
      final cooldown = int.tryParse(
            (parsed.data['cooldown'] ?? '30').toString(),
          ) ??
          30;
      final expiresIn = int.tryParse(
            (parsed.data['expires_in'] ?? '300').toString(),
          ) ??
          300;

      if (!otpRequired) {
        return OtpSendResult(
          success: true,
          otpRequired: false,
          provider: provider,
          phoneE164: phoneE164,
          message: parsed.message,
        );
      }

      if (provider == 'Firebase') {
        return await _sendFirebaseOtp(
          phoneE164: phoneE164,
          cooldown: cooldown,
          expiresIn: expiresIn,
        );
      }

      return OtpSendResult(
        success: true,
        otpRequired: true,
        provider: provider,
        phoneE164: phoneE164,
        cooldownSeconds: cooldown,
        expiresInSeconds: expiresIn,
        message: parsed.message,
      );
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to send OTP right now. Please try again.',
      );
      return OtpSendResult(
        success: false,
        message: err.message,
      );
    }
  }

  Future<OtpSendResult> _sendFirebaseOtp({
    required String phoneE164,
    required int cooldown,
    required int expiresIn,
  }) async {
    try {
      if (kIsWeb) {
        final service = _webPhoneAuthOverride ?? PhoneAuthWebService();
        final confirmation = await service.sendOtp(phoneE164);
        return OtpSendResult(
          success: true,
          otpRequired: true,
          provider: 'Firebase',
          phoneE164: phoneE164,
          cooldownSeconds: cooldown,
          expiresInSeconds: expiresIn,
          message: 'OTP sent successfully.',
          webConfirmationResult: confirmation,
        );
      }

      final completer = Completer<OtpSendResult>();
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phoneE164,
        verificationCompleted: (PhoneAuthCredential credential) {},
        verificationFailed: (FirebaseAuthException e) {
          if (!completer.isCompleted) {
            completer.complete(
              OtpSendResult(
                success: false,
                provider: 'Firebase',
                phoneE164: phoneE164,
                message: friendlyFirebaseAuthError(e),
              ),
            );
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          if (!completer.isCompleted) {
            completer.complete(
              OtpSendResult(
                success: true,
                otpRequired: true,
                provider: 'Firebase',
                phoneE164: phoneE164,
                cooldownSeconds: cooldown,
                expiresInSeconds: expiresIn,
                message: 'OTP sent successfully.',
                mobileVerificationId: verificationId,
              ),
            );
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {},
      );
      return await completer.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () => const OtpSendResult(
          success: false,
          provider: 'Firebase',
          message: 'OTP request timed out. Please try again.',
        ),
      );
    } catch (e) {
      return OtpSendResult(
        success: false,
        provider: 'Firebase',
        phoneE164: phoneE164,
        message: friendlyFirebaseAuthError(e),
      );
    }
  }

  Future<OtpVerifyResult> verifyOtp({
    required String mobile,
    required String ccode,
    required OtpPurpose purpose,
    required String smsCode,
    required OtpSendResult sendResult,
  }) async {
    final cleanedCode = smsCode.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanedCode.length != 6) {
      return const OtpVerifyResult(
        success: false,
        message: 'Please enter the 6-digit OTP code.',
      );
    }

    final normalizedCode = normalizeCountryCode(ccode);
    final normalizedMobile = normalizeMobileDigits(mobile, normalizedCode);

    try {
      final Map<String, dynamic> payload = {
        'mobile': normalizedMobile,
        'ccode': normalizedCode,
        'purpose': purpose.apiValue,
      };

      if (sendResult.provider == 'Firebase') {
        UserCredential credential;
        if (kIsWeb && sendResult.webConfirmationResult != null) {
          credential = await sendResult.webConfirmationResult!.confirm(cleanedCode);
        } else if (sendResult.mobileVerificationId != null &&
            sendResult.mobileVerificationId!.isNotEmpty) {
          final phoneCred = PhoneAuthProvider.credential(
            verificationId: sendResult.mobileVerificationId!,
            smsCode: cleanedCode,
          );
          credential = await FirebaseAuth.instance.signInWithCredential(phoneCred);
        } else {
          return const OtpVerifyResult(
            success: false,
            message: 'OTP session expired. Please tap Resend OTP.',
          );
        }

        final idToken = await credential.user?.getIdToken(true);
        if (idToken == null || idToken.trim().isEmpty) {
          return const OtpVerifyResult(
            success: false,
            message: 'Unable to retrieve Firebase verification token.',
          );
        }
        payload['firebase_id_token'] = idToken;
      } else {
        payload['otp'] = cleanedCode;
      }

      final Response response = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.otpVerifyApi}',
        data: payload,
      );

      final parsed = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Invalid OTP. Please try again.',
      );
      if (!parsed.success) {
        return OtpVerifyResult(
          success: false,
          message: parsed.message,
        );
      }

      final otpToken = (parsed.data['otp_token'] ?? '').toString().trim();
      if (otpToken.isEmpty) {
        return const OtpVerifyResult(
          success: false,
          message: 'Server did not return a verification token.',
        );
      }

      return OtpVerifyResult(
        success: true,
        otpToken: otpToken,
        message: parsed.message,
      );
    } on FirebaseAuthException catch (e) {
      return OtpVerifyResult(
        success: false,
        message: friendlyFirebaseAuthError(e),
      );
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Invalid OTP. Please try again.',
      );
      return OtpVerifyResult(
        success: false,
        message: err.message,
      );
    }
  }
}
