import 'dart:async';
import 'package:agora_rtc_engine/agora_rtc_engine.dart'
    if (dart.library.html) 'package:dating/stubs/agora_stub.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/agora_token_service.dart';
import 'package:dating/core/web_call_helper.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;
import 'package:dating/presentation/firebase/vc_provider.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';
import '../../core/ui.dart';
import '../screens/splash_bording/splash_screen.dart';
import 'chat_page.dart';

class VideoCall extends StatefulWidget {
  final String channel;
  final String? targetUid;
  final bool isCaller;
  final String? callerId;
  final String? callerName;
  final String? callerPic;
  final String? targetName;
  final String? targetPic;
  const VideoCall({
    super.key,
    required this.channel,
    this.targetUid,
    this.isCaller = false,
    this.callerId,
    this.callerName,
    this.callerPic,
    this.targetName,
    this.targetPic,
  });

  @override
  State<VideoCall> createState() => _VideoCallState();
}

class _VideoCallState extends State<VideoCall> {
  late VcProvider vcProvider;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _signalSubscription;
  Timer? _callTimeoutTimer;
  bool _isClosing = false;
  bool _hasSeenActiveSignal = false;
  bool _remoteAccepted = false;
  DateTime? _connectedAt;
  bool _callLogged = false;

  @override
  void initState() {
    super.initState();
    CallSignalHelper.isInActiveCall = true;
    WebCallHelper.stopRingtone();
    vcProvider = Provider.of<VcProvider>(context, listen: false);
    final effectiveKey = CallSignalHelper.resolveAgoraAppId(agoraVcKey);
    unawaited(_initVideoCall(effectiveKey));

    _callTimeoutTimer = Timer(
      const Duration(seconds: CallSignalHelper.outgoingRingTimeoutSeconds),
      () {
        if (mounted && !_isClosing && vcProvider.remoteUid == null && !_remoteAccepted) {
          Fluttertoast.showToast(msg: "User is not available right now. Please try again.");
          _endCallAndPop();
        }
      },
    );

    _signalSubscription = FirebaseFirestore.instance
        .collection("chat_rooms")
        .doc(widget.channel)
        .collection("isVcAvailable")
        .doc(widget.channel)
        .snapshots()
        .listen((event) {
      if (!mounted || _isClosing || event.data() == null) return;
      final data = event.data()!;
      if (data["accepted"] == true && !_remoteAccepted) {
        _remoteAccepted = true;
        _connectedAt ??= DateTime.now();
        _callTimeoutTimer?.cancel();
      }
      if (data["isVc"] == true) {
        _hasSeenActiveSignal = true;
        return;
      }
      if (data["isVc"] == false) {
        // Ignore stale cached false from an earlier ended call before sync
        if (event.metadata.isFromCache && !_hasSeenActiveSignal) {
          return;
        }
        _closeOnce();
      }
    });
  }

  Future<void> _initVideoCall(String fallbackAppId) async {
    final tokenRes = await AgoraTokenService().fetchToken(
      channel: widget.channel,
      callType: 'video',
      fallbackAppId: fallbackAppId,
    );
    if (!mounted || _isClosing) return;
    if (!tokenRes.success) {
      Fluttertoast.showToast(msg: tokenRes.message);
      _endCallAndPop();
      return;
    }
    await vcProvider.initAgora(
      tokenRes.appId,
      tokenRes.token,
      widget.channel,
      context,
      uid: tokenRes.uid,
    );
  }

  void _notifyEndedSignal() {
    unawaited(isvc(widget.channel, false).catchError((_) {}));
    final target = (widget.targetUid ?? '').trim();
    if (target.isNotEmpty) {
      unawaited(
        FirebaseFirestore.instance
            .collection("user_calls")
            .doc(target)
            .set({"status": "ended"}, SetOptions(merge: true))
            .catchError((_) {}),
      );
    }
  }

  void _recordCallLogOnce() {
    if (!widget.isCaller || _callLogged) return;
    _callLogged = true;
    final senderId = (widget.callerId ?? '').trim();
    final receiverId = (widget.targetUid ?? '').trim();
    if (senderId.isEmpty || receiverId.isEmpty) return;
    final wasConnected =
        _connectedAt != null || _remoteAccepted || vcProvider.remoteUid != null;
    final durationSec = wasConnected && _connectedAt != null
        ? DateTime.now().difference(_connectedAt!).inSeconds.clamp(1, 86400)
        : 0;
    unawaited(
      ChatServices.logCallEvent(
        senderId: senderId,
        senderName: widget.callerName ?? 'User',
        senderPic: widget.callerPic ?? '',
        receiverId: receiverId,
        receiverName: widget.targetName ?? 'User',
        receiverPic: widget.targetPic ?? '',
        callType: 'video',
        callStatus: wasConnected ? 'completed' : 'missed',
        durationSec: durationSec,
      ).catchError((_) {}),
    );
  }

  void _endCallAndPop() {
    if (_isClosing) return;
    _recordCallLogOnce();
    _notifyEndedSignal();
    _closeOnce();
  }

  void _closeOnce() {
    if (_isClosing) return;
    _isClosing = true;
    _recordCallLogOnce();
    _callTimeoutTimer?.cancel();
    WebCallHelper.stopRingtone();
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _isClosing = true;
    _recordCallLogOnce();
    _callTimeoutTimer?.cancel();
    _signalSubscription?.cancel();
    WebCallHelper.stopRingtone();
    CallSignalHelper.isInActiveCall = false;
    _notifyEndedSignal();
    unawaited(vcProvider.disposee());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    vcProvider = Provider.of<VcProvider>(context);
    if (vcProvider.remoteUid != null && _connectedAt == null) {
      _connectedAt = DateTime.now();
    }
    return Scaffold(
      backgroundColor: const Color(0xFF0B0D14),
      body: Stack(
        children: [
          // Fullscreen Remote Video Feed
          Positioned.fill(
            child: Container(
              color: const Color(0xFF0B0D14),
              child: vcProvider.remoteVideo(widget.channel, context),
            ),
          ),

          // Non-blocking error/reconnecting banner
          if (vcProvider.callError != null || vcProvider.isReconnecting)
            Positioned(
              top: MediaQuery.of(context).padding.top + 12,
              left: 16,
              right: 136,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: vcProvider.isReconnecting
                      ? Colors.amber.shade900.withOpacity(0.92)
                      : Colors.red.shade900.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  vcProvider.isReconnecting
                      ? "Reconnecting video call..."
                      : vcProvider.callError!,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),

          // Floating Local User Video Preview
          Align(
            alignment: Alignment.topRight,
            child: Padding(
              padding: const EdgeInsets.only(top: 40, right: 16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 110,
                  height: 160,
                  child: Container(
                    color: Colors.black,
                    child: vcProvider.videoMuted
                        ? const Center(
                            child: Icon(Icons.videocam_off, color: Colors.white70, size: 32),
                          )
                        : vcProvider.localUserJoined
                            ? AgoraVideoView(
                                controller: VideoViewController(
                                  rtcEngine: vcProvider.engine,
                                  canvas: const VideoCanvas(uid: 0),
                                ),
                              )
                            : Center(child: CircularProgressIndicator(color: AppColors.appColor)),
                  ),
                ),
              ),
            ),
          ),

          Positioned(
            bottom: 44,
            left: 16,
            right: 16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                InkWell(
                  onTap: vcProvider.toggleMute,
                  child: Container(
                    height: 52,
                    width: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: vcProvider.muteUnmute ? Colors.red.shade700 : Colors.black87,
                    ),
                    child: Icon(
                      vcProvider.muteUnmute ? Icons.mic_off : Icons.mic,
                      color: Colors.white,
                    ),
                  ),
                ),
                InkWell(
                  onTap: vcProvider.toggleVideo,
                  child: Container(
                    height: 52,
                    width: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: vcProvider.videoMuted ? Colors.red.shade700 : Colors.black87,
                    ),
                    child: Icon(
                      vcProvider.videoMuted ? Icons.videocam_off : Icons.videocam,
                      color: Colors.white,
                    ),
                  ),
                ),
                InkWell(
                  onTap: _endCallAndPop,
                  child: Container(
                    height: 58,
                    width: 58,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.red,
                    ),
                    child: const Icon(Icons.call_end, color: Colors.white),
                  ),
                ),
                InkWell(
                  onTap: vcProvider.switchCamera,
                  child: Container(
                    height: 52,
                    width: 52,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black87,
                    ),
                    child: const Icon(
                      Icons.cameraswitch_sharp,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
