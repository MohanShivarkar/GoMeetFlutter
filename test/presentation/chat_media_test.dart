import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/presentation/firebase/chat_bubble.dart';
import 'package:dating/presentation/firebase/chat_media_helper.dart';
import 'package:dating/presentation/firebase/chat_service.dart';
import 'package:dating/presentation/firebase/chatting_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  group('ChatMediaHelper validation & formatting', () {
    test('accepts valid PNG image and rejects fake/oversized images', () {
      final validPng = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00,
      ]);
      expect(
        ChatMediaHelper.validate(
          bytes: validPng,
          mediaType: ChatMessageType.image,
          fileName: 'photo.png',
        ),
        isNull,
      );

      final fakePng = Uint8List.fromList('<?php echo 1; ?>'.codeUnits);
      expect(
        ChatMediaHelper.validate(
          bytes: fakePng,
          mediaType: ChatMessageType.image,
          fileName: 'evil.png',
        ),
        isNotNull,
      );

      expect(
        ChatMediaHelper.validate(
          bytes: validPng,
          mediaType: ChatMessageType.file,
          fileName: 'shell.php',
        ),
        contains('not allowed'),
      );
    });

    test('validates PDF magic bytes and rejects invalid PDFs', () {
      final validPdf = Uint8List.fromList('%PDF-1.7\nhello'.codeUnits);
      expect(
        ChatMediaHelper.validate(
          bytes: validPdf,
          mediaType: ChatMessageType.file,
          fileName: 'contract.pdf',
        ),
        isNull,
      );

      final invalidPdf = Uint8List.fromList('NOT_A_PDF'.codeUnits);
      expect(
        ChatMediaHelper.validate(
          bytes: invalidPdf,
          mediaType: ChatMessageType.file,
          fileName: 'broken.pdf',
        ),
        contains('Invalid PDF'),
      );
    });

    test('formats sizes, durations, previews, and media URLs cleanly', () {
      expect(ChatMediaHelper.formatFileSize(512), '512 B');
      expect(ChatMediaHelper.formatFileSize(2048), '2.0 KB');
      expect(ChatMediaHelper.formatFileSize(3 * 1024 * 1024), '3.0 MB');
      expect(ChatMediaHelper.formatDuration(65000), '1:05');
      expect(
        ChatMediaHelper.previewText(messageType: ChatMessageType.image),
        '📷 Photo',
      );
      expect(
        ChatMediaHelper.previewText(
          messageType: ChatMessageType.audio,
          durationMs: 12000,
        ),
        '🎤 Voice message (0:12)',
      );
      expect(
        ChatMediaHelper.previewText(
          messageType: ChatMessageType.file,
          fileName: 'guide.pdf',
        ),
        '📎 guide.pdf',
      );

      final url = ChatMediaHelper.resolveMediaUrl(
        'images/chat_media/29_30/sample.png',
        'http://127.0.0.1:8099/api',
        download: true,
        fileName: 'sample.png',
      );
      expect(url, contains('/api/chat_media_file.php'));
      expect(url, contains('download=1'));
      expect(url, contains('path=images%2Fchat_media%2F29_30%2Fsample.png'));
    });

    test('resolveSignedMediaUrl caches signed URLs and deduplicates concurrent fetches', () async {
      ChatMediaHelper.clearSignedUrlCache();
      int fetchCount = 0;
      Future<Map<String, dynamic>?> fakeFetcher(String uri) async {
        fetchCount++;
        expect(uri, contains('sign=1'));
        expect(uri, contains('path=images%2Fchat_media%2F29_30%2Fpic.png'));
        return {
          'Result': 'true',
          'signed_url': 'chat_media_file.php?path=images%2Fchat_media%2F29_30%2Fpic.png&u=29&exp=2099999999&sig=abc123',
          'expires_at': 2099999999,
        };
      }

      final results = await Future.wait([
        ChatMediaHelper.resolveSignedMediaUrl(
          'images/chat_media/29_30/pic.png',
          'https://lovecloud24.com/api',
          fetcher: fakeFetcher,
        ),
        ChatMediaHelper.resolveSignedMediaUrl(
          'images/chat_media/29_30/pic.png',
          'https://lovecloud24.com/api',
          fetcher: fakeFetcher,
        ),
      ]);
      expect(fetchCount, 1);
      expect(results[0], contains('sig=abc123'));
      expect(results[1], results[0]);

      // Subsequent call hits cache without another fetch
      final cached = await ChatMediaHelper.resolveSignedMediaUrl(
        'images/chat_media/29_30/pic.png',
        'https://lovecloud24.com/api',
        fetcher: fakeFetcher,
      );
      expect(fetchCount, 1);
      expect(cached, results[0]);

      ChatMediaHelper.clearSignedUrlCache();
      expect(ChatMediaHelper.getCachedSignedUrl('images/chat_media/29_30/pic.png'), isNull);
    });
  });

  group('Message model media serialization', () {
    test('round-trips media message and remains backward compatible with text', () {
      final ts = Timestamp.fromMillisecondsSinceEpoch(1700000000000);
      final textMsg = Message.fromJson({
        'senderid': '29',
        'reciverId': '30',
        'senderName': 'Alice',
        'message': 'Hello!',
        'timestamp': ts,
        'isDelivered': true,
      }, id: 'm1');
      expect(textMsg.messageType, ChatMessageType.text);
      expect(textMsg.isMedia, isFalse);

      final fileMsg = Message(
        id: 'm2',
        senderId: '29',
        senderName: 'Alice',
        reciverId: '30',
        timestamp: ts,
        message: '',
        messageType: ChatMessageType.file,
        mediaUrl: 'images/chat_media/29_30/doc.pdf',
        fileName: 'doc.pdf',
        mimeType: 'application/pdf',
        fileSize: 4096,
      );
      final roundTrip = Message.fromJson(fileMsg.toJson(), id: 'm2');
      expect(roundTrip.isMedia, isTrue);
      expect(roundTrip.messageType, ChatMessageType.file);
      expect(roundTrip.fileName, 'doc.pdf');
      expect(roundTrip.fileSize, 4096);
    });
  });

  group('Chat media bubbles widget tests', () {
    testWidgets('renders file bubble and voice bubble cleanly', (tester) async {
      final ts = Timestamp.fromMillisecondsSinceEpoch(1700000000000);
      final fileMsg = Message(
        id: 'f1',
        senderId: '29',
        senderName: 'Alice',
        reciverId: '30',
        timestamp: ts,
        message: '',
        messageType: ChatMessageType.file,
        mediaUrl: 'images/chat_media/29_30/report.pdf',
        fileName: 'report.pdf',
        fileSize: 2048,
      );
      final audioMsg = Message(
        id: 'a1',
        senderId: '30',
        senderName: 'Bob',
        reciverId: '29',
        timestamp: ts,
        message: '',
        messageType: ChatMessageType.audio,
        mediaUrl: 'images/chat_media/29_30/voice.webm',
        fileName: 'voice.webm',
        durationMs: 14000,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider(
          create: (_) => ChattingProvider(),
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  MessageBubble(isMe: true, message: fileMsg),
                  MessageBubble(isMe: false, message: audioMsg),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('report.pdf'), findsOneWidget);
      expect(find.text('2.0 KB'), findsOneWidget);
      expect(find.text('PDF'), findsOneWidget);
      expect(find.text('Voice note'), findsOneWidget);
      expect(find.text('0:14'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
    });

    testWidgets('PendingMediaBubble renders upload progress and retry/dismiss on failure', (tester) async {
      bool retried = false;
      bool cancelled = false;
      final pending = PendingChatMedia(
        localId: 'p1',
        receiverId: '30',
        mediaType: ChatMessageType.file,
        bytes: Uint8List.fromList([1, 2, 3, 4]),
        fileName: 'notes.txt',
        mimeType: 'text/plain',
        progress: 0.45,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingMediaBubble(
              item: pending,
              onRetry: () => retried = true,
              onCancel: () => cancelled = true,
            ),
          ),
        ),
      );
      expect(find.text('Uploading... 45%'), findsOneWidget);

      pending.isFailed = true;
      pending.errorMessage = 'Network error';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PendingMediaBubble(
              item: pending,
              onRetry: () => retried = true,
              onCancel: () => cancelled = true,
            ),
          ),
        ),
      );
      expect(find.text('Network error'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);
      await tester.tap(find.text('Dismiss'));
      expect(cancelled, isTrue);
    });
  });
}
