// ignore_for_file: avoid_print, unused_local_variable

import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/data/localdatabase.dart';
import 'package:dating/data/models/usermodel.dart';
import 'package:dating/presentation/firebase/auth_firebase.dart';
import 'package:dating/presentation/firebase/chatting_provider.dart';
import 'package:dating/presentation/firebase/pickup_callpage.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/widgets/appbarr.dart';
import 'package:dating/presentation/widgets/other_widget.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    if (dart.library.html) 'package:dating/stubs/local_notifications_stub.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/config.dart';
import '../../../core/ui.dart';
import '../../../language/localization/app_localization.dart';
import '../../../main.dart';
import '../../firebase/chat_page.dart';
import '../../firebase/chat_service.dart';

class ChatScreen extends StatefulWidget {
  static const chatScreenRoute = "/chatScreen";

  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with AutomaticKeepAliveClientMixin<ChatScreen> {
  late ChattingProvider chattingProvider;
  String? _currentUid;
  StreamSubscription? _chatSubscription;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _chatRooms = [];
  bool _isLoadingChats = true;
  String? _chatError;
  Timer? _chatSafetyTimer;
  Timer? _chatReconnectTimer;
  int _chatGeneration = 0;
  int _chatReconnectAttempt = 0;

  @override
  void initState() {
    super.initState();
    chattingProvider = Provider.of<ChattingProvider>(context, listen: false);
    chattingProvider.searchController.clear();
    chattingProvider.isSearch = false;
    _initChatRooms();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        chattingProvider.getblockklisttApi(context);
      }
    });
  }

  void _initChatRooms() {
    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    String uid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? "").toString();
    if (uid.isNotEmpty) {
      _currentUid = uid;
      _subscribeChatRooms(uid);
    } else {
      unawaited(() async {
        try {
          final raw = await Preferences.fetchUserDetails();
          if (raw.isEmpty) {
            throw StateError('No signed-in user is available.');
          }
          final userModel = userModelFromJson(raw);
            final fetchedId = (userModel.userLogin?.id ?? "").toString();
            if (fetchedId.isEmpty) {
            throw StateError('The signed-in user has no user ID.');
          }
          if (mounted) {
              _currentUid = fetchedId;
              _subscribeChatRooms(fetchedId);
            }
          } catch (error) {
          if (mounted) {
            setState(() {
              _chatError = 'Unable to load conversations. Please try again.';
              _isLoadingChats = false;
            });
          }
        }
      }());
    }
  }

  void _subscribeChatRooms(String uid) {
    final generation = ++_chatGeneration;
    unawaited(_chatSubscription?.cancel());
    _chatReconnectTimer?.cancel();
    _chatSafetyTimer?.cancel();
    if (mounted) {
      setState(() {
        _chatError = null;
        _isLoadingChats = true;
      });
    } else {
      _chatError = null;
      _isLoadingChats = true;
    }

    _chatSafetyTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && _isLoadingChats) {
        setState(() {
          _isLoadingChats = false;
          _chatError = 'Unable to load conversations. Check your connection.';
        });
        _scheduleChatReconnect(uid);
      }
    });

    _chatSubscription = FirebaseFirestore.instance
        .collection("chat_rooms")
        .where("participants", arrayContains: uid)
        .snapshots()
        .listen((snapshot) {
      if (generation != _chatGeneration) return;
      if (mounted) {
        _chatSafetyTimer?.cancel();
        _chatReconnectAttempt = 0;
        setState(() {
          _chatRooms = snapshot.docs;
          _isLoadingChats = false;
          _chatError = null;
        });
      }
    }, onError: (Object error, StackTrace stackTrace) {
      if (generation != _chatGeneration) return;
      debugPrint("Chat rooms stream error: $error");
      if (mounted) {
        setState(() {
          _isLoadingChats = false;
          _chatError = 'Unable to load conversations. Check your connection.';
        });
      }
      _scheduleChatReconnect(uid);
    });
  }

  void _scheduleChatReconnect(String uid) {
    _chatReconnectTimer?.cancel();
    final delaySeconds = _chatReconnectAttempt < 1
        ? 1
        : _chatReconnectAttempt < 2
            ? 2
            : _chatReconnectAttempt < 3
                ? 4
                : _chatReconnectAttempt < 4
                    ? 8
                    : 30;
      if (_chatReconnectAttempt < 5) _chatReconnectAttempt++;
    _chatReconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      if (mounted && _currentUid == uid) {
        unawaited(FirebaseAuthService.ensureFirebaseCustomAuth(uid));
        _subscribeChatRooms(uid);
      }
    });
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _chatSubscription?.cancel();
    _chatSafetyTimer?.cancel();
    _chatReconnectTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    chattingProvider = Provider.of<ChattingProvider>(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: appbarr(
        context,
        AppLocalizations.of(context)?.translate("Chats") ?? "Chats",
        traling: InkWell(
          onTap: () {
            chattingProvider.searchController.clear();
            chattingProvider.updateIsSearch();
          },
          child: SvgPicture.asset(
            "assets/icons/Search.svg",
            height: 22,
            width: 22,
          ),
        ),
      ),
      body: SafeArea(
        child: _isLoadingChats
            ? Center(child: CircularProgressIndicator(color: AppColors.appColor))
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    chattingProvider.isSearch
                        ? TextField(
                            style: Theme.of(context).textTheme.bodySmall,
                            controller: chattingProvider.searchController,
                            decoration: InputDecoration(
                                contentPadding: const EdgeInsets.all(15),
                                isDense: true,
                                hintStyle:
                                    Theme.of(context).textTheme.bodySmall,
                                hintText: AppLocalizations.of(context)
                                        ?.translate("Search..") ??
                                    "Search..",
                                suffixIcon: InkWell(
                                  onTap: () {
                                    chattingProvider.updateIsSearch();
                                  },
                                  child: SizedBox(
                                      height: 25,
                                      width: 25,
                                      child: Center(
                                          child: SvgPicture.asset(
                                              "assets/icons/times.svg",
                                              height: 22,
                                              width: 22,
                                              colorFilter: ColorFilter.mode(
                                                  Theme.of(context)
                                                      .indicatorColor,
                                                  BlendMode.srcIn)))),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                      color: Theme.of(context)
                                              .dividerTheme
                                              .color ??
                                          Theme.of(context).dividerColor),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                      color: Theme.of(context)
                                              .dividerTheme
                                              .color ??
                                          Theme.of(context).dividerColor),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide:
                                      BorderSide(color: AppColors.appColor),
                                ),
                                disabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                      color: Theme.of(context)
                                              .dividerTheme
                                              .color ??
                                          Theme.of(context).dividerColor),
                                ),
                                errorBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide(
                                      color: Theme.of(context)
                                              .dividerTheme
                                              .color ??
                                          Theme.of(context).dividerColor),
                                )),
                            onChanged: (_) => setState(() {}),
                          )
                        : const SizedBox(),
                    Expanded(
                      child:
                          chattingProvider.searchController.text.trim().isEmpty
                        ? _buildUserList()
                              : _buildSearchedUserList(
                                  chattingProvider.searchController.text,
                                ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildUserList() {
    if (_isLoadingChats) {
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(vertical: 5),
        leading: commonSimmer(height: 50, width: 50, radius: 50),
        title: Row(
          children: [
            commonSimmer(height: 10, width: 50, radius: 10),
          ],
        ),
        subtitle: Row(
          children: [
            commonSimmer(height: 10, width: 30, radius: 10),
          ],
        ),
        trailing: commonSimmer(height: 10, width: 30, radius: 10),
      );
    }

    if (_chatError != null) {
      return Center(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _chatError!,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () {
                final uid = _currentUid;
                if (uid == null || uid.isEmpty) {
                  _initChatRooms();
                } else {
                  _subscribeChatRooms(uid);
                }
              },
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    String uid = (homeProv.uid ?? _currentUid ?? "").toString();
    final blocked =
        chattingProvider.getblockListApi?.blockedUids ?? const <String>{};

    // Filter out malformed/blocked rooms before checking empty state so
    // blocked conversations never leave an empty blank list.
    final visibleDocs = _chatRooms.where((doc) {
      final otherUid = ChatServices.otherParticipantId(doc.data(), uid);
      return otherUid.isNotEmpty && !blocked.contains(otherUid);
    }).toList();

    if (visibleDocs.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset(
              "assets/icons/Chat.svg",
              height: 60,
              width: 60,
              colorFilter: ColorFilter.mode(
                Theme.of(context).indicatorColor.withOpacity(0.3),
                BlendMode.srcIn,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              AppLocalizations.of(context)
                      ?.translate("No conversations yet") ??
                  "No conversations yet",
              style: TextStyle(
                color: Theme.of(context).indicatorColor.withOpacity(0.5),
                fontSize: 15,
              ),
            ),
          ],
        ),
      );
    }

    // Sort by timestamp descending
    visibleDocs.sort((a, b) {
      final dataA = a.data();
      final dataB = b.data();
      final tsA = dataA["timestamp"] is Timestamp ? (dataA["timestamp"] as Timestamp) : Timestamp(0, 0);
      final tsB = dataB["timestamp"] is Timestamp ? (dataB["timestamp"] as Timestamp) : Timestamp(0, 0);
      return tsB.compareTo(tsA);
    });

    return RefreshIndicator(
      color: AppColors.appColor,
      onRefresh: () async {
        await chattingProvider.getblockklisttApi(context);
        if (uid.isNotEmpty) {
          _subscribeChatRooms(uid);
        } else {
          _initChatRooms();
        }
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: visibleDocs.length,
        itemBuilder: (context, index) {
          return _buildChatRoomItem(visibleDocs[index], uid);
        },
      ),
    );
  }

  Widget _buildSearchedUserList(String searchText) {
    if (_chatError != null) return _buildUserList();
    final query = searchText.trim().toLowerCase();
    final homeProvider = Provider.of<HomeProvider>(context, listen: false);
    final myUid = (homeProvider.uid ?? _currentUid ?? '').toString();
    final blocked =
        chattingProvider.getblockListApi?.blockedUids ?? const <String>{};
    final results = _chatRooms.where((room) {
      final data = room.data();
      final participants = (data['participants'] as List? ?? const []);
      final otherUid = participants.firstWhere((id) => id.toString() != myUid, orElse: () => '').toString();
    if (otherUid.isEmpty || blocked.contains(otherUid)) return false;
      final users = data['users'];
      final otherUser = users is Map && users[otherUid] is Map
          ? users[otherUid] as Map
          : const <String, dynamic>{};
      final name = (otherUser['name'] ?? '').toString().toLowerCase();
      final lastMessage = (data['lastMessage'] ?? '').toString().toLowerCase();
      return name.contains(query) || lastMessage.contains(query);
    }).toList()
      ..sort((a, b) {
        final timestampA = a.data()['timestamp'];
        final timestampB = b.data()['timestamp'];
        final tsA = timestampA is Timestamp ? timestampA : Timestamp(0, 0);
        final tsB = timestampB is Timestamp ? timestampB : Timestamp(0, 0);
        return tsB.compareTo(tsA);
      });

    if (results.isEmpty) {
      return Center(
        child: Text(
          AppLocalizations.of(context)?.translate("User Not Found") ??
              "No conversations found",
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: results.length,
      itemBuilder: (context, index) =>
          _buildChatRoomItem(results[index], myUid),
    );
  }

  Widget _buildChatRoomItem(
    DocumentSnapshot<Map<String, dynamic>> document,
    String myUid,
  ) {
    if (document.data() == null) return const SizedBox();
    final data = document.data()!;
    final otherUid = ChatServices.otherParticipantId(data, myUid);
    if (otherUid.isEmpty) return const SizedBox();

    // Check block list
    final blocked =
        chattingProvider.getblockListApi?.blockedUids ?? const <String>{};
    if (blocked.contains(otherUid)) return const SizedBox();

    String otherName = "User";
    String otherPic = "";

    final users = data["users"];
    if (users is Map && users[otherUid] is Map) {
      final otherUser = users[otherUid] as Map;
      final candidateName = (otherUser["name"] ?? "").toString().trim();
      if (candidateName.isNotEmpty) {
        otherName = candidateName;
      }
      otherPic = ChatServices.firstProfileImage(otherUser["pic"]?.toString());
    }
    final avatarUrl = ChatServices.resolveAvatarUrl(otherPic, Config.baseUrl);

    String lastMsg = (data["lastMessage"] ?? "").toString();
    Timestamp? ts = data["timestamp"] is Timestamp ? data["timestamp"] as Timestamp : null;
    final unreadCount = ChatServices.unreadCountForUser(data, myUid);

    final timeString = ts != null
        ? DateFormat('hh:mm a').format(DateTime.fromMicrosecondsSinceEpoch(ts.microsecondsSinceEpoch))
        : "";
    final mutedTickColor = Theme.of(context).hintColor;

    return ListTile(
      dense: true,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ChattingPage(
              proPic: otherPic,
              resiverUserId: otherUid,
              resiverUseremail: otherName,
              userData: {
                "uid": otherUid,
                "name": otherName,
                "pro_pic": otherPic,
              },
            ),
          ),
        ).then((_) {
          if (mounted) {
            chattingProvider.getblockklisttApi(context);
          }
        });
      },
      contentPadding: const EdgeInsets.symmetric(vertical: 5),
      leading: avatarUrl.isEmpty
          ? const CircleAvatar(
              backgroundColor: Colors.transparent,
              radius: 25,
              backgroundImage: AssetImage("assets/Image/05.png"),
            )
          : CircleAvatar(
              backgroundColor: Colors.transparent,
              radius: 25,
              backgroundImage: NetworkImage(avatarUrl),
              onBackgroundImageError: (_, __) {},
            ),
      title: Text(
        otherName,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      subtitle: Row(
        children: [
          if (lastMsg.isNotEmpty && data["lastSender"]?.toString() == myUid) ...[
            data["isRead"] == true
                ? const Icon(Icons.done_all_rounded, size: 14, color: Color(0xFF29B6F6))
                : data["isDelivered"] == true
                    ? Icon(Icons.done_all_rounded, size: 14, color: mutedTickColor)
                    : Icon(Icons.done_rounded, size: 14, color: mutedTickColor),
            const SizedBox(width: 4),
          ],
          Expanded(
            child: Text(
              lastMsg.isEmpty
                  ? (AppLocalizations.of(context)?.translate("Start a conversation") ??
                      "Start a conversation")
                  : lastMsg,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: lastMsg.isEmpty
                  ? Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: Theme.of(context).hintColor,
                      )
                  : Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
        timeString,
        style: const TextStyle(fontSize: 10)),
          if (unreadCount > 0) ...[
            const SizedBox(height: 4),
            Container(
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.appColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                unreadCount > 99 ? '99+' : unreadCount.toString(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

late AndroidNotificationChannel channel;
late FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin;

void listenFCM() async {
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    RemoteNotification? notification = message.notification;
    AndroidNotification? android = message.notification?.android;
    if (notification != null && android != null && !kIsWeb) {
      flutterLocalNotificationsPlugin.show(
          notification.hashCode,
          notification.title,
          notification.body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              channel.id,
              channel.name,
              icon: '@mipmap/ic_launcher',
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentSound: true,
              presentBadge: true,
            ),
          ),
          payload: jsonEncode({
            "name": message.data["name"],
            "id": message.data["id"],
            "propic": message.data["propic"].toString(),
            "vcId": message.data["vcId"].toString(),
            "Audio": message.data["Audio"].toString(),
          }));
    }
  });
}

void requestPermission() async {
  FirebaseMessaging messaging = FirebaseMessaging.instance;

  NotificationSettings settings = await messaging.requestPermission(
    alert: true,
    announcement: false,
    badge: true,
    carPlay: false,
    criticalAlert: false,
    provisional: false,
    sound: true,
  );

  if (settings.authorizationStatus == AuthorizationStatus.authorized) {
  } else if (settings.authorizationStatus == AuthorizationStatus.provisional) {
  } else {}
}

// Future<void> initializeNotifications() async {
//   flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
//   const AndroidInitializationSettings initializationSettingsAndroid =
//       AndroidInitializationSettings('@mipmap/ic_launcher');
//   const InitializationSettings initializationSettings =
//       InitializationSettings(android: initializationSettingsAndroid);
//   await flutterLocalNotificationsPlugin.initialize(
//     initializationSettings,
//     onSelectNotification: (String? payload) async {
//       print(" 0 0 0 11 0 0 0 11 0 0 0 11 0 0 0 11 0 0 0 $payload");
//
//       if (payload != null) {
//         Map data = jsonDecode(payload);
//
//         if (data["vcId"] == "null" && data["Audio"] == "null") {
//           navigatorKey.currentState?.push(MaterialPageRoute(
//             builder: (context) => ChattingPage(
//                 resiverUserId: data["id"],
//                 resiverUseremail: data["name"],
//                 proPic: data["propic"]),
//           ));
//         } else if (data["vcId"] != null && data["Audio"] == "null") {
//           navigatorKey.currentState?.push(MaterialPageRoute(
//             builder: (context) => PickUpCall(userData: data, isAudio: false),
//           ));
//         } else if (data["Audio"] != null) {
//           navigatorKey.currentState?.push(MaterialPageRoute(
//             builder: (context) => PickUpCall(userData: data, isAudio: true),
//           ));
//         }
//       }
//     },
//   );
// }

Future<void> initializeNotifications() async {
  const AndroidInitializationSettings initializationSettingsAndroid =
  AndroidInitializationSettings('@mipmap/ic_launcher');

  const InitializationSettings initializationSettings =
  InitializationSettings(android: initializationSettingsAndroid);

  // Initialization
  await flutterLocalNotificationsPlugin.initialize(
    initializationSettings,
    onDidReceiveNotificationResponse: (NotificationResponse response) {
      // Handle notification response
      final String? payload = response.payload;

      if (payload != null) {
        Map<String, dynamic> data = jsonDecode(payload);

        if (data["vcId"] == "null" && data["Audio"] == "null") {
          navigatorKey.currentState?.push(MaterialPageRoute(
            builder: (context) => ChattingPage(
              resiverUserId: data["id"],
              resiverUseremail: data["name"],
              proPic: data["propic"],
              userData: data,
            ),
          ));
        } else if (data["vcId"] != null && data["Audio"] == "null") {
          navigatorKey.currentState?.push(MaterialPageRoute(
            builder: (context) => PickUpCall(userData: data, isAudio: false),
          ));
        } else if (data["Audio"] != null) {
          navigatorKey.currentState?.push(MaterialPageRoute(
            builder: (context) => PickUpCall(userData: data, isAudio: true),
          ));
        }
      }
    },
  );
}

void loadFCM() async {
  if (!kIsWeb) {
    channel = const AndroidNotificationChannel(
      'high_importance_channel', // id
      'High Importance Notifications', // title
      importance: Importance.high,
      enableVibration: true,
    );

    flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();

    /// Create an Android Notification Channel.
    ///
    /// We use this channel in the `AndroidManifest.xml` file to override the
    /// default FCM channel to enable heads up notifications.

    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    /// Update the iOS foreground notification presentation options to allow
    /// heads up notifications.

    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );
  }
}
