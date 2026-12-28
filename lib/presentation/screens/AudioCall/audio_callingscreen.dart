import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/config.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;
import 'package:dating/presentation/screens/AudioCall/audiocall_screen.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import '../../../language/localization/app_localization.dart';
import '../../firebase/chat_page.dart';

class AudioCallingScreen extends StatefulWidget {
  final Map userData;
  final String channel;
  const AudioCallingScreen({super.key, required this.userData, required this.channel});

  @override
  State<AudioCallingScreen> createState() => _AudioCallingScreenState();
}

class _AudioCallingScreenState extends State<AudioCallingScreen> {
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _signalSub;
  Timer? _ringTimeoutTimer;
  bool _accepted = false;
  bool _closed = false;
  bool _callLogged = false;

  void _logMissedAudioCallOnce() {
    if (_accepted || _callLogged) return;
    if (widget.userData["isCaller"] != true) return;
    _callLogged = true;
    final callerId = (widget.userData["callerId"] ?? "").toString().trim();
    final receiverId =
        (widget.userData["receiverId"] ?? widget.userData["id"] ?? "")
            .toString()
            .trim();
    if (callerId.isEmpty || receiverId.isEmpty) return;
    unawaited(
      ChatServices.logCallEvent(
        senderId: callerId,
        senderName: (widget.userData["callerName"] ?? "User").toString(),
        senderPic: (widget.userData["callerPic"] ?? "").toString(),
        receiverId: receiverId,
        receiverName: (widget.userData["targetName"] ??
                widget.userData["name"] ??
                "User")
            .toString(),
        receiverPic: (widget.userData["targetPic"] ??
                widget.userData["pro_pic"] ??
                "")
            .toString(),
        callType: "audio",
        callStatus: "missed",
        durationSec: 0,
      ).catchError((_) {}),
    );
  }

  @override
  void initState() {
    super.initState();
    _ringTimeoutTimer = Timer(
      const Duration(seconds: CallSignalHelper.outgoingRingTimeoutSeconds),
      () {
        if (mounted && !_closed && !_accepted) {
          Fluttertoast.showToast(msg: "User is not available right now. Please try again.");
          _cancelAndClose();
        }
      },
    );

    _signalSub = FirebaseFirestore.instance
        .collection("chat_rooms")
        .doc(widget.channel)
        .collection("isVcAvailable")
        .doc(widget.channel)
        .snapshots()
        .listen((event) {
      if (!mounted || _closed || event.data() == null) return;
      final data = event.data()!;
      if (data["Audio"] == true) {
        // Receiver accepted: mark _accepted so dispose() does NOT write Audio=false!
        _accepted = true;
        _closed = true;
        _ringTimeoutTimer?.cancel();
        _signalSub?.cancel();
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => PickUpAudioCall(
              channel: widget.channel,
              userData: widget.userData,
            ),
          ),
        );
      } else if (data["Audio"] == false) {
        _closed = true;
        _logMissedAudioCallOnce();
        _ringTimeoutTimer?.cancel();
        _signalSub?.cancel();
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      }
    });
  }

  void _sendCancelSignal() {
    unawaited(isAudio(widget.channel, false).catchError((_) {}));
    final receiverId = (widget.userData["receiverId"] ?? widget.userData["id"] ?? "").toString().trim();
    if (receiverId.isNotEmpty) {
      unawaited(
        FirebaseFirestore.instance
            .collection("user_calls")
            .doc(receiverId)
            .set({"status": "ended"}, SetOptions(merge: true))
            .catchError((_) {}),
      );
    }
  }

  void _cancelAndClose() {
    if (_closed) return;
    _closed = true;
    _logMissedAudioCallOnce();
    _ringTimeoutTimer?.cancel();
    _signalSub?.cancel();
    _sendCancelSignal();
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _ringTimeoutTimer?.cancel();
    _signalSub?.cancel();
    // Only send cancel/ended when caller aborted/timed out; NEVER when transitioning into active call.
    if (!_accepted) {
      _logMissedAudioCallOnce();
      _sendCancelSignal();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pic = (widget.userData["pro_pic"] ?? widget.userData["propic"] ?? "").toString();
    final avatarUrl = ChatServices.resolveAvatarUrl(pic, Config.baseUrl);
    final name = (widget.userData["senderName"] ?? widget.userData["name"] ?? "User").toString();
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
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Spacer(),
            CircleAvatar(
              radius: 70,
              backgroundImage: avatarUrl.isNotEmpty
                  ? NetworkImage(avatarUrl)
                  : const AssetImage("assets/Image/05.png") as ImageProvider,
              onBackgroundImageError: (_, __) {},
            ),
            const SizedBox(height: 10),
            Text(name, style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: Colors.white)),
            const SizedBox(height: 5),
            Text(
              AppLocalizations.of(context)?.translate("Ringing..") ?? "Ringing..",
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white),
            ),
            const Spacer(),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                InkWell(
                  onTap: _cancelAndClose,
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
              ],
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
