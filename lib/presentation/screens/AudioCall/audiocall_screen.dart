import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/agora_token_service.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/web_call_helper.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;
import 'package:dating/presentation/screens/AudioCall/audiocall_provider.dart';
import 'package:dating/presentation/screens/splash_bording/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';
import '../../../core/ui.dart';
import '../../firebase/chat_page.dart';

class PickUpAudioCall extends StatefulWidget {
  final Map userData;
  final String channel;
  const PickUpAudioCall({super.key, required this.userData, required this.channel});

  @override
  State<PickUpAudioCall> createState() => _PickUpAudioCallState();
}

class _PickUpAudioCallState extends State<PickUpAudioCall> {
  late AudioCallProvider audioCallProvider;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _signalSub;
  bool _isClosing = false;
  bool _callLogged = false;
  final DateTime _startedAt = DateTime.now();

  void _logAudioCallOnce() {
    if (_callLogged) return;
    if (widget.userData["isCaller"] != true) return;
    _callLogged = true;
    final callerId = (widget.userData["callerId"] ?? "").toString().trim();
    final receiverId =
        (widget.userData["receiverId"] ?? widget.userData["id"] ?? "")
            .toString()
            .trim();
    if (callerId.isEmpty || receiverId.isEmpty) return;
    final stopwatchSec = audioCallProvider.stopwatch.elapsed.inSeconds;
    final fallbackSec =
        DateTime.now().difference(_startedAt).inSeconds.clamp(1, 86400);
    final durationSec = stopwatchSec > 0 ? stopwatchSec : fallbackSec;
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
        callStatus: "completed",
        durationSec: durationSec,
      ).catchError((_) {}),
    );
  }

  @override
  void initState() {
    super.initState();
    CallSignalHelper.isInActiveCall = true;
    WebCallHelper.stopRingtone();
    audioCallProvider = Provider.of<AudioCallProvider>(context, listen: false);
    final effectiveKey = CallSignalHelper.resolveAgoraAppId(agoraVcKey);
    audioCallProvider.updateIsLoading(true);
    unawaited(_initAudioCall(effectiveKey));

    _signalSub = FirebaseFirestore.instance
        .collection("chat_rooms")
        .doc(widget.channel)
        .collection("isVcAvailable")
        .doc(widget.channel)
        .snapshots()
        .listen((event) {
      if (!mounted || _isClosing || event.data() == null) return;
      final data = event.data()!;
      if (data["Audio"] == false) {
        _closeOnce();
      }
    });
  }

  Future<void> _initAudioCall(String fallbackAppId) async {
    final tokenRes = await AgoraTokenService().fetchToken(
      channel: widget.channel,
      callType: 'audio',
      fallbackAppId: fallbackAppId,
    );
    if (!mounted || _isClosing) return;
    if (!tokenRes.success) {
      audioCallProvider.updateIsLoading(false);
      Fluttertoast.showToast(msg: tokenRes.message);
      _endCallAndPop();
      return;
    }
    await audioCallProvider.setupVoiceSDKEngine(
      tokenRes.appId,
      channel: widget.channel,
    );
    if (!mounted || _isClosing) return;
    audioCallProvider.stopwatch = Stopwatch();
    audioCallProvider.managetimer();
    await audioCallProvider.join(
      widget.channel,
      tokenRes.token,
      rtcUid: tokenRes.uid,
    );
    if (!mounted || _isClosing) return;
    audioCallProvider.updateIsLoading(false);
  }

  void _endCallAndPop() {
    if (_isClosing) return;
    _logAudioCallOnce();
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
    _closeOnce();
  }

  void _closeOnce() {
    if (_isClosing) return;
    _isClosing = true;
    _logAudioCallOnce();
    _signalSub?.cancel();
    WebCallHelper.stopRingtone();
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _isClosing = true;
    _logAudioCallOnce();
    _signalSub?.cancel();
    WebCallHelper.stopRingtone();
    CallSignalHelper.isInActiveCall = false;
    unawaited(isAudio(widget.channel, false).catchError((_) {}));
    unawaited(audioCallProvider.leave());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    audioCallProvider = Provider.of<AudioCallProvider>(context);
    final pic = (widget.userData["propic"] ?? widget.userData["pro_pic"] ?? "").toString();
    final avatarUrl = ChatServices.resolveAvatarUrl(pic, Config.baseUrl);
    final name = (widget.userData["senderName"] ?? widget.userData["name"] ?? "User").toString();
    return Scaffold(
      body: audioCallProvider.isLoading
          ? Center(child: CircularProgressIndicator(color: AppColors.appColor))
          : Container(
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
                  if (audioCallProvider.callError != null)
                    Padding(
                      padding: EdgeInsets.only(
                        top: MediaQuery.of(context).padding.top + 16,
                        left: 20,
                        right: 20,
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.red.shade900.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          audioCallProvider.callError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ),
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
                    audioCallProvider.returnFormattedText(),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      InkWell(
                        onTap: audioCallProvider.toggleMute,
                        child: Container(
                          height: 52,
                          width: 52,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: audioCallProvider.muteUnmute ? Colors.red.shade700 : Colors.black87,
                          ),
                          child: Icon(
                            audioCallProvider.muteUnmute ? Icons.mic_off : Icons.mic,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      InkWell(
                        onTap: _endCallAndPop,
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
