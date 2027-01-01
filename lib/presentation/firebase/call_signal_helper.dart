import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;

/// Pure-Dart call signaling & lifecycle helpers shared across BottomBar,
/// ChattingPage, PickUpCall, AudioCallingScreen, PickUpAudioCall, and VideoCall.
class CallSignalHelper {
  /// Default LoveCloud Agora App ID (used when `tbl_setting.agora_app_id`
  /// hasn't been fetched yet). Primary Certificate stays strictly server-side.
  static const String defaultTestingAppId = 'dfbc153e47e34ecba358f528b5880ad7';

  static const int incomingCallMaxAgeSeconds = 45;
  static const int outgoingRingTimeoutSeconds = 45;

  /// Process-wide active call guard shared by BottomBar, CallDeepLinkScreen,
  /// PickUpCall, VideoCall, and PickUpAudioCall to prevent duplicate ringing.
  static bool isInActiveCall = false;

  static void resetCallState() {
    isInActiveCall = false;
  }

  /// Deterministic Agora channel ID for two distinct user IDs.
  static String channelIdFor(String uidA, String uidB) =>
      ChatServices.conversationIdFor(uidA, uidB);

  /// Resolves the Agora App ID cleanly without returning an empty string.
  static String resolveAgoraAppId(String? runtimeKey) {
    final trimmed = (runtimeKey ?? '').trim();
    return trimmed.isNotEmpty ? trimmed : defaultTestingAppId;
  }

  /// Validates whether a `user_calls/{uid}` Firestore document represents a
  /// fresh, legitimate incoming call that should ring the current user.
  static bool shouldAcceptIncomingCall({
    required Map<String, dynamic> data,
    required String myUid,
    Set<String> blockedUids = const {},
    bool isAlreadyInCall = false,
    DateTime? now,
    int maxAgeSeconds = incomingCallMaxAgeSeconds,
  }) {
    if (isAlreadyInCall) return false;
    final status = (data['status'] ?? '').toString().trim().toLowerCase();
    if (status != 'ringing') return false;

    final callerId = (data['callerId'] ?? '').toString().trim();
    final channel = (data['channel'] ?? '').toString().trim();
    if (callerId.isEmpty || channel.isEmpty || callerId == myUid.trim()) {
      return false;
    }
    if (blockedUids.contains(callerId)) {
      return false;
    }

    final rawTs = data['timestamp'];
    DateTime? callTime;
    if (rawTs is Timestamp) {
      callTime = rawTs.toDate();
    } else if (rawTs is DateTime) {
      callTime = rawTs;
    } else if (rawTs is int) {
      callTime = DateTime.fromMillisecondsSinceEpoch(rawTs);
    }
    if (callTime != null) {
      final reference = now ?? DateTime.now();
      final ageSeconds = reference.difference(callTime).inSeconds;
      // Reject ghost ringing notifications left over from earlier sessions.
      if (ageSeconds > maxAgeSeconds || ageSeconds < -60) {
        return false;
      }
    }
    return true;
  }

  /// Builds the Firestore `user_calls/{targetUid}` invite payload.
  static Map<String, dynamic> buildInvitePayload({
    required String channelId,
    required String callerId,
    required String callerName,
    required String callerPic,
    required String callType,
    dynamic timestamp,
  }) {
    final normalizedType = callType.toLowerCase() == 'audio' ? 'audio' : 'video';
    return {
      'channel': channelId,
      'callerId': callerId.trim(),
      'callerName': callerName.trim().isEmpty ? 'User' : callerName.trim(),
      'callerPic': ChatServices.firstProfileImage(callerPic),
      'callType': normalizedType,
      'status': 'ringing',
      'timestamp': timestamp ?? FieldValue.serverTimestamp(),
    };
  }

  /// Formats call elapsed duration as `MM:SS` (or `HH:MM:SS` over 1 hour).
  static String formatDuration(Duration elapsed) {
    final totalSeconds = elapsed.inSeconds < 0 ? 0 : elapsed.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  /// Returns `true` if a Navigator route name (e.g. `/call` or `/call?type=video`)
  /// targets the incoming call deep-link destination.
  static bool isCallDeepLink(String? routeName) {
    final raw = (routeName ?? '').trim();
    if (raw.isEmpty) return false;
    final uri = Uri.tryParse(raw);
    if (uri == null) return false;
    final normalizedPath = uri.path.replaceAll(RegExp(r'/+$'), '');
    return normalizedPath == '/call';
  }

  /// Extracts a normalized call type hint (`'audio'` or `'video'`) from a `/call`
  /// deep-link route, or `null` if unspecified/invalid. Ignores untrusted room/UID params.
  static String? parseCallDeepLinkType(String? routeName) {
    if (!isCallDeepLink(routeName)) return null;
    final uri = Uri.tryParse((routeName ?? '').trim());
    final rawType = (uri?.queryParameters['type'] ?? '').trim().toLowerCase();
    if (rawType == 'audio' || rawType == 'video') {
      return rawType;
    }
    return null;
  }

  /// Returns `true` when a browser [Uri] (via path or hash fragment, e.g.
  /// `https://lovecloud24.com/app/#/call?type=video`) targets the `/call` deep link.
  static bool isCallDeepLinkUri(Uri? uri) {
    if (uri == null) return false;
    if (isCallDeepLink(uri.path)) return true;
    final fragment = uri.fragment.trim();
    if (fragment.isNotEmpty) {
      final normalized = fragment.startsWith('/') ? fragment : '/$fragment';
      if (isCallDeepLink(normalized)) return true;
    }
    return false;
  }

  /// Extracts the call type hint from a full browser [Uri] (path or hash fragment).
  static String? parseCallDeepLinkTypeFromUri(Uri? uri) {
    if (uri == null) return null;
    if (isCallDeepLink(uri.path)) {
      final raw = (uri.queryParameters['type'] ?? '').trim().toLowerCase();
      return (raw == 'audio' || raw == 'video') ? raw : null;
    }
    final fragment = uri.fragment.trim();
    if (fragment.isNotEmpty) {
      final normalized = fragment.startsWith('/') ? fragment : '/$fragment';
      return parseCallDeepLinkType(normalized);
    }
    return null;
  }
}
