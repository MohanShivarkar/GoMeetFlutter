import 'dart:convert';
import 'package:dating/core/api.dart';
import 'package:dating/core/config.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart'
    if (dart.library.html) 'package:dating/stubs/razorpay_stub.dart';

/// Unified Razorpay checkout controller for both Flutter Web PWA (Checkout.js)
/// and mobile (`razorpay_flutter`).
///
/// Uses server-side Order creation (`/api/razorpay_create_order.php`) and
/// HMAC-SHA256 verification (`/api/razorpay_verify_payment.php`) so amounts
/// and fulfillment cannot be tampered with client-side.
class RazorPayClass {
  Razorpay _razorpay = Razorpay();
  final Api _api = Api();

  bool _isBusy = false;
  bool get isBusy => _isBusy;

  // Pending verified-checkout callbacks & context
  String? _pendingUid;
  String? _pendingOrderId;
  Future<void> Function(Map<String, dynamic> verifiedData)? _onVerified;
  void Function(String errorMessage)? _onError;

  // Legacy callbacks (kept for backward compatibility)
  Function? _legacySuccess;
  Function? _legacyError;
  Function? _legacyWallet;

  void initiateRazorPay({
    required Function handlePaymentSuccess,
    required Function handlePaymentError,
    required Function handleExternalWallet,
  }) {
    _legacySuccess = handlePaymentSuccess;
    _legacyError = handlePaymentError;
    _legacyWallet = handleExternalWallet;

    _razorpay.clear();
    _razorpay = Razorpay();
    _razorpay.on(Razorpay.EVENT_PAYMENT_SUCCESS, _dispatchSuccess);
    _razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, _dispatchError);
    _razorpay.on(Razorpay.EVENT_EXTERNAL_WALLET, _dispatchExternalWallet);
  }

  void _dispatchSuccess(PaymentSuccessResponse response) {
    final verifiedCb = _onVerified;
    final uid = _pendingUid;
    final fallbackOrderId = _pendingOrderId;

    if (verifiedCb != null && uid != null && uid.isNotEmpty) {
      final orderId = (response.orderId ?? fallbackOrderId ?? '').trim();
      final paymentId = (response.paymentId ?? '').trim();
      final signature = (response.signature ?? '').trim();
      _verifyAndComplete(
        uid: uid,
        orderId: orderId,
        paymentId: paymentId,
        signature: signature,
        onVerified: verifiedCb,
        onError: _onError,
      );
      return;
    }

    _isBusy = false;
    _legacySuccess?.call(response);
  }

  void _dispatchError(PaymentFailureResponse response) {
    final errCb = _onError;
    _clearPending();
    final msg = (response.message ?? 'Payment cancelled or failed.').trim();
    if (errCb != null) {
      errCb(msg.isEmpty ? 'Payment cancelled.' : msg);
    } else if (_legacyError != null) {
      _legacyError!(response);
    } else {
      Fluttertoast.showToast(msg: msg);
    }
  }

  void _dispatchExternalWallet(ExternalWalletResponse response) {
    _legacyWallet?.call(response);
  }

  void _clearPending() {
    _isBusy = false;
    _pendingUid = null;
    _pendingOrderId = null;
    _onVerified = null;
    _onError = null;
  }

  Future<void> _verifyAndComplete({
    required String uid,
    required String orderId,
    required String paymentId,
    required String signature,
    required Future<void> Function(Map<String, dynamic> verifiedData) onVerified,
    void Function(String errorMessage)? onError,
  }) async {
    try {
      Fluttertoast.showToast(msg: 'Verifying payment...');
      final res = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.razorpayVerifyPaymentApi}',
        data: {
          'uid': uid,
          'razorpay_order_id': orderId,
          'razorpay_payment_id': paymentId,
          'razorpay_signature': signature,
        },
        options: Options(receiveTimeout: const Duration(seconds: 25)),
      );

      final Map<String, dynamic> payload = _decodeMap(res.data);
      if (res.statusCode == 200 && payload['Result']?.toString() == 'true') {
        _clearPending();
        await onVerified(payload);
      } else {
        final msg = (payload['ResponseMsg'] ?? 'Payment verification failed.').toString();
        _clearPending();
        if (onError != null) {
          onError(msg);
        } else {
          Fluttertoast.showToast(msg: msg);
        }
      }
    } catch (e) {
      debugPrint('Razorpay verify error: $e');
      _clearPending();
      const msg = 'Could not verify payment right now. If charged, it will auto-sync shortly.';
      if (onError != null) {
        onError(msg);
      } else {
        Fluttertoast.showToast(msg: msg);
      }
    }
  }

  /// End-to-end verified checkout for `plan`, `wallet`, or `package`.
  ///
  /// 1. Calls `/api/razorpay_create_order.php` on the PHP backend.
  /// 2. Opens Razorpay Checkout (Checkout.js on Web, native SDK on mobile).
  /// 3. Verifies signature via `/api/razorpay_verify_payment.php` and fulfills
  ///    the purchase atomically on the server before calling [onVerified].
  Future<void> startVerifiedCheckout({
    required BuildContext context,
    required String purpose, // 'plan' | 'wallet' | 'package'
    String? planId,
    String? packageId,
    double? amount,
    double wallAmt = 0,
    required Future<void> Function(Map<String, dynamic> verifiedData) onVerified,
    void Function(String errorMessage)? onError,
  }) async {
    if (_isBusy) {
      Fluttertoast.showToast(msg: 'Payment is already in progress...');
      return;
    }

    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    final uid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? '')
        .toString()
        .trim();
    if (uid.isEmpty) {
      const msg = 'Please sign in again to complete payment.';
      onError?.call(msg);
      Fluttertoast.showToast(msg: msg);
      return;
    }

    _isBusy = true;
    try {
      final reqBody = <String, dynamic>{
        'uid': uid,
        'purpose': purpose,
      };
      if (planId != null && planId.isNotEmpty) {
        reqBody['plan_id'] = planId;
      }
      if (packageId != null && packageId.isNotEmpty) {
        reqBody['package_id'] = packageId;
      }
      if (amount != null) {
        reqBody['amount'] = amount;
      }
      if (wallAmt > 0) {
        reqBody['wall_amt'] = wallAmt;
      }

      final res = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.razorpayCreateOrderApi}',
        data: reqBody,
        options: Options(receiveTimeout: const Duration(seconds: 25)),
      );

      final Map<String, dynamic> data = _decodeMap(res.data);
      if (res.statusCode != 200 || data['Result']?.toString() != 'true') {
        final msg = (data['ResponseMsg'] ?? 'Unable to start Razorpay checkout.').toString();
        _clearPending();
        if (onError != null) {
          onError(msg);
        } else {
          Fluttertoast.showToast(msg: msg);
        }
        return;
      }

      final keyId = (data['key_id'] ?? '').toString().trim();
      final orderId = (data['order_id'] ?? '').toString().trim();
      final amountPaise = int.tryParse((data['amount'] ?? '0').toString()) ?? 0;
      final currency = (data['currency'] ?? 'INR').toString().trim();
      final description = (data['description'] ?? 'LoveCloud Payment').toString();
      final prefillRaw = data['prefill'];
      final prefill = prefillRaw is Map
          ? Map<String, dynamic>.from(prefillRaw)
          : <String, dynamic>{};

      if (keyId.isEmpty || orderId.isEmpty || amountPaise <= 0) {
        const msg = 'Invalid Razorpay order received from server.';
        _clearPending();
        if (onError != null) {
          onError(msg);
        } else {
          Fluttertoast.showToast(msg: msg);
        }
        return;
      }

      _pendingUid = uid;
      _pendingOrderId = orderId;
      _onVerified = onVerified;
      _onError = onError;

      final options = <String, dynamic>{
        'key': keyId,
        'amount': amountPaise,
        'currency': currency,
        'order_id': orderId,
        'name': 'LoveCloud',
        'description': description,
        'timeout': 300,
        'retry': {'enabled': true, 'max_count': 2},
        'prefill': prefill,
        'theme': {'color': '#FF4458'},
      };

      _razorpay.open(options);
    } on DioException catch (e) {
      debugPrint('Razorpay create order Dio error: $e');
      final errMap = _decodeMap(e.response?.data);
      final msg = (errMap['ResponseMsg'] ?? 'Could not connect to payment server.').toString();
      _clearPending();
      if (onError != null) {
        onError(msg);
      } else {
        Fluttertoast.showToast(msg: msg);
      }
    } catch (e) {
      debugPrint('Razorpay create order error: $e');
      _clearPending();
      const msg = 'Unable to open Razorpay checkout right now.';
      if (onError != null) {
        onError(msg);
      } else {
        Fluttertoast.showToast(msg: msg);
      }
    }
  }

  /// Legacy direct checkout signature (preserved for compatibility).
  Future<void> openCheckout({
    required String key,
    required String amount,
    required String number,
    required String name,
    String email = '',
    String description = 'LoveCloud Payment',
    String currency = 'INR',
    String? orderId,
  }) async {
    final parsed = double.tryParse(amount.toString()) ?? 0.0;
    final options = <String, dynamic>{
      'key': key,
      'amount': (parsed * 100).round(),
      'currency': currency,
      'name': 'LoveCloud',
      'description': description,
      'timeout': 300,
      'retry': {'enabled': true, 'max_count': 2},
      'send_sms_hash': true,
      'prefill': {
        'contact': number,
        'name': name,
        if (email.isNotEmpty) 'email': email,
      },
      'theme': {'color': '#FF4458'},
    };
    if (orderId != null && orderId.isNotEmpty) {
      options['order_id'] = orderId;
    }
    try {
      _razorpay.open(options);
    } catch (e) {
      debugPrint('Razorpay openCheckout error: $e');
    }
  }

  static Map<String, dynamic> _decodeMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return <String, dynamic>{};
  }

  void desposRazorPay() {
    _clearPending();
    _razorpay.clear();
  }
}
