import 'package:dating/core/push_notification_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PushNotificationPayload parsing', () {
    test('parses message, match, audio_call, and video_call payloads', () {
      final msg = PushNotificationPayload.fromMap({
        'type': 'message',
        'id': '29',
        'name': 'Priya',
        'propic': 'images/other_pic/p1.jpg\$;images/other_pic/p2.jpg',
      });
      expect(msg.type, PushNotificationType.message);
      expect(msg.senderId, '29');
      expect(msg.senderName, 'Priya');
      expect(msg.senderPic, 'images/other_pic/p1.jpg');

      final match = PushNotificationPayload.fromMap({
        'type': 'match',
        'id': '30',
        'name': 'Kabir',
      });
      expect(match.type, PushNotificationType.match);
      expect(match.senderId, '30');

      final audio = PushNotificationPayload.fromMap({
        'id': '29',
        'name': 'Priya',
        'Audio': 'call_29_30',
      });
      expect(audio.type, PushNotificationType.audioCall);
      expect(audio.channelId, 'call_29_30');

      final video = PushNotificationPayload.fromMap({
        'id': '29',
        'name': 'Priya',
        'vcId': 'vc_29_30',
      });
      expect(video.type, PushNotificationType.videoCall);
      expect(video.channelId, 'vc_29_30');
    });

    test('parses web service worker click query parameters', () {
      final uri = Uri.parse(
        'https://lovecloud24.com/?push_type=video_call&push_uid=29&push_name=Priya&push_pic=images/p1.jpg&push_channel=room_29_30',
      );
      final parsed = PushNotificationPayload.fromUri(uri);
      expect(parsed, isNotNull);
      expect(parsed!.type, PushNotificationType.videoCall);
      expect(parsed.senderId, '29');
      expect(parsed.senderName, 'Priya');
      expect(parsed.senderPic, 'images/p1.jpg');
      expect(parsed.channelId, 'room_29_30');
      expect(parsed.toDataMap()['vcId'], 'room_29_30');

      expect(
        PushNotificationPayload.fromUri(Uri.parse('https://lovecloud24.com/')),
        isNull,
      );
    });
  });
}
