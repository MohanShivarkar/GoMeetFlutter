import 'dart:async';
import 'dart:convert';

import 'package:dating/core/config.dart';
import 'package:dating/data/localdatabase.dart';
import 'package:dating/main.dart';
import 'package:dating/presentation/screens/splash_bording/auth_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:fluttertoast/fluttertoast.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';

class Api {
  final Dio _dio = Dio();
  static bool _handlingAuthExpiry = false;

  static const Set<String> _publicAuthPaths = {
    Config.userLogin,
    Config.regiseruser,
    Config.socialLogin,
    Config.mobileCheck,
    Config.forgetPassword,
    Config.logoutApi,
  };

  Api() {
    _dio.options.baseUrl = Config.baseUrl;
    _dio.options.headers = Map<String, dynamic>.from(Config.header);
    _dio.options.connectTimeout = const Duration(seconds: 20);
    _dio.options.receiveTimeout = const Duration(seconds: 25);

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            final token = await Preferences.getAuthToken();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
              options.headers['X-Auth-Token'] = token;
            }
          } catch (_) {}
          handler.next(options);
        },
        onError: (error, handler) async {
          if (_isSessionExpiredResponse(error)) {
            unawaited(_handleSessionExpired());
          }
          handler.next(error);
        },
      ),
    );

    if (kDebugMode) {
      _dio.interceptors.add(
        PrettyDioLogger(
          requestHeader: false,
          requestBody: true,
          error: true,
          responseBody: true,
        ),
      );
    }
  }

  static bool isAuthRequiredError(DioException error) => _isSessionExpiredResponse(error);

  static bool _isSessionExpiredResponse(DioException error) {
    final status = error.response?.statusCode;
    if (status != 401) return false;
    final path = error.requestOptions.path;
    for (final publicPath in _publicAuthPaths) {
      if (path.endsWith(publicPath)) {
        return false;
      }
    }
    dynamic data = error.response?.data;
    if (data is String) {
      try {
        data = jsonDecode(data);
      } catch (_) {}
    }
    if (data is Map) {
      return data['code']?.toString() == 'AUTH_REQUIRED';
    }
    return false;
  }

  static Future<void> _handleSessionExpired() async {
    if (_handlingAuthExpiry) return;
    _handlingAuthExpiry = true;
    try {
      await Preferences.clear();
      try {
        Fluttertoast.showToast(msg: 'Session expired. Please sign in again.');
      } catch (_) {}
      navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AuthScreen.authScreenRoute,
        (route) => false,
      );
    } finally {
      Future.delayed(const Duration(seconds: 2), () {
        _handlingAuthExpiry = false;
      });
    }
  }

  Dio get sendRequest => _dio;
}
