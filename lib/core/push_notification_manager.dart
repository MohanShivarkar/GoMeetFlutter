import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/web_call_helper.dart';
import 'package:dating/main.dart';
import 'package:dating/platform/notifications/web_push_bridge.dart';
import 'package:dating/presentation/firebase/chat_page.dart';
import 'package:dating/presentation/firebase/chat_service.dart';
import 'package:dating/presentation/firebase/pickup_callpage.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    if (dart.library.html) 'package:dating/stubs/local_notifications_stub.dart';
import 'package:provider/provider.dart';

/// Top-level background FCM handler required by `firebase_messaging` on Android/iOS.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
}

enum PushNotificationType {
  message,
  match,
  like,
  audioCall,
  videoCall,
  unknown,
}

/// Normalized push payload parsed from either an FCM `data` map or web service
/// worker query parameters.
class PushNotificationPayload {
  final PushNotificationType type;
  final String senderId;
  final String senderName;
  final String senderPic;
  final String channelId;
  final String title;
  final String body;

  const PushNotificationPayload({
    required this.type,
    required this.senderId,
    required this.senderName,
    required this.senderPic,
    required this.channelId,
    this.title = '',
    this.body = '',
  });

  static PushNotificationType _parseType(
    String? rawType, {
    String vcId = '',
    String audioId = '',
  }) {
    final cleaned = (rawType ?? '').trim().toLowerCase();
    switch (cleaned) {
      case 'message':
      case 'chat':
        return PushNotificationType.message;
      case 'match':
        return PushNotificationType.match;
      case 'like':
        return PushNotificationType.like;
      case 'audio_call':
      case 'audio':
        return PushNotificationType.audioCall;
      case 'video_call':
      case 'video':
        return PushNotificationType.videoCall;
    }
    if (vcId.isNotEmpty && vcId != 'null') return PushNotificationType.videoCall;
    if (audioId.isNotEmpty && audioId != 'null') return PushNotificationType.audioCall;
    return PushNotificationType.unknown;
  }

  factory PushNotificationPayload.fromMap(
    Map<String, dynamic> map, {
    String title = '',
    String body = '',
  }) {
    final vcId = (map['vcId'] ?? '').toString().trim();
    final audioId = (map['Audio'] ?? '').toString().trim();
    final channelId = (map['channel_id'] ??
            (vcId.isNotEmpty && vcId != 'null' ? vcId : audioId))
        .toString()
        .trim();
    return PushNotificationPayload(
      type: _parseType(map['type']?.toString(), vcId: vcId, audioId: audioId),
      senderId: (map['id'] ?? map['sender_id'] ?? '').toString().trim(),
      senderName: (map['name'] ?? map['sender_name'] ?? 'User').toString().trim(),
      senderPic: ChatServices.firstProfileImage(
        (map['propic'] ?? map['sender_pic'] ?? '').toString(),
      ),
      channelId: channelId == 'null' ? '' : channelId,
      title: title,
      body: body,
    );
  }

  static PushNotificationPayload? fromUri(Uri? uri) {
    if (uri == null) return null;
    final params = uri.queryParameters;
    final pushType = params['push_type'];
    if (pushType == null || pushType.trim().isEmpty) return null;
    return PushNotificationPayload.fromMap({
      'type': pushType,
      'id': params['push_uid'] ?? '',
      'name': params['push_name'] ?? 'User',
      'propic': params['push_pic'] ?? '',
      'channel_id': params['push_channel'] ?? '',
    });
  }

  Map<String, dynamic> toDataMap() => {
        'type': switch (type) {
          PushNotificationType.message => 'message',
          PushNotificationType.match => 'match',
          PushNotificationType.like => 'like',
          PushNotificationType.audioCall => 'audio_call',
          PushNotificationType.videoCall => 'video_call',
          PushNotificationType.unknown => 'unknown',
        },
        'id': senderId,
        'name': senderName,
        'propic': senderPic,
        'channel_id': channelId,
        'vcId': type == PushNotificationType.videoCall ? channelId : '',
        'Audio': type == PushNotificationType.audioCall ? channelId : '',
      };
}

/// Centralized Web + Android + iOS Push Notification Manager.
class PushNotificationManager {
  PushNotificationManager._();
  static final PushNotificationManager instance = PushNotificationManager._();

  final Api _api = Api();
  bool _initialized = false;
  String? _activeUid;
  String? _currentToken;
  AuthorizationStatus _permissionStatus = AuthorizationStatus.notDetermined;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedSub;
  PushNotificationPayload? _pendingPayload;

  FlutterLocalNotificationsPlugin? _localNotifications;

  String? get currentToken => _currentToken;
  AuthorizationStatus get permissionStatus => _permissionStatus;

  String get _platformName {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      default:
        return 'web';
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    if (kIsWeb) {
      await WebPushBridge.initialize(
        onNotificationClick: (data) {
          handleNotificationData(data);
        },
      );
      final initialFromUri = PushNotificationPayload.fromUri(
        WebPushBridge.currentUri(),
      );
      if (initialFromUri != null) {
        _pendingPayload = initialFromUri;
      }
    } else {
      await _initMobileLocalNotifications();
    }

    if (Firebase.apps.isEmpty) return;

    try {
      final messaging = FirebaseMessaging.instance;

      _onMessageSub?.cancel();
      _onMessageSub = FirebaseMessaging.onMessage.listen(_onForegroundMessage);

      _onMessageOpenedSub?.cancel();
      _onMessageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((msg) {
        handleNotificationData(
          msg.data,
          title: msg.notification?.title ?? '',
          body: msg.notification?.body ?? '',
        );
      });

      final initialMsg = await messaging.getInitialMessage();
      if (initialMsg != null && initialMsg.data.isNotEmpty) {
        _pendingPayload = PushNotificationPayload.fromMap(
          initialMsg.data,
          title: initialMsg.notification?.title ?? '',
          body: initialMsg.notification?.body ?? '',
        );
      }

      _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        _currentToken = newToken;
        final uid = _activeUid;
        if (uid != null && uid.isNotEmpty && newToken.isNotEmpty) {
          unawaited(_persistToken(uid: uid, token: newToken));
        }
      });
    } catch (e) {
      debugPrint('PushNotificationManager init error: $e');
    }
  }

  Future<void> _initMobileLocalNotifications() async {
    try {
      const channel = AndroidNotificationChannel(
        'high_importance_channel',
        'LoveCloud Notifications',
        description: 'Matches, messages, and incoming calls',
        importance: Importance.high,
        enableVibration: true,
      );
      final plugin = FlutterLocalNotificationsPlugin();
      _localNotifications = plugin;

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await plugin.initialize(
        const InitializationSettings(android: androidInit, iOS: iosInit),
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final raw = response.payload;
          if (raw != null && raw.isNotEmpty) {
            try {
              final decoded = jsonDecode(raw);
              if (decoded is Map) {
                handleNotificationData(Map<String, dynamic>.from(decoded));
              }
            } catch (_) {}
          }
        },
      );

      await plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);

      if (Firebase.apps.isNotEmpty) {
        await FirebaseMessaging.instance
            .setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      }
    } catch (e) {
      debugPrint('Mobile local notifications init error: $e');
    }
  }

  Future<AuthorizationStatus> requestPermission() async {
    if (kIsWeb) {
      WebCallHelper.requestNotificationPermission();
    }
    if (Firebase.apps.isEmpty) {
      return AuthorizationStatus.notDetermined;
    }
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      _permissionStatus = settings.authorizationStatus;
      return _permissionStatus;
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
      return AuthorizationStatus.denied;
    }
  }

  /// Requests permission (when appropriate), fetches the current FCM token,
  /// and registers it with both `/api/fcm_token.php` and Firestore `datingUser/{uid}`.
  Future<void> syncTokenForUser(String uid) async {
    final cleanedUid = uid.trim();
    if (cleanedUid.isEmpty) return;
    _activeUid = cleanedUid;

    if (!_initialized) {
      await initialize();
    }

    final status = await requestPermission();
    if (status == AuthorizationStatus.denied) {
      return;
    }
    if (Firebase.apps.isEmpty) return;

    try {
      final token = await FirebaseMessaging.instance
          .getToken(
            vapidKey: kIsWeb && Config.webVapidKey.isNotEmpty
                ? Config.webVapidKey
                : null,
          )
          .timeout(const Duration(seconds: 6));
      if (token != null && token.trim().isNotEmpty) {
        _currentToken = token.trim();
        await _persistToken(uid: cleanedUid, token: _currentToken!);
      }
    } catch (e) {
      debugPrint('FCM getToken skipped/failed: $e');
    }
  }

  Future<void> _persistToken({
    required String uid,
    required String token,
  }) async {
    try {
      await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.fcmTokenApi}',
        data: {
          'uid': uid,
          'action': 'register',
          'token': token,
          'platform': _platformName,
        },
      );
    } catch (e) {
      debugPrint('Backend FCM token sync failed: $e');
    }

    try {
      if (Firebase.apps.isNotEmpty) {
        await FirebaseFirestore.instance.collection('datingUser').doc(uid).set(
          {'token': token, 'pushPlatform': _platformName},
          SetOptions(merge: true),
        );
      }
    } catch (e) {
      debugPrint('Firestore FCM token sync failed: $e');
    }
  }

  /// Cleans up the current device's FCM token from backend, Firestore, and
  /// Firebase Messaging on logout.
  Future<void> clearTokenOnLogout(String uid) async {
    final cleanedUid = uid.trim();
    final tokenToRemove = _currentToken;
    _activeUid = null;
    _currentToken = null;
    _pendingPayload = null;

    if (cleanedUid.isNotEmpty) {
      try {
        await _api.sendRequest
            .post(
              '${Config.baseUrlApi}${Config.fcmTokenApi}',
              data: {
                'uid': cleanedUid,
                'action': 'remove',
                if (tokenToRemove != null && tokenToRemove.isNotEmpty)
                  'token': tokenToRemove,
              },
            )
            .timeout(const Duration(seconds: 3));
      } catch (_) {}

      try {
        if (Firebase.apps.isNotEmpty) {
          await FirebaseFirestore.instance
              .collection('datingUser')
              .doc(cleanedUid)
              .set({'token': ''}, SetOptions(merge: true))
              .timeout(const Duration(seconds: 3));
        }
      } catch (_) {}
    }

    try {
      if (Firebase.apps.isNotEmpty) {
        await FirebaseMessaging.instance
            .deleteToken()
            .timeout(const Duration(seconds: 3));
      }
    } catch (_) {}
  }

  void _onForegroundMessage(RemoteMessage message) {
    final payload = PushNotificationPayload.fromMap(
      message.data,
      title: message.notification?.title ?? '',
      body: message.notification?.body ?? '',
    );

    // Suppress duplicate notification if user is already viewing this chat.
    if (payload.type == PushNotificationType.message &&
        payload.senderId.isNotEmpty &&
        ChattingPage.activeChatUserId == payload.senderId) {
      return;
    }

    final title = payload.title.isNotEmpty
        ? payload.title
        : (payload.senderName.isNotEmpty ? payload.senderName : 'LoveCloud');
    final body = payload.body.isNotEmpty ? payload.body : 'New notification';

    if (kIsWeb) {
      final avatar = ChatServices.resolveAvatarUrl(payload.senderPic, Config.baseUrl);
      WebCallHelper.showWebNotification(title, body, avatar);
      return;
    }

    final plugin = _localNotifications;
    if (plugin != null) {
      plugin.show(
        message.hashCode,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'high_importance_channel',
            'LoveCloud Notifications',
            icon: '@mipmap/ic_launcher',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
            presentBadge: true,
          ),
        ),
        payload: jsonEncode(payload.toDataMap()),
      );
    }
  }

  void handleNotificationData(
    Map<String, dynamic> data, {
    String title = '',
    String body = '',
  }) {
    final payload = PushNotificationPayload.fromMap(
      data,
      title: title,
      body: body,
    );
    if (navigatorKey.currentState == null) {
      _pendingPayload = payload;
      return;
    }
    _navigateForPayload(payload);
  }

  void consumePendingNavigation() {
    final pending = _pendingPayload;
    if (pending == null) return;
    _pendingPayload = null;
    _navigateForPayload(pending);
  }

  void _navigateForPayload(PushNotificationPayload payload) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;

    switch (payload.type) {
      case PushNotificationType.message:
        if (payload.senderId.isEmpty) return;
        if (ChattingPage.activeChatUserId == payload.senderId) return;
        nav.push(
          MaterialPageRoute(
            builder: (_) => ChattingPage(
              resiverUserId: payload.senderId,
              resiverUseremail: payload.senderName,
              proPic: payload.senderPic,
              userData: payload.toDataMap(),
            ),
          ),
        );
        break;
      case PushNotificationType.audioCall:
      case PushNotificationType.videoCall:
        if (payload.channelId.isEmpty) return;
        nav.push(
          MaterialPageRoute(
            builder: (_) => PickUpCall(
              userData: payload.toDataMap(),
              isAudio: payload.type == PushNotificationType.audioCall,
            ),
          ),
        );
        break;
      case PushNotificationType.match:
      case PushNotificationType.like:
        final ctx = navigatorKey.currentContext;
        if (ctx != null) {
          try {
            Provider.of<HomeProvider>(ctx, listen: false).setSelectPage(2);
          } catch (_) {}
        }
        break;
      case PushNotificationType.unknown:
        break;
    }
  }
}
