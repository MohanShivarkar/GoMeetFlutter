// ignore_for_file: avoid_print

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/data/localdatabase.dart';
import 'package:dating/data/models/usermodel.dart';
import 'package:dating/presentation/firebase/chat_media_helper.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class ChatServices extends ChangeNotifier {
  final FirebaseFirestore? _firestore;

  ChatServices({FirebaseFirestore? firestore}) : _firestore = firestore {
    focusNode.addListener(_onFocusChange);
  }

  FirebaseFirestore? get _firebaseStorage {
    if (_firestore != null) {
      return _firestore;
    }
    if (Firebase.apps.isEmpty) {
      return null;
    }
    return FirebaseFirestore.instance;
  }

  static String conversationIdFor(String userId, String otherUserId) {
    final firstId = userId.trim();
    final secondId = otherUserId.trim();
    if (firstId.isEmpty || secondId.isEmpty || firstId == secondId) {
      throw ArgumentError('A conversation requires two different user IDs.');
    }
    final ids = [firstId, secondId]..sort();
    return ids.join('_');
  }

  /// Extracts the first usable image path from a raw `other_pic` / `profile_pic`
  /// field (which may be `$;`-delimited, `"null"`, or blank).
  static String firstProfileImage(String? raw) {
    if (raw == null) return '';
    for (final part in raw.split(r'$;')) {
      final cleaned = part.trim();
      if (cleaned.isNotEmpty && cleaned.toLowerCase() != 'null') {
        return cleaned;
      }
    }
    return '';
  }

  /// Resolves a stored relative or absolute profile image path to an HTTP(S) URL,
  /// returning `''` when no usable image is present.
  static String resolveAvatarUrl(String? raw, String baseUrl) {
    final first = firstProfileImage(raw);
    if (first.isEmpty) return '';
    if (first.startsWith('http://') || first.startsWith('https://')) {
      return first;
    }
    final normalizedBase = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final normalizedPath = first.startsWith('/') ? first.substring(1) : first;
    return '$normalizedBase$normalizedPath';
  }

  /// Reads the non-negative unread message count for [userId] from a room document.
  static int unreadCountForUser(Map<String, dynamic> roomData, String userId) {
    final unreadCounts = roomData['unreadCounts'];
    if (unreadCounts is! Map) return 0;
    final parsed = int.tryParse((unreadCounts[userId] ?? 0).toString()) ?? 0;
    return parsed < 0 ? 0 : parsed;
  }

  /// Returns the other participant's ID in a 1-on-1 room, or `''` if absent.
  static String otherParticipantId(Map<String, dynamic> roomData, String myUid) {
    final participants = roomData['participants'];
    if (participants is! List) return '';
    for (final id in participants) {
      final candidate = id.toString().trim();
      if (candidate.isNotEmpty && candidate != myUid) {
        return candidate;
      }
    }
    return '';
  }

  /// Builds a non-destructive user metadata map so placeholder/empty values
  /// never clobber existing display names or avatars in Firestore.
  static Map<String, dynamic> participantMetadata({
    required String name,
    required String pic,
  }) {
    final cleanedName = name.trim();
    final cleanedPic = firstProfileImage(pic);
    final entry = <String, dynamic>{};
    if (cleanedName.isNotEmpty && cleanedName != 'User') {
      entry['name'] = cleanedName;
    }
    if (cleanedPic.isNotEmpty) {
      entry['pic'] = cleanedPic;
    }
    return entry;
  }

  List<Message> messages = [];

  ScrollController scrollController = ScrollController();
  FocusNode focusNode = FocusNode();

  bool _loading = true;
  bool get loading => _loading;
  Object? _messageError;
  Object? get messageError => _messageError;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _messagesSubscription;
  Timer? _loadingTimeoutTimer;
  Timer? _reconnectTimer;
  String? _activeUserId;
  String? _activeRoomId;
  int _listenerGeneration = 0;
  int _reconnectAttempt = 0;
  bool _disposed = false;
  bool _isMarkingRead = false;
  bool _syncedUnreadForActiveRoom = false;
  QuerySnapshot<Map<String, dynamic>>? _pendingReadSnapshot;

  void _onFocusChange() {
    if (focusNode.hasFocus) {
      scrollDown();
    }
  }

  Future<String> createOrGetConversation({
    required String userId,
    required String otherUserId,
    required String userName,
    required String userPic,
    required String otherUserName,
    required String otherUserPic,
  }) async {
    final firestore = _firebaseStorage;
    if (firestore == null) {
      throw StateError('Firebase is not initialized.');
    }
    final roomId = conversationIdFor(userId, otherUserId);
    final ids = [userId.trim(), otherUserId.trim()]..sort();
    final usersUpdate = <String, dynamic>{};
    final selfMeta = participantMetadata(name: userName, pic: userPic);
    if (selfMeta.isNotEmpty) {
      usersUpdate[userId.trim()] = selfMeta;
    }
    final otherMeta = participantMetadata(name: otherUserName, pic: otherUserPic);
    if (otherMeta.isNotEmpty) {
      usersUpdate[otherUserId.trim()] = otherMeta;
    }
    final payload = <String, dynamic>{'participants': ids};
    if (usersUpdate.isNotEmpty) {
      payload['users'] = usersUpdate;
    }
    await firestore
        .collection('chat_rooms')
        .doc(roomId)
        .set(payload, SetOptions(merge: true));
    return roomId;
  }

  Future<void> sendMessage({
    required String receiverId,
    required String messeage,
    required BuildContext context,
    String? receiverName,
    String? receiverPic,
  }) async {
    final homeProvider = Provider.of<HomeProvider>(context, listen: false);
    final login = homeProvider.userlocalDataOrNull?.userLogin;
    var senderId = (homeProvider.uid ?? login?.id ?? '').toString();
    var senderName = login?.name ?? 'User';
    var senderPic = firstProfileImage(
      login?.otherPic ?? login?.profilePic?.toString(),
    );

    if (senderId.isEmpty) {
      final rawUser = await Preferences.fetchUserDetails();
      if (rawUser.isNotEmpty) {
        try {
          final userModel = userModelFromJson(rawUser);
          senderId = (userModel.userLogin?.id ?? '').toString();
          senderName = userModel.userLogin?.name ?? senderName;
          senderPic = firstProfileImage(
            userModel.userLogin?.otherPic ??
                userModel.userLogin?.profilePic?.toString(),
          );
        } catch (error) {
          debugPrint('Unable to read the current chat user: $error');
        }
      }
    }
    if (senderId.isEmpty) {
      throw StateError('Cannot send a message without a signed-in user.');
    }

    await sendMessageAs(
      senderId: senderId,
      senderName: senderName,
      senderPic: senderPic,
      receiverId: receiverId,
      receiverName: receiverName ?? 'User',
      receiverPic: firstProfileImage(receiverPic),
      message: messeage,
    );
  }

  Future<void> sendMediaMessage({
    required String receiverId,
    required BuildContext context,
    required String messageType,
    required String mediaUrl,
    String caption = '',
    String? fileName,
    String? mimeType,
    int? fileSize,
    int? durationMs,
    String? receiverName,
    String? receiverPic,
  }) async {
    final homeProvider = Provider.of<HomeProvider>(context, listen: false);
    final login = homeProvider.userlocalDataOrNull?.userLogin;
    var senderId = (homeProvider.uid ?? login?.id ?? '').toString();
    var senderName = login?.name ?? 'User';
    var senderPic = firstProfileImage(
      login?.otherPic ?? login?.profilePic?.toString(),
    );

    if (senderId.isEmpty) {
      final rawUser = await Preferences.fetchUserDetails();
      if (rawUser.isNotEmpty) {
        try {
          final userModel = userModelFromJson(rawUser);
          senderId = (userModel.userLogin?.id ?? '').toString();
          senderName = userModel.userLogin?.name ?? senderName;
          senderPic = firstProfileImage(
            userModel.userLogin?.otherPic ??
                userModel.userLogin?.profilePic?.toString(),
          );
        } catch (error) {
          debugPrint('Unable to read the current chat user: $error');
        }
      }
    }
    if (senderId.isEmpty) {
      throw StateError('Cannot send a media message without a signed-in user.');
    }

    await sendMediaMessageAs(
      senderId: senderId,
      senderName: senderName,
      senderPic: senderPic,
      receiverId: receiverId,
      receiverName: receiverName ?? 'User',
      receiverPic: firstProfileImage(receiverPic),
      messageType: messageType,
      mediaUrl: mediaUrl,
      caption: caption,
      fileName: fileName,
      mimeType: mimeType,
      fileSize: fileSize,
      durationMs: durationMs,
    );
  }

  Future<void> sendMediaMessageAs({
    required String senderId,
    required String senderName,
    required String senderPic,
    required String receiverId,
    required String receiverName,
    required String receiverPic,
    required String messageType,
    required String mediaUrl,
    String caption = '',
    String? fileName,
    String? mimeType,
    int? fileSize,
    int? durationMs,
  }) async {
    final firestore = _firebaseStorage;
    if (firestore == null) {
      throw StateError('Firebase is not initialized.');
    }
    final normalizedType = ChatMessageType.normalize(messageType);
    final normalizedUrl = mediaUrl.trim();
    if (normalizedType == ChatMessageType.text || normalizedUrl.isEmpty) {
      throw ArgumentError('A media message requires a mediaType and mediaUrl.');
    }
    final roomId = conversationIdFor(senderId, receiverId);
    final normalizedSenderId = senderId.trim();
    final normalizedReceiverId = receiverId.trim();
    final ids = [normalizedSenderId, normalizedReceiverId]..sort();
    final roomRef = firestore.collection('chat_rooms').doc(roomId);
    final messageRef = roomRef.collection('message').doc();
    final timestamp = Timestamp.now();
    final trimmedCaption = caption.trim();
    final preview = ChatMediaHelper.previewText(
      messageType: normalizedType,
      caption: trimmedCaption,
      fileName: fileName,
      durationMs: durationMs,
    );

    final newMessage = Message(
      id: messageRef.id,
      senderId: normalizedSenderId,
      senderName: senderName,
      reciverId: normalizedReceiverId,
      message: trimmedCaption,
      timestamp: timestamp,
      messageType: normalizedType,
      mediaUrl: normalizedUrl,
      fileName: fileName,
      mimeType: mimeType,
      fileSize: fileSize,
      durationMs: durationMs,
    );

    final usersUpdate = <String, dynamic>{};
    final senderMeta = participantMetadata(name: senderName, pic: senderPic);
    if (senderMeta.isNotEmpty) {
      usersUpdate[normalizedSenderId] = senderMeta;
    }
    final receiverMeta =
        participantMetadata(name: receiverName, pic: receiverPic);
    if (receiverMeta.isNotEmpty) {
      usersUpdate[normalizedReceiverId] = receiverMeta;
    }

    final batch = firestore.batch();
    batch.set(messageRef, newMessage.toJson());
    final roomPayload = <String, dynamic>{
      'participants': ids,
      'lastMessage': preview,
      'lastMessageType': normalizedType,
      'lastSender': normalizedSenderId,
      'lastSenderName': senderName,
      'lastMessageId': messageRef.id,
      'timestamp': timestamp,
      'isDelivered': false,
      'isRead': false,
      'unreadCounts': {
        normalizedSenderId: 0,
        normalizedReceiverId: FieldValue.increment(1),
      },
    };
    if (usersUpdate.isNotEmpty) {
      roomPayload['users'] = usersUpdate;
    }
    batch.set(roomRef, roomPayload, SetOptions(merge: true));
    await batch.commit();
  }

  Future<void> sendMessageAs({
    required String senderId,
    required String senderName,
    required String senderPic,
    required String receiverId,
    required String receiverName,
    required String receiverPic,
    required String message,
  }) async {
    final firestore = _firebaseStorage;
    if (firestore == null) {
      throw StateError('Firebase is not initialized.');
    }
    final normalizedMessage = message.trim();
    if (normalizedMessage.isEmpty) {
      throw ArgumentError('A message cannot be empty.');
    }
    final roomId = conversationIdFor(senderId, receiverId);
    final normalizedSenderId = senderId.trim();
    final normalizedReceiverId = receiverId.trim();
    final ids = [normalizedSenderId, normalizedReceiverId]..sort();
    final roomRef = firestore.collection('chat_rooms').doc(roomId);
    final messageRef = roomRef.collection('message').doc();
    final timestamp = Timestamp.now();
    final newMessage = Message(
      id: messageRef.id,
      senderId: normalizedSenderId,
      senderName: senderName,
      reciverId: normalizedReceiverId,
      message: normalizedMessage,
      timestamp: timestamp,
    );

    final usersUpdate = <String, dynamic>{};
    final senderMeta = participantMetadata(name: senderName, pic: senderPic);
    if (senderMeta.isNotEmpty) {
      usersUpdate[normalizedSenderId] = senderMeta;
    }
    final receiverMeta =
        participantMetadata(name: receiverName, pic: receiverPic);
    if (receiverMeta.isNotEmpty) {
      usersUpdate[normalizedReceiverId] = receiverMeta;
    }

    final batch = firestore.batch();
    batch.set(messageRef, newMessage.toJson());
    final roomPayload = <String, dynamic>{
      'participants': ids,
      'lastMessage': normalizedMessage,
      'lastSender': normalizedSenderId,
      'lastSenderName': senderName,
      'lastMessageId': messageRef.id,
      'timestamp': timestamp,
      'isDelivered': false,
      'isRead': false,
      'unreadCounts': {
        normalizedSenderId: 0,
        normalizedReceiverId: FieldValue.increment(1),
      },
    };
    if (usersUpdate.isNotEmpty) {
      roomPayload['users'] = usersUpdate;
    }
    batch.set(roomRef, roomPayload, SetOptions(merge: true));
    await batch.commit();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> getMessage({
    required String userId,
    required String otherUserId,
  }) {
    final firestore = _firebaseStorage;
    if (firestore == null) {
      return const Stream.empty();
    }
    final roomId = conversationIdFor(userId, otherUserId);

    return firestore
        .collection("chat_rooms")
        .doc(roomId)
        .collection("message")
        .orderBy("timestamp", descending: false)
        .snapshots();
  }

  Future<void> getMessageNew({
    required String userId,
    required String otherUserId,
  }) async {
    final roomId = conversationIdFor(userId, otherUserId);
    if (_activeRoomId == roomId &&
        _activeUserId == userId &&
        _messagesSubscription != null) {
      return;
    }

    final requestGeneration = ++_listenerGeneration;
    await _messagesSubscription?.cancel();
    if (requestGeneration != _listenerGeneration) return;
    _messagesSubscription = null;
    _reconnectTimer?.cancel();
    _loadingTimeoutTimer?.cancel();
    _activeRoomId = roomId;
    _activeUserId = userId;
    _syncedUnreadForActiveRoom = false;
    _pendingReadSnapshot = null;
    _loading = true;
    _messageError = null;
    messages.clear();
    notifyListeners();

    final firebaseStorage = _firebaseStorage;
    if (firebaseStorage == null) {
      _loading = false;
      _messageError = StateError('Firebase is not initialized.');
      notifyListeners();
      return;
    }

    await _listenForMessages(firebaseStorage, roomId, userId);
    _startLoadingTimeout();
  }

  void _startLoadingTimeout() {
    _loadingTimeoutTimer?.cancel();
    _loadingTimeoutTimer = Timer(const Duration(seconds: 10), () {
      if (_loading) {
        _loading = false;
        _messageError = TimeoutException('Timed out loading messages.');
        notifyListeners();
        _scheduleReconnect();
      }
    });
  }

  Future<void> _listenForMessages(
    FirebaseFirestore firestore,
    String roomId,
    String userId,
  ) async {
    final generation = ++_listenerGeneration;
    final previousSubscription = _messagesSubscription;
    _messagesSubscription = null;
    await previousSubscription?.cancel();
    if (generation != _listenerGeneration ||
        _activeRoomId != roomId ||
        _activeUserId != userId) {
      return;
    }

    try {
      _messagesSubscription = firestore
          .collection("chat_rooms")
          .doc(roomId)
          .collection("message")
          .orderBy("timestamp", descending: false)
          .snapshots(includeMetadataChanges: true)
          .listen((snapshot) async {
        if (generation != _listenerGeneration) return;
        _loadingTimeoutTimer?.cancel();
        _reconnectAttempt = 0;
        _messageError = null;
        messages = snapshot.docs
            .map((doc) => Message.fromJson(doc.data(), id: doc.id))
            .toList();
        _loading = false;
        notifyListeners();
        scrollDown();
        if (!snapshot.metadata.isFromCache) {
          unawaited(_enqueueMarkIncomingMessagesRead(
            firestore: firestore,
            roomId: roomId,
            userId: userId,
            snapshot: snapshot,
            generation: generation,
          ));
        }
      }, onError: (Object error, StackTrace stackTrace) {
        if (generation != _listenerGeneration) return;
        debugPrint('Firestore message stream error: $error');
        _loadingTimeoutTimer?.cancel();
        _loading = false;
        _messageError = error;
        notifyListeners();
        _scheduleReconnect();
      });
    } catch (e) {
      debugPrint("Error setting up message stream: $e");
      _loading = false;
      _messageError = e;
      notifyListeners();
      _scheduleReconnect();
    }
  }

  /// Serializes read-receipt transactions per active room so bursty metadata
  /// snapshots never run competing Firestore transactions on the same docs.
  Future<void> _enqueueMarkIncomingMessagesRead({
    required FirebaseFirestore firestore,
    required String roomId,
    required String userId,
    required QuerySnapshot<Map<String, dynamic>> snapshot,
    required int generation,
  }) async {
    if (_isMarkingRead) {
      _pendingReadSnapshot = snapshot;
      return;
    }
    _isMarkingRead = true;
    QuerySnapshot<Map<String, dynamic>>? current = snapshot;
    try {
      while (current != null &&
          !_disposed &&
          generation == _listenerGeneration &&
          _activeRoomId == roomId &&
          _activeUserId == userId) {
        final next = current;
        _pendingReadSnapshot = null;
        try {
          await _markIncomingMessagesRead(
            firestore: firestore,
            roomId: roomId,
            userId: userId,
            snapshot: next,
          );
        } catch (error) {
          debugPrint('Unable to update chat read receipts: $error');
        }
        current = _pendingReadSnapshot;
      }
    } finally {
      _isMarkingRead = false;
    }
  }

  Future<void> _markIncomingMessagesRead({
    required FirebaseFirestore firestore,
    required String roomId,
    required String userId,
    required QuerySnapshot<Map<String, dynamic>> snapshot,
  }) async {
    final unreadDocs = snapshot.docs.where((doc) {
      final data = doc.data();
      final receiverId =
          (data['reciverId'] ?? data['receiverId'] ?? '').toString();
      return receiverId == userId &&
          (data['isRead'] != true || data['isDelivered'] != true);
    }).toList();
    final roomRef = firestore.collection('chat_rooms').doc(roomId);
    if (unreadDocs.isEmpty) {
      // Ensure a stale room-level unread counter is reconciled to 0 when every
      // incoming message in the room is already read.
      if (!_syncedUnreadForActiveRoom) {
        _syncedUnreadForActiveRoom = true;
        final roomSnap = await roomRef.get();
        if (roomSnap.exists) {
          final roomData = roomSnap.data() ?? {};
          final currentUnread = unreadCountForUser(roomData, userId);
          final lastSender = (roomData['lastSender'] ?? '').toString();
          final needsRoomReceipt =
              lastSender.isNotEmpty && lastSender != userId && roomData['isRead'] != true;
          if (currentUnread > 0 || needsRoomReceipt) {
            final patch = <String, dynamic>{
              'unreadCounts': {userId: 0},
            };
            if (needsRoomReceipt) {
              patch['isRead'] = true;
              patch['isDelivered'] = true;
            }
            await roomRef.set(patch, SetOptions(merge: true));
          }
        }
      }
      return;
    }
    _syncedUnreadForActiveRoom = true;
    for (var start = 0; start < unreadDocs.length; start += 400) {
      final end =
          (start + 400 < unreadDocs.length) ? start + 400 : unreadDocs.length;
      final chunk = unreadDocs.sublist(start, end);
      await firestore.runTransaction((transaction) async {
        final roomSnapshot = await transaction.get(roomRef);
        final messageSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final doc in chunk) {
          messageSnapshots.add(await transaction.get(doc.reference));
        }

        final toMarkRead = <DocumentSnapshot<Map<String, dynamic>>>[];
        for (final messageSnapshot in messageSnapshots) {
          final data = messageSnapshot.data();
          if (messageSnapshot.exists &&
              (data?['isRead'] != true || data?['isDelivered'] != true)) {
            toMarkRead.add(messageSnapshot);
          }
        }
        if (toMarkRead.isEmpty) return;

        for (final messageSnapshot in toMarkRead) {
          transaction.update(messageSnapshot.reference, {
            'isRead': true,
            'isDelivered': true,
          });
        }

        if (roomSnapshot.exists) {
          final roomData = roomSnapshot.data() ?? {};
          final rawCounts = roomData['unreadCounts'];
          final counts = rawCounts is Map
              ? Map<String, dynamic>.from(rawCounts)
              : <String, dynamic>{};
          final unreadCount =
              int.tryParse((counts[userId] ?? 0).toString()) ?? 0;
          final readCount = toMarkRead.where((message) {
            return message.data()?['isRead'] != true;
          }).length;
          final update = <String, dynamic>{
            'unreadCounts': {
              userId: (unreadCount - readCount).clamp(0, unreadCount),
            },
          };
          final lastMessageId = roomData['lastMessageId']?.toString();
          if (lastMessageId != null &&
              toMarkRead.any((message) => message.id == lastMessageId)) {
            update['isRead'] = true;
            update['isDelivered'] = true;
          }
          transaction.set(roomRef, update, SetOptions(merge: true));
        }
      });
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    if (_disposed || _activeRoomId == null || _activeUserId == null) return;
    final delaySeconds = _reconnectAttempt < 1
        ? 1
        : _reconnectAttempt < 2
            ? 2
            : _reconnectAttempt < 3
                ? 4
                : _reconnectAttempt < 4
                    ? 8
                    : 30;
    if (_reconnectAttempt < 5) _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      final firestore = _firebaseStorage;
      final roomId = _activeRoomId;
      final userId = _activeUserId;
      if (firestore != null && roomId != null && userId != null) {
        unawaited(_listenForMessages(firestore, roomId, userId));
      }
    });
  }

  Future<void> retryMessages() async {
    final firestore = _firebaseStorage;
    final roomId = _activeRoomId;
    final userId = _activeUserId;
    if (firestore == null || roomId == null || userId == null) return;
    _reconnectTimer?.cancel();
    _loading = true;
    _messageError = null;
    notifyListeners();
    await _listenForMessages(firestore, roomId, userId);
    _startLoadingTimeout();
  }

  Future<void> stopListening({
    required String userId,
    required String otherUserId,
  }) async {
    final roomId = conversationIdFor(userId, otherUserId);
    if (_activeRoomId != roomId || _activeUserId != userId) return;
    final requestGeneration = ++_listenerGeneration;
    _reconnectTimer?.cancel();
    _loadingTimeoutTimer?.cancel();
    final subscription = _messagesSubscription;
    _messagesSubscription = null;
    _activeRoomId = null;
    _activeUserId = null;
    await subscription?.cancel();
    if (requestGeneration != _listenerGeneration) return;
    messages = [];
    _loading = true;
    _messageError = null;
    notifyListeners();
  }

  void reportInitializationError(Object error) {
    _loading = false;
    _messageError = error;
    notifyListeners();
  }

  void scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _loadingTimeoutTimer?.cancel();
    _messagesSubscription?.cancel();
    scrollController.dispose();
    focusNode.removeListener(_onFocusChange);
    focusNode.dispose();
    super.dispose();
  }
}

class Message {
  final String id;
  final String senderId;
  final String senderName;
  final String reciverId;
  final String message;
  final Timestamp timestamp;
  final bool isRead;
  final bool isDelivered;
  final String messageType;
  final String? mediaUrl;
  final String? fileName;
  final String? mimeType;
  final int? fileSize;
  final int? durationMs;

  const Message({
    this.id = '',
    required this.senderId,
    required this.senderName,
    required this.reciverId,
    required this.timestamp,
    required this.message,
    this.isRead = false,
    this.isDelivered = false,
    this.messageType = ChatMessageType.text,
    this.mediaUrl,
    this.fileName,
    this.mimeType,
    this.fileSize,
    this.durationMs,
  });

  bool get isMedia => messageType != ChatMessageType.text && (mediaUrl ?? '').isNotEmpty;

  factory Message.fromJson(Map<String, dynamic> json, {String id = ''}) {
    Timestamp ts;
    final rawTs = json['timestamp'];
    if (rawTs is Timestamp) {
      ts = rawTs;
    } else if (rawTs is int) {
      ts = Timestamp.fromMillisecondsSinceEpoch(rawTs);
    } else if (rawTs is DateTime) {
      ts = Timestamp.fromDate(rawTs);
    } else {
      ts = Timestamp(0, 0);
    }

    final read = json['isRead'] == true;
    final delivered = (json['isDelivered'] == true) || read;
    final rawMediaUrl = (json['mediaUrl'] ?? '').toString().trim();
    final type = ChatMessageType.normalize(json['messageType']?.toString());

    return Message(
      id: id,
      reciverId: (json['reciverId'] ?? json['receiverId'] ?? '').toString(),
      senderId: (json['senderid'] ?? json['senderId'] ?? '').toString(),
      timestamp: ts,
      message: (json['message'] ?? '').toString(),
      senderName: (json['senderName'] ?? '').toString(),
      isRead: read,
      isDelivered: delivered,
      messageType: rawMediaUrl.isEmpty ? ChatMessageType.text : type,
      mediaUrl: rawMediaUrl.isEmpty ? null : rawMediaUrl,
      fileName: json['fileName']?.toString(),
      mimeType: json['mimeType']?.toString(),
      fileSize: int.tryParse((json['fileSize'] ?? '').toString()),
      durationMs: int.tryParse((json['durationMs'] ?? '').toString()),
    );
  }

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'reciverId': reciverId,
      'senderid': senderId,
      'timestamp': timestamp,
      'message': message,
      'senderName': senderName,
      'isRead': isRead,
      'isDelivered': isDelivered,
    };
    if (messageType != ChatMessageType.text) {
      map['messageType'] = messageType;
    }
    if (mediaUrl != null && mediaUrl!.isNotEmpty) {
      map['mediaUrl'] = mediaUrl;
    }
    if (fileName != null && fileName!.isNotEmpty) {
      map['fileName'] = fileName;
    }
    if (mimeType != null && mimeType!.isNotEmpty) {
      map['mimeType'] = mimeType;
    }
    if (fileSize != null) {
      map['fileSize'] = fileSize;
    }
    if (durationMs != null) {
      map['durationMs'] = durationMs;
    }
    return map;
  }
}

class UserModel {
  final String uid;
  final String name;
  final String email;
  final String image;
  final DateTime lastActive;
  final bool isOnline;

  const UserModel({
    required this.name,
    required this.image,
    required this.lastActive,
    required this.uid,
    required this.email,
    this.isOnline = false,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) =>
      UserModel(
        uid: (json['uid'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        image: (json['image'] ?? '').toString(),
        email: (json['email'] ?? '').toString(),
        isOnline: json['isOnline'] ?? false,
        lastActive: json['lastActive'] is Timestamp
            ? (json['lastActive'] as Timestamp).toDate()
            : DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'name': name,
    'image': image,
    'email': email,
    'isOnline': isOnline,
    'lastActive': lastActive,
  };
}
