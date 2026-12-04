import 'dart:convert';
import 'package:dio/dio.dart';

/// Outcome of a legacy PHP API action (`{"Result": "true"|"false",
/// "ResponseMsg": ...}`), normalised for both HTTP success and Dio errors so
/// callers never silently ignore a failed request.
class ApiActionResult {
  const ApiActionResult({
    required this.success,
    required this.message,
    this.isNetworkError = false,
    this.data = const {},
  });

  static const String networkMessage =
      'No internet connection. Please check your network and try again.';

  final bool success;
  final String message;
  final bool isNetworkError;
  final Map<String, dynamic> data;

  static bool parseBool(dynamic value) =>
      value == true || value == 1 || value?.toString().toLowerCase() == 'true';

  static Map<String, dynamic>? _asMap(dynamic data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String && data.trim().startsWith('{')) {
      try {
        final decoded = jsonDecode(data);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  factory ApiActionResult.fromResponseData(dynamic data,
      {String fallback = 'Something went wrong. Please try again.'}) {
    final map = _asMap(data);
    if (map == null) {
      return ApiActionResult(success: false, message: fallback);
    }
    final message = map['ResponseMsg']?.toString().trim() ?? '';
    return ApiActionResult(
      success: parseBool(map['Result']),
      message: message.isEmpty ? fallback : message,
      data: map,
    );
  }

  factory ApiActionResult.fromError(Object error,
      {String fallback = 'Something went wrong. Please try again.'}) {
    if (error is DioException) {
      final responseMap = _asMap(error.response?.data);
      if (responseMap != null) {
        final parsed =
            ApiActionResult.fromResponseData(responseMap, fallback: fallback);
        return ApiActionResult(
            success: false, message: parsed.message, data: parsed.data);
      }
      switch (error.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.sendTimeout:
          return const ApiActionResult(
              success: false, message: networkMessage, isNetworkError: true);
        default:
          break;
      }
    }
    return ApiActionResult(success: false, message: fallback);
  }
}
