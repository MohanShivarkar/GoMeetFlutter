import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/web_call_helper.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;
import 'package:dating/presentation/firebase/vc_provider.dart';
import 'package:dating/presentation/firebase/videocall_screen.dart';
import 'package:dating/presentation/screens/AudioCall/audiocall_screen.dart';
import 'package:dating/presentation/widgets/sizeboxx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';
import '../../main.dart';
import 'chat_page.dart';

class PickUpCall extends StatefulWidget {
  final Map userData;
  final bool isAudio;
  const PickUpCall({super.key, required this.userData, required this.isAudio});

  @override
  State<PickUpCall> createState() => _PickUpCallState();
}

class _PickUpCallState extends State<PickUpCall> {
  String ids = "";
  String dataids = "";
  late VcProvider vcProvider;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _signalSub;
  bool _isClosing = false;
  bool _hasSeenActiveSignal = false;
  bool _acceptedCall = false;

  @override
  void initState() {
    super.initState();
    CallSignalHelper.isInActiveCall = true;
    WebCallHelper.playRingtone();
    final callerName = (widget.userData["senderName"] ?? widget.userData["name"] ?? "User").toString();
    final rawCallerPic = (widget.userData["propic"] ?? widget.userData["pro_pic"] ?? "").toString();
    final callerPicUrl = ChatServices.resolveAvatarUrl(rawCallerPic, Config.baseUrl);
    WebCallHelper.showWebNotification(
      "Incoming ${widget.isAudio ? 'Audio' : 'Video'} Call",
      "Call from $callerName. Tap to answer.",
      callerPicUrl,
    );

    vcProvider = Provider.of<VcProvider>(context, listen: false);
    ids = widget.isAudio ? "Audio" : "vcId";
    dataids = widget.isAudio ? "Audio" : "isVc";
    final channelId = (widget.userData[ids] ?? '').toString().trim();
    if (channelId.isNotEmpty) {
      // Do NOT overwrite the caller's signal doc on open — just listen for remote cancel.
      // Ignore stale cached `false` snapshots left over from a previous call.
      _signalSub = FirebaseFirestore.instance
          .collection("chat_rooms")
          .doc(channelId)
          .collection("isVcAvailable")
          .doc(channelId)
          .snapshots()
          .listen((event) {
        if (!mounted || _isClosing || event.data() == null) return;
        final data = event.data()!;
        if (data[dataids] == true) {
          _hasSeenActiveSignal = true;
          return;
        }
        if (data[dataids] == false) {
          if (event.metadata.isFromCache && !_hasSeenActiveSignal) {
            return;
          }
          _closeAndMaybeOpenChat();
        }
      });
    }
  }

  void _closeAndMaybeOpenChat() {
    if (_isClosing) return;
    _isClosing = true;
    _signalSub?.cancel();
    WebCallHelper.stopRingtone();
    final openChat = vcProvider.ischatPage;
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    if (openChat) {
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (context) => ChattingPage(
            resiverUserId: (widget.userData["id"] ?? '').toString(),
            resiverUseremail: (widget.userData["name"] ?? 'User').toString(),
            proPic: ChatServices.firstProfileImage(widget.userData["propic"]?.toString()),
          ),
        ),
      );
    }
  }

  void _rejectCall({bool openChat = false}) {
    if (_isClosing) return;
    vcProvider.updateIschatPage(openChat);
    final channelId = (widget.userData[ids] ?? '').toString().trim();
    if (channelId.isNotEmpty) {
      unawaited(
        (widget.isAudio ? isAudio(channelId, false) : isvc(channelId, false))
            .catchError((_) {}),
      );
    }
    _closeAndMaybeOpenChat();
  }

  void _acceptCall() {
    if (_isClosing) return;
    _isClosing = true;
    _acceptedCall = true;
    CallSignalHelper.isInActiveCall = true;
    _signalSub?.cancel();
    WebCallHelper.stopRingtone();
    vcProvider.updateIschatPage(false);
    final channelId = (widget.userData[ids] ?? '').toString().trim();
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
    if (channelId.isEmpty) {
      CallSignalHelper.isInActiveCall = false;
      return;
    }

    if (widget.isAudio) {
      unawaited(isAudio(channelId, true).catchError((_) {}));
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (context) => PickUpAudioCall(
            channel: channelId,
            userData: widget.userData,
          ),
        ),
      );
    } else {
      unawaited(isvc(channelId, true, accepted: true).catchError((_) {}));
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (context) => VideoCall(
            channel: channelId,
            targetUid: (widget.userData["id"] ?? '').toString(),
          ),
        ),
      );
    }
  }

  @override
  void dispose() {
    _isClosing = true;
    _signalSub?.cancel();
    WebCallHelper.stopRingtone();
    vcProvider.ischatPage = false;
    if (!_acceptedCall) {
      CallSignalHelper.isInActiveCall = false;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    vcProvider = Provider.of<VcProvider>(context);
    final rawPropic = (widget.userData["propic"] ?? widget.userData["pro_pic"] ?? "").toString();
    final avatarUrl = ChatServices.resolveAvatarUrl(rawPropic, Config.baseUrl);
    final callerName = (widget.userData["name"] ?? widget.userData["senderName"] ?? "User").toString();
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: [0.1, 0.2, 0.4, 0.6, 0.7],
            colors: [
              Color(0xff62e2f4),
              Color(0xff8290f4),
              Color(0xfff269cf),
              Color(0xffef5b5e),
              Color(0xfff07f51),
            ],
          ),
        ),
        child: Column(
          children: [
            const Spacer(flex: 2),
            Container(
              height: 180,
              width: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                image: avatarUrl.isNotEmpty
                    ? DecorationImage(
                        image: NetworkImage(avatarUrl),
                        fit: BoxFit.cover,
                        onError: (_, __) {},
                      )
                    : const DecorationImage(image: AssetImage("assets/Image/05.png"), fit: BoxFit.cover),
              ),
            ),
            const SizBoxH(size: 0.03),
            Text(callerName, style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Colors.white)),
            const SizedBox(height: 10),
            Text(
              "Incoming ${widget.isAudio ? "Audio" : "Video"} Call From $callerName",
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white),
            ),
            const Spacer(flex: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                InkWell(
                  onTap: () => _rejectCall(openChat: false),
                  child: Container(
                    height: 60,
                    width: 60,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.red,
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.call_end,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
                InkWell(
                  onTap: _acceptCall,
                  child: Container(
                    height: 60,
                    width: 60,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.green,
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        "assets/icons/phone-fill.svg",
                        colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
                      ),
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => _rejectCall(openChat: true),
                  child: Container(
                    height: 60,
                    width: 60,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xffF0F0F0).withOpacity(0.3),
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        "assets/icons/Chat-fill.svg",
                        colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
