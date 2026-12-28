// lib/stubs/razorpay_stub.dart
//
// Flutter Web implementation of the Razorpay SDK surface, backed by
// Razorpay Checkout.js (`web/razorpay_web_helper.js`).
// Selected by conditional import when `dart.library.html` is available.

// ignore_for_file: avoid_classes_with_only_static_members, avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:convert';
import 'dart:js' as js;

class Razorpay {
  static const String EVENT_PAYMENT_SUCCESS = 'payment.success';
  static const String EVENT_PAYMENT_ERROR = 'payment.error';
  static const String EVENT_EXTERNAL_WALLET = 'payment.external_wallet';

  final Map<String, Function> _handlers = {};

  void open(Map<String, dynamic> options) {
    final successHandler = _handlers[EVENT_PAYMENT_SUCCESS];
    final errorHandler = _handlers[EVENT_PAYMENT_ERROR];

    try {
      if (!js.context.hasProperty('LoveCloudRazorpay')) {
        _emitError(
          errorHandler,
          1,
          'Razorpay Checkout script is not loaded yet. Please refresh and try again.',
        );
        return;
      }

      final bridge = js.context['LoveCloudRazorpay'];
      final payload = jsonEncode(options);

      final onSuccess = (dynamic paymentId, dynamic orderId, dynamic signature) {
        if (successHandler != null) {
          try {
            successHandler(
              PaymentSuccessResponse(
                paymentId?.toString(),
                orderId?.toString(),
                signature?.toString(),
              ),
            );
          } catch (_) {}
        }
      };

      final onError = (dynamic code, dynamic message) {
        final errCode = int.tryParse(code?.toString() ?? '') ?? 1;
        final errMsg = (message?.toString() ?? 'Payment could not be completed.').trim();
        _emitError(errorHandler, errCode, errMsg);
      };

      bridge.callMethod('open', [payload, onSuccess, onError]);
    } catch (e) {
      _emitError(errorHandler, 1, 'Unable to open Razorpay Checkout: $e');
    }
  }

  void _emitError(Function? handler, int code, String message) {
    if (handler != null) {
      try {
        handler(PaymentFailureResponse(code, message, null));
      } catch (_) {}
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
