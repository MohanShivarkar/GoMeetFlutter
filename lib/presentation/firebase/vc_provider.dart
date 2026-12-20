import 'package:agora_rtc_engine/agora_rtc_engine.dart'
    if (dart.library.html) 'package:dating/stubs/agora_stub.dart';
import 'package:dating/core/agora_token_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart'
    if (dart.library.html) 'package:dating/stubs/permission_stub.dart';
import '../../language/localization/app_localization.dart';

class VcProvider extends ChangeNotifier {
  int? _remoteUid;
  bool localUserJoined = false;
  RtcEngine? _engine;
  bool muteUnmute = false;
  bool videoMuted = false;
  bool isReconnecting = false;
  String? callError;
  bool _disposedCall = false;

  RtcEngine get engine {
    _engine ??= createAgoraRtcEngine();
    return _engine!;
  }

  Future<void> initAgora(
    appId,
    token,
    channel,
    context, {
    int uid = 0,
  }) async {
    _disposedCall = false;
    callError = null;
    isReconnecting = false;
    localUserJoined = false;
    _remoteUid = null;
    muteUnmute = false;
    videoMuted = false;
    notifyListeners();

    try {
      if (!kIsWeb) {
        final statuses = await [Permission.microphone, Permission.camera].request();
        final micDenied = statuses[Permission.microphone]?.isDenied == true ||
            statuses[Permission.microphone]?.isPermanentlyDenied == true;
        final camDenied = statuses[Permission.camera]?.isDenied == true ||
            statuses[Permission.camera]?.isPermanentlyDenied == true;
        if (micDenied && camDenied) {
          callError = 'Camera and microphone permissions are required for video calls.';
          notifyListeners();
          return;
        }
      }

      final rtc = createAgoraRtcEngine();
      _engine = rtc;
      await rtc.initialize(RtcEngineContext(
        appId: appId,
        channelProfile: ChannelProfileType.channelProfileLiveBroadcasting,
      ));
      if (_disposedCall) return;

      rtc.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
            if (_disposedCall) return;
            localUserJoined = true;
            notifyListeners();
          },
          onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
            if (_disposedCall) return;
            _remoteUid = remoteUid;
            isReconnecting = false;
            notifyListeners();
          },
          onConnectionStateChanged: (RtcConnection connection, ConnectionStateType state, ConnectionChangedReasonType reason) {
            if (_disposedCall) return;
            if (state == ConnectionStateType.connectionStateReconnecting) {
              isReconnecting = true;
              notifyListeners();
            } else if (state == ConnectionStateType.connectionStateConnected) {
              isReconnecting = false;
              notifyListeners();
            }
          },
          onUserOffline: (RtcConnection connection, int remoteUid, UserOfflineReasonType reason) {
            if (_disposedCall) return;
            if (_remoteUid == remoteUid) {
              _remoteUid = null;
            }
            notifyListeners();
          },
          onTokenPrivilegeWillExpire: (RtcConnection connection, String _) async {
            debugPrint('[AgoraVideo] Token expiring for channel ${connection.channelId}');
            if (_disposedCall || _engine == null) return;
            final refreshed = await AgoraTokenService().fetchToken(
              channel: channel.toString(),
              callType: 'video',
              fallbackAppId: appId.toString(),
            );
            if (!_disposedCall && refreshed.success && refreshed.token.isNotEmpty) {
              try {
                await _engine?.renewToken(refreshed.token);
              } catch (e) {
                debugPrint('[AgoraVideo] renewToken failed: $e');
              }
            }
          },
          onError: (ErrorCodeType err, String msg) {
            if (_disposedCall) return;
            callError = msg.isNotEmpty ? msg : 'Video call connection error.';
            notifyListeners();
          },
        ),
      );

      await rtc.setClientRole(role: ClientRoleType.clientRoleBroadcaster);
      await rtc.enableVideo();
      await rtc.startPreview();
      if (_disposedCall) return;

      await rtc.joinChannel(
        token: token,
        channelId: channel,
        uid: uid,
        options: const ChannelMediaOptions(),
      );
    } catch (e) {
      if (!_disposedCall) {
        callError = 'Unable to start video call. Please check camera/mic permissions.';
        notifyListeners();
      }
    }
  }

  Future<void> toggleMute() async {
    muteUnmute = !muteUnmute;
    notifyListeners();
    try {
      await _engine?.muteLocalAudioStream(muteUnmute);
    } catch (e) {
      debugPrint('[AgoraVideo] toggleMute error: $e');
    }
  }

  Future<void> toggleVideo() async {
    videoMuted = !videoMuted;
    notifyListeners();
    try {
      await _engine?.muteLocalVideoStream(videoMuted);
    } catch (e) {
      debugPrint('[AgoraVideo] toggleVideo error: $e');
    }
  }

  Future<void> switchCamera() async {
    try {
      await _engine?.switchCamera();
    } catch (e) {
      debugPrint('[AgoraVideo] switchCamera error: $e');
    }
  }

  Future<void> disposee() async {
    _disposedCall = true;
    final rtc = _engine;
    _engine = null;
    localUserJoined = false;
    _remoteUid = null;
    muteUnmute = false;
    videoMuted = false;
    isReconnecting = false;
    callError = null;
    if (rtc != null) {
      try { await rtc.leaveChannel(); } catch (_) {}
      try { await rtc.disableVideo(); } catch (_) {}
      try { await rtc.disableAudio(); } catch (_) {}
      try { await rtc.release(); } catch (_) {}
    }
  }

  bool ischatPage = false;

  updateIschatPage(bool value) {
    ischatPage = value;
    notifyListeners();
  }

  int? get remoteUid => _remoteUid;

  Widget remoteVideo(channel, context) {
    if (_remoteUid != null && _engine != null) {
      return SizedBox.expand(
        child: AgoraVideoView(
          controller: VideoViewController.remote(
            rtcEngine: _engine!,
            canvas: VideoCanvas(uid: _remoteUid),
            connection: RtcConnection(channelId: channel),
          ),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: 20),
            Text(
              AppLocalizations.of(context)?.translate("Please wait for user to join") ??
                  "Calling... Waiting for user to join",
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
