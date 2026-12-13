import 'package:dating/core/api.dart';
import 'package:dating/core/api_result.dart';
import 'package:dating/core/config.dart';
import 'package:dio/dio.dart';

class AgoraTokenResult {
  final bool success;
  final String appId;
  final String token;
  final int uid;
  final String mode;
  final int expiresIn;
  final String message;

  const AgoraTokenResult({
    required this.success,
    this.appId = '',
    this.token = '',
    this.uid = 0,
    this.mode = 'testing',
    this.expiresIn = 3600,
    this.message = '',
  });
}

/// Fetches server-signed Agora RTC AccessToken2 credentials from `/api/agora_token.php`.
///
/// Works seamlessly in both:
/// - **Production Mode** (`AGORA_APP_CERTIFICATE` configured on server): returns a
///   signed `007...` RTC token bound to the authenticated user's numeric UID.
/// - **Testing Mode** (no App Certificate yet): returns `token: ''` with server-verified
///   participant & block checks still enforced.
class AgoraTokenService {
  final Api _api;

  AgoraTokenService({Api? api}) : _api = api ?? Api();

  Future<AgoraTokenResult> fetchToken({
    required String channel,
    required String callType,
    required String fallbackAppId,
  }) async {
    final cleanedChannel = channel.trim();
    if (cleanedChannel.isEmpty) {
      return const AgoraTokenResult(
        success: false,
        message: 'Invalid call channel.',
      );
    }

    try {
      final Response response = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.agoraTokenApi}',
        data: {
          'channel': cleanedChannel,
          'call_type': callType,
        },
      );

      final parsed = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to prepare call session.',
      );
      if (!parsed.success) {
        return AgoraTokenResult(
          success: false,
          message: parsed.message,
        );
      }

      final appId = (parsed.data['app_id'] ?? fallbackAppId).toString().trim();
      final token = (parsed.data['token'] ?? '').toString().trim();
      final uid = int.tryParse((parsed.data['uid'] ?? '0').toString()) ?? 0;
      final mode = (parsed.data['mode'] ?? 'testing').toString().trim();
      final expiresIn =
          int.tryParse((parsed.data['expires_in'] ?? '3600').toString()) ?? 3600;

      return AgoraTokenResult(
        success: true,
        appId: appId.isNotEmpty ? appId : fallbackAppId,
        token: token,
        uid: uid,
        mode: mode,
        expiresIn: expiresIn,
        message: parsed.message,
      );
    } on DioException catch (e) {
      // Backwards-compatible fallback ONLY if backend hasn't deployed agora_token.php yet.
      if (e.response?.statusCode == 404 && fallbackAppId.trim().isNotEmpty) {
        return AgoraTokenResult(
          success: true,
          appId: fallbackAppId.trim(),
          token: '',
          uid: 0,
          mode: 'testing',
        );
      }
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to authorize call right now.',
      );
      return AgoraTokenResult(
        success: false,
        message: err.message,
      );
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to authorize call right now.',
      );
      return AgoraTokenResult(
        success: false,
        message: err.message,
      );
    }
  }
}
