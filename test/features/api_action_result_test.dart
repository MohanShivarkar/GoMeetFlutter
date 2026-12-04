import 'package:dating/core/api_result.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiActionResult', () {
    test('parses successful PHP API responses', () {
      final result = ApiActionResult.fromResponseData({
        'ResponseCode': '200',
        'Result': 'true',
        'ResponseMsg': 'Profile BLOCK Successfully!!!',
      });
      expect(result.success, isTrue);
      expect(result.message, 'Profile BLOCK Successfully!!!');
      expect(result.isNetworkError, isFalse);
    });

    test('parses rejected responses and falls back on empty messages', () {
      final result = ApiActionResult.fromResponseData({
        'ResponseCode': '403',
        'Result': 'false',
        'ResponseMsg': '',
      }, fallback: 'Fallback error');
      expect(result.success, isFalse);
      expect(result.message, 'Fallback error');
    });

    test('extracts server error body from DioException responses', () {
      final req = RequestOptions(path: '/acc_delete.php');
      final error = DioException(
        requestOptions: req,
        response: Response(
          requestOptions: req,
          statusCode: 403,
          data: {
            'ResponseCode': '403',
            'Result': 'false',
            'ResponseMsg': 'The password you entered is incorrect.',
          },
        ),
        type: DioExceptionType.badResponse,
      );
      final result = ApiActionResult.fromError(error);
      expect(result.success, isFalse);
      expect(result.isNetworkError, isFalse);
      expect(result.message, 'The password you entered is incorrect.');
    });

    test('parses JSON-encoded string responses from text/json endpoints', () {
      final result = ApiActionResult.fromResponseData(
        '{"ResponseCode":"200","Result":"true","ResponseMsg":"Profile Unblock Successfully!!!"}',
      );
      expect(result.success, isTrue);
      expect(result.message, 'Profile Unblock Successfully!!!');
      expect(result.data['Result'], 'true');
    });

    test('handles invalid non-JSON string responses with fallback', () {
      final result = ApiActionResult.fromResponseData(
        '<html>502 Bad Gateway</html>',
        fallback: 'Unable to parse response.',
      );
      expect(result.success, isFalse);
      expect(result.message, 'Unable to parse response.');
    });

    test('flags connection timeouts as network errors', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/report.php'),
        type: DioExceptionType.connectionTimeout,
      );
      final result = ApiActionResult.fromError(error);
      expect(result.success, isFalse);
      expect(result.isNetworkError, isTrue);
      expect(result.message, ApiActionResult.networkMessage);
    });
  });
}
