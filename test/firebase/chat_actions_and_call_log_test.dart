import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/presentation/firebase/chat_bubble.dart';
import 'package:dating/presentation/firebase/chat_media_helper.dart';
import 'package:dating/presentation/firebase/chat_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChatMediaHelper call formatting', () {
    test('normalizes call message type', () {
      expect(ChatMessageType.normalize('call'), ChatMessageType.call);
      expect(ChatMessageType.normalize('CALL'), ChatMessageType.call);
    });

    test('formats call duration accurately', () {
      expect(ChatMediaHelper.formatCallDuration(0), '');
      expect(ChatMediaHelper.formatCallDuration(15), '00:15');
      expect(ChatMediaHelper.formatCallDuration(135), '02:15');
      expect(ChatMediaHelper.formatCallDuration(3665), '01:01:05');
    });

    test('builds human-readable call previews', () {
      expect(
        ChatMediaHelper.callPreviewText(
          callType: 'audio',
          callStatus: 'completed',
          durationSec: 135,
        ),
        '📞 Voice call · 02:15',
      );
      expect(
        ChatMediaHelper.callPreviewText(
          callType: 'video',
          callStatus: 'completed',
          durationSec: 270,
        ),
        '📹 Video call · 04:30',
      );
      expect(
        ChatMediaHelper.callPreviewText(
          callType: 'audio',
          callStatus: 'missed',
        ),
        '📞 Missed voice call',
      );
      expect(
        ChatMediaHelper.callPreviewText(
          callType: 'video',
          callStatus: 'missed',
        ),
        '📹 Missed video call',
      );
    });
  });

  group('Message serialization for call logs and chat actions', () {
    test('round-trips call log message with <= 25 keys', () {
      final ts = Timestamp.fromDate(DateTime(2026, 12, 28, 14, 30));
      final msg = Message(
        id: 'call_1',
        senderId: '10',
        senderName: 'Alice',
        reciverId: '20',
        timestamp: ts,
        message: '📹 Video call · 03:20',
        messageType: ChatMessageType.call,
        callType: 'video',
        callStatus: 'completed',
        callDurationSec: 200,
        isDelivered: true,
        isRead: true,
      );

      final json = msg.toJson();
      expect(json.keys.length, lessThanOrEqualTo(25));
      expect(json['messageType'], ChatMessageType.call);
      expect(json['callType'], 'video');
      expect(json['callStatus'], 'completed');
      expect(json['callDurationSec'], 200);

      final parsed = Message.fromJson(json, id: 'call_1');
      expect(parsed.isCallLog, isTrue);
      expect(parsed.isMedia, isFalse);
      expect(parsed.callType, 'video');
      expect(parsed.callStatus, 'completed');
      expect(parsed.callDurationSec, 200);
    });

    test('round-trips edited, forwarded, deleted, and deletedFor fields', () {
      final ts = Timestamp.fromDate(DateTime(2026, 12, 28, 15, 0));
      final msg = Message(
        id: 'm_2',
        senderId: '10',
        senderName: 'Alice',
        reciverId: '20',
        timestamp: ts,
        message: 'Updated text',
        isEdited: true,
        isForwarded: true,
        deletedFor: const ['20'],
      );

      final json = msg.toJson();
      expect(json.keys.length, lessThanOrEqualTo(25));
      final parsed = Message.fromJson(json, id: 'm_2');
      expect(parsed.isEdited, isTrue);
      expect(parsed.isForwarded, isTrue);
      expect(parsed.isDeleted, isFalse);
      expect(parsed.isHiddenFor('20'), isTrue);
      expect(parsed.isHiddenFor('10'), isFalse);
    });
  });

  group('MessageBubble UI rendering', () {
    Widget wrap(Widget child) => MaterialApp(
          home: Scaffold(body: Center(child: child)),
        );

    testWidgets('renders completed voice call card with duration', (tester) async {
      final msg = Message(
        id: 'c1',
        senderId: '10',
        senderName: 'Alice',
        reciverId: '20',
        timestamp: Timestamp.fromDate(DateTime(2026, 12, 28, 14, 0)),
        message: '📞 Voice call · 02:15',
        messageType: ChatMessageType.call,
        callType: 'audio',
        callStatus: 'completed',
        callDurationSec: 135,
      );

      await tester.pumpWidget(wrap(MessageBubble(isMe: true, message: msg)));
      expect(find.text('Voice call'), findsOneWidget);
      expect(find.text('Outgoing · 02:15'), findsOneWidget);
      expect(find.byIcon(Icons.call_rounded), findsOneWidget);
    });

    testWidgets('renders missed video call card clearly', (tester) async {
      final msg = Message(
        id: 'c2',
        senderId: '20',
        senderName: 'Bob',
        reciverId: '10',
        timestamp: Timestamp.fromDate(DateTime(2026, 12, 28, 14, 5)),
        message: '📹 Missed video call',
        messageType: ChatMessageType.call,
        callType: 'video',
        callStatus: 'missed',
      );

      await tester.pumpWidget(wrap(MessageBubble(isMe: false, message: msg)));
      expect(find.text('Missed video call'), findsOneWidget);
      expect(find.text('Missed · Incoming'), findsOneWidget);
      expect(find.byIcon(Icons.missed_video_call_rounded), findsOneWidget);
    });

    testWidgets('renders edited and forwarded tags and deleted placeholder', (tester) async {
      final editedForwarded = Message(
        id: 't1',
        senderId: '10',
        senderName: 'Alice',
        reciverId: '20',
        timestamp: Timestamp.fromDate(DateTime(2026, 12, 28, 14, 10)),
        message: 'Hello again!',
        isEdited: true,
        isForwarded: true,
      );

      await tester.pumpWidget(
        wrap(MessageBubble(isMe: true, message: editedForwarded)),
      );
      expect(find.text('Forwarded'), findsOneWidget);
      expect(find.text('Edited · '), findsOneWidget);
      expect(find.text('Hello again!'), findsOneWidget);

      final deleted = Message(
        id: 't2',
        senderId: '10',
        senderName: 'Alice',
        reciverId: '20',
        timestamp: Timestamp.fromDate(DateTime(2026, 12, 28, 14, 11)),
        message: 'This message was deleted',
        isDeleted: true,
      );

      await tester.pumpWidget(wrap(MessageBubble(isMe: true, message: deleted)));
      expect(find.text('This message was deleted'), findsOneWidget);
      expect(find.byIcon(Icons.block_rounded), findsOneWidget);
    });

    test('round-trips reply metadata and builds reply snippets cleanly', () {
      final original = Message(
        id: 'orig_1',
        senderId: '20',
        senderName: 'Priya',
        reciverId: '10',
        timestamp: Timestamp.fromDate(DateTime(2026, 12, 30, 10, 0)),
        message: 'Are we still meeting at 7?',
      );
      expect(Message.replySnippetFor(original), 'Are we still meeting at 7?');

      final reply = Message(
        id: 'rep_1',
        senderId: '10',
        senderName: 'Aarav',
        reciverId: '20',
        timestamp: Timestamp.fromDate(DateTime(2026, 12, 30, 10, 1)),
        message: 'Yes, see you there!',
        replyToMessageId: original.id,
        replyToSenderId: original.senderId,
        replyToSenderName: original.senderName,
        replyToMessage: Message.replySnippetFor(original),
        replyToMessageType: original.messageType,
      );

      final json = reply.toJson();
      final parsed = Message.fromJson(json, id: 'rep_1');
      expect(parsed.hasReply, isTrue);
      expect(parsed.replyToMessageId, 'orig_1');
      expect(parsed.replyToSenderName, 'Priya');
      expect(parsed.replyToMessage, 'Are we still meeting at 7?');
    });

    testWidgets('renders quoted reply preview inside MessageBubble', (tester) async {
      final replyMsg = Message(
        id: 'rep_ui_1',
        senderId: '10',
        senderName: 'Aarav',
        reciverId: '20',
        timestamp: Timestamp.fromDate(DateTime(2026, 12, 30, 10, 2)),
        message: 'Count me in!',
        replyToMessageId: 'orig_1',
        replyToSenderId: '20',
        replyToSenderName: 'Priya',
        replyToMessage: 'Coffee at 6pm?',
        replyToMessageType: ChatMessageType.text,
      );

      await tester.pumpWidget(
        wrap(MessageBubble(isMe: true, message: replyMsg)),
      );
      expect(find.text('Priya'), findsOneWidget);
      expect(find.text('Coffee at 6pm?'), findsOneWidget);
      expect(find.text('Count me in!'), findsOneWidget);
    });
  });
}
