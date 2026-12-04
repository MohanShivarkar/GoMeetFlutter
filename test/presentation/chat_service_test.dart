import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/presentation/firebase/chat_bubble.dart';
import 'package:dating/presentation/firebase/chat_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChatServices conversation identity', () {
    test('uses the same room ID for either participant order', () {
      expect(ChatServices.conversationIdFor('29', '30'), '29_30');
      expect(ChatServices.conversationIdFor('30', '29'), '29_30');
      expect(ChatServices.conversationIdFor(' 29 ', ' 30 '), '29_30');
    });

    test('rejects missing and identical participants', () {
      expect(
        () => ChatServices.conversationIdFor('', '30'),
        throwsArgumentError,
      );
      expect(
        () => ChatServices.conversationIdFor('29', '29'),
        throwsArgumentError,
      );
    });
  });

  group('ChatServices image and room metadata helpers', () {
    test('extracts first usable photo from delimiter-separated strings', () {
      expect(
        ChatServices.firstProfileImage(r'images/other_pic/a.jpg$;images/other_pic/b.jpg'),
        'images/other_pic/a.jpg',
      );
      expect(ChatServices.firstProfileImage(r'null$;images/other_pic/b.jpg'), 'images/other_pic/b.jpg');
      expect(ChatServices.firstProfileImage('null'), '');
      expect(ChatServices.firstProfileImage('  '), '');
      expect(ChatServices.firstProfileImage(null), '');
    });

    test('resolves relative and absolute avatar URLs cleanly', () {
      expect(
        ChatServices.resolveAvatarUrl(r'images/a.jpg$;images/b.jpg', 'https://lovecloud24.com/api/'),
        'https://lovecloud24.com/api/images/a.jpg',
      );
      expect(
        ChatServices.resolveAvatarUrl('/images/a.jpg', 'https://lovecloud24.com/api'),
        'https://lovecloud24.com/api/images/a.jpg',
      );
      expect(
        ChatServices.resolveAvatarUrl('https://cdn.example.com/u.png', 'https://lovecloud24.com/api/'),
        'https://cdn.example.com/u.png',
      );
      expect(ChatServices.resolveAvatarUrl('null', 'https://lovecloud24.com/api/'), '');
    });

    test('reads unread counts safely and clamps negatives', () {
      expect(
        ChatServices.unreadCountForUser({'unreadCounts': {'29': 3, '30': 0}}, '29'),
        3,
      );
      expect(
        ChatServices.unreadCountForUser({'unreadCounts': {'29': '5'}}, '29'),
        5,
      );
      expect(
        ChatServices.unreadCountForUser({'unreadCounts': {'29': -2}}, '29'),
        0,
      );
      expect(ChatServices.unreadCountForUser({}, '29'), 0);
    });

    test('resolves the other participant ID', () {
      expect(
        ChatServices.otherParticipantId({'participants': ['29', '30']}, '29'),
        '30',
      );
      expect(
        ChatServices.otherParticipantId({'participants': ['29', '30']}, '30'),
        '29',
      );
      expect(
        ChatServices.otherParticipantId({'participants': ['29']}, '29'),
        '',
      );
    });

    test('participantMetadata omits placeholder names and empty pictures', () {
      expect(
        ChatServices.participantMetadata(name: 'User', pic: 'null'),
        isEmpty,
      );
      expect(
        ChatServices.participantMetadata(
          name: 'Priya Sharma',
          pic: r'images/p1.jpg$;images/p2.jpg',
        ),
        {'name': 'Priya Sharma', 'pic': 'images/p1.jpg'},
      );
    });
  });

  group('Message Firestore compatibility', () {
    test('reads the existing message document fields', () {
      final timestamp = Timestamp.fromDate(DateTime(2026, 11, 30, 12));
      final message = Message.fromJson(
        {
          'senderid': '29',
          'senderName': 'User A',
          'reciverId': '30',
          'message': 'Hello',
          'timestamp': timestamp,
          'isDelivered': true,
          'isRead': true,
        },
        id: 'message-1',
      );

      expect(message.id, 'message-1');
      expect(message.senderId, '29');
      expect(message.reciverId, '30');
      expect(message.message, 'Hello');
      expect(message.timestamp, timestamp);
      expect(message.isDelivered, isTrue);
      expect(message.isRead, isTrue);
    });

    test('marks isDelivered true whenever isRead is true', () {
      final message = Message.fromJson({
        'senderid': '29',
        'senderName': 'User A',
        'reciverId': '30',
        'message': 'Read msg',
        'timestamp': Timestamp(0, 0),
        'isDelivered': false,
        'isRead': true,
      });
      expect(message.isRead, isTrue);
      expect(message.isDelivered, isTrue);
    });

    test('writes the established Firestore message format', () {
      final message = Message(
        id: 'message-1',
        senderId: '29',
        senderName: 'User A',
        reciverId: '30',
        message: 'Hello',
        timestamp: Timestamp(0, 0),
      );

      expect(
        message.toJson().keys.toSet(),
        {
          'senderid',
          'senderName',
          'reciverId',
          'message',
          'timestamp',
          'isDelivered',
          'isRead',
        },
      );
    });
  });

  group('MessageBubble read/delivery ticks', () {
    Widget wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

    testWidgets('shows single tick when sent, double grey when delivered, double blue when read',
        (tester) async {
      final baseTs = Timestamp.fromDate(DateTime(2026, 12, 2, 19, 30));

      await tester.pumpWidget(wrap(MessageBubble(
        isMe: true,
        message: Message(
          id: '1',
          senderId: '29',
          senderName: 'A',
          reciverId: '30',
          message: 'Sent only',
          timestamp: baseTs,
          isDelivered: false,
          isRead: false,
        ),
      )));
      expect(find.text('Sent only'), findsOneWidget);
      expect(find.byIcon(Icons.done_rounded), findsOneWidget);

      await tester.pumpWidget(wrap(MessageBubble(
        isMe: true,
        message: Message(
          id: '2',
          senderId: '29',
          senderName: 'A',
          reciverId: '30',
          message: 'Delivered msg',
          timestamp: baseTs,
          isDelivered: true,
          isRead: false,
        ),
      )));
      final deliveredIcon = tester.widget<Icon>(find.byIcon(Icons.done_all_rounded));
      expect(deliveredIcon.color, Colors.white70);

      await tester.pumpWidget(wrap(MessageBubble(
        isMe: true,
        message: Message(
          id: '3',
          senderId: '29',
          senderName: 'A',
          reciverId: '30',
          message: 'Read msg',
          timestamp: baseTs,
          isDelivered: true,
          isRead: true,
        ),
      )));
      final readIcon = tester.widget<Icon>(find.byIcon(Icons.done_all_rounded));
      expect(readIcon.color, const Color(0xFF29B6F6));
    });

    testWidgets('does not show ticks on incoming messages', (tester) async {
      await tester.pumpWidget(wrap(MessageBubble(
        isMe: false,
        message: Message(
          id: '4',
          senderId: '30',
          senderName: 'B',
          reciverId: '29',
          message: 'Hi from B',
          timestamp: Timestamp.fromDate(DateTime(2026, 12, 2, 19, 31)),
          isDelivered: true,
          isRead: true,
        ),
      )));
      expect(find.text('Hi from B'), findsOneWidget);
      expect(find.byIcon(Icons.done_rounded), findsNothing);
      expect(find.byIcon(Icons.done_all_rounded), findsNothing);
    });
  });
}
