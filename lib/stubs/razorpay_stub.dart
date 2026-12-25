// lib/stubs/razorpay_stub.dart
//
// Web stub for razorpay_flutter.
// Selected by conditional import when dart.library.html is available.
// All payment operations are no-ops on web.

// ignore_for_file: avoid_classes_with_only_static_members

import 'package:dating/main.dart' show navigatorKey;
import 'package:flutter/material.dart';

class Razorpay {
  static const String EVENT_PAYMENT_SUCCESS = 'payment.success';
  static const String EVENT_PAYMENT_ERROR = 'payment.error';
  static const String EVENT_EXTERNAL_WALLET = 'payment.external_wallet';

  final Map<String, Function> _handlers = {};

  void open(Map<String, dynamic> options) {
    const msg = 'Razorpay checkout is currently available on mobile. Please use Stripe or Wallet on Web.';
    final errHandler = _handlers[EVENT_PAYMENT_ERROR];
    if (errHandler != null) {
      try {
        errHandler(PaymentFailureResponse(1, msg, null));
      } catch (_) {}
    }
    final ctx = navigatorKey.currentContext;
    if (ctx != null) {
      ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
        const SnackBar(content: Text(msg)),
      );
    }
  }

  void on(String event, Function handler) {
    _handlers[event] = handler;
  }

  void clear() {
    _handlers.clear();
  }
}

class PaymentSuccessResponse {
  final String? paymentId;
  final String? orderId;
  final String? signature;
  final Map<dynamic, dynamic>? data;
  PaymentSuccessResponse(this.paymentId, this.orderId, this.signature, [this.data]);
}

class PaymentFailureResponse {
  final int? code;
  final String? message;
  final Map<dynamic, dynamic>? error;
  PaymentFailureResponse(this.code, this.message, [this.error]);
}

class ExternalWalletResponse {
  final String? walletName;
  ExternalWalletResponse(this.walletName);
}
