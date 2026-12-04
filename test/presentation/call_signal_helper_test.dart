import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CallSignalHelper channel & config', () {
    test('generates deterministic channel ID regardless of participant order', () {
      expect(CallSignalHelper.channelIdFor('29', '30'), '29_30');
      expect(CallSignalHelper.channelIdFor('30', '29'), '29_30');
      expect(() => CallSignalHelper.channelIdFor('29', '29'), throwsArgumentError);
      expect(() => CallSignalHelper.channelIdFor('', '30'), throwsArgumentError);
    });

    test('resolves runtime Agora App ID or falls back safely', () {
      expect(CallSignalHelper.resolveAgoraAppId('custom-app-id'), 'custom-app-id');
      expect(CallSignalHelper.resolveAgoraAppId('   '), CallSignalHelper.defaultTestingAppId);
      expect(CallSignalHelper.resolveAgoraAppId(null), CallSignalHelper.defaultTestingAppId);
    });
  });

  group('CallSignalHelper incoming call guard', () {
    final now = DateTime(2026, 12, 2, 20, 45, 0);

    Map<String, dynamic> validInvite({
      String status = 'ringing',
      String callerId = '29',
      String channel = '29_30',
      DateTime? timestamp,
    }) =>
        {
          'status': status,
          'callerId': callerId,
          'callerName': 'QA A',
          'channel': channel,
          'callType': 'video',
          'timestamp': Timestamp.fromDate(timestamp ?? now.subtract(const Duration(seconds: 5))),
        };

    test('accepts a fresh ringing call from an unblocked user', () {
      expect(
        CallSignalHelper.shouldAcceptIncomingCall(
          data: validInvite(),
          myUid: '30',
          now: now,
        ),
        isTrue,
      );
    });

    test('rejects stale ghost ringing calls older than maxAgeSeconds', () {
      expect(
        CallSignalHelper.shouldAcceptIncomingCall(
          data: validInvite(timestamp: now.subtract(const Duration(seconds: 120))),
          myUid: '30',
          now: now,
        ),
        isFalse,
      );
    });

    test('rejects calls from blocked users, self-calls, non-ringing states, and overlapping calls', () {
      expect(
        CallSignalHelper.shouldAcceptIncomingCall(
          data: validInvite(callerId: '29'),
          myUid: '30',
          blockedUids: {'29'},
          now: now,
        ),
        isFalse,
      );
      expect(
        CallSignalHelper.shouldAcceptIncomingCall(
          data: validInvite(callerId: '30'),
          myUid: '30',
          now: now,
        ),
        isFalse,
      );
      expect(
        CallSignalHelper.shouldAcceptIncomingCall(
          data: validInvite(status: 'ended'),
          myUid: '30',
          now: now,
        ),
        isFalse,
      );
      expect(
        CallSignalHelper.shouldAcceptIncomingCall(
          data: validInvite(),
          myUid: '30',
          isAlreadyInCall: true,
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('CallSignalHelper payload & formatting', () {
    test('buildInvitePayload normalizes callType and strips multi-photo delimiter', () {
      final ts = Timestamp.fromDate(DateTime(2026, 12, 2, 20, 45));
      final payload = CallSignalHelper.buildInvitePayload(
        channelId: '29_30',
        callerId: '29',
        callerName: ' Priya ',
        callerPic: r'images/a.jpg$;images/b.jpg',
        callType: 'AUDIO',
        timestamp: ts,
      );
      expect(payload['channel'], '29_30');
      expect(payload['callerId'], '29');
      expect(payload['callerName'], 'Priya');
      expect(payload['callerPic'], 'images/a.jpg');
      expect(payload['callType'], 'audio');
      expect(payload['status'], 'ringing');
      expect(payload['timestamp'], ts);
    });

    test('formatDuration handles seconds, minutes, hours, and negative clamp', () {
      expect(CallSignalHelper.formatDuration(const Duration(seconds: -5)), '00:00');
      expect(CallSignalHelper.formatDuration(Duration.zero), '00:00');
      expect(CallSignalHelper.formatDuration(const Duration(seconds: 59)), '00:59');
      expect(CallSignalHelper.formatDuration(const Duration(minutes: 5, seconds: 7)), '05:07');
      expect(CallSignalHelper.formatDuration(const Duration(hours: 1, minutes: 2, seconds: 3)), '01:02:03');
    });
  });
}
