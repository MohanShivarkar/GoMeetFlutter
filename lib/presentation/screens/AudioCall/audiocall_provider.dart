import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart'
    if (dart.library.html) 'package:dating/stubs/agora_stub.dart';
import 'package:dating/core/agora_token_service.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart'
    if (dart.library.html) 'package:dating/stubs/permission_stub.dart';

class AudioCallProvider extends ChangeNotifier {
  int uid = 0;
  int? _remoteUid;
  bool isJoined = false;
  RtcEngine? _agoraEngine;
  bool muteUnmute = false;
  bool isLoading = false;
  String? callError;
  bool _disposedCall = false;

  Stopwatch stopwatch = Stopwatch();
  Timer? _timer;

  int? get remoteUid => _remoteUid;

  RtcEngine get agoraEngine {
    _agoraEngine ??= createAgoraRtcEngine();
    return _agoraEngine!;
  }

  void updateIsLoading(bool value) {
    isLoading = value;
    notifyListeners();
  }

  void updateMuteUnmute() {
    muteUnmute = !muteUnmute;
    notifyListeners();
  }

  Future<void> toggleMute() async {
    muteUnmute = !muteUnmute;
    notifyListeners();
    try {
      await _agoraEngine?.muteLocalAudioStream(muteUnmute);
    } catch (e) {
      debugPrint('[AgoraAudio] toggleMute error: $e');
    }
  }

  Future<void> setupVoiceSDKEngine(appId, {String channel = ''}) async {
    _disposedCall = false;
    callError = null;
    isJoined = false;
    _remoteUid = null;
    muteUnmute = false;

    try {
      if (!kIsWeb) {
        final statuses = await [Permission.microphone].request();
        final micDenied = statuses[Permission.microphone]?.isDenied == true ||
            statuses[Permission.microphone]?.isPermanentlyDenied == true;
        if (micDenied) {
          callError = 'Microphone permission is required for audio calls.';
          notifyListeners();
          return;
        }
      }

      final rtc = createAgoraRtcEngine();
      _agoraEngine = rtc;
      await rtc.initialize(RtcEngineContext(appId: appId));
      if (_disposedCall) return;

      rtc.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
            if (_disposedCall) return;
            isJoined = true;
            notifyListeners();
          },
          onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
            if (_disposedCall) return;
            if (!stopwatch.isRunning) {
              stopwatch.start();
            }
            _remoteUid = remoteUid;
            notifyListeners();
          },
          onUserOffline: (RtcConnection connection, int remoteUid, UserOfflineReasonType reason) {
            if (_disposedCall) return;
            if (_remoteUid == remoteUid) {
              _remoteUid = null;
            }
            notifyListeners();
          },
          onTokenPrivilegeWillExpire: (RtcConnection connection, String _) async {
            if (_disposedCall || _agoraEngine == null || channel.isEmpty) return;
            final refreshed = await AgoraTokenService().fetchToken(
              channel: channel,
              callType: 'audio',
              fallbackAppId: appId.toString(),
            );
            if (!_disposedCall && refreshed.success && refreshed.token.isNotEmpty) {
              try {
                await _agoraEngine?.renewToken(refreshed.token);
              } catch (e) {
                debugPrint('[AgoraAudio] renewToken failed: $e');
              }
            }
          },
          onError: (ErrorCodeType err, String msg) {
            if (_disposedCall) return;
            callError = msg.isNotEmpty ? msg : 'Audio call connection error.';
            notifyListeners();
          },
        ),
      );
    } catch (e) {
      if (!_disposedCall) {
        callError = 'Unable to initialize audio call. Please check microphone permissions.';
        notifyListeners();
      }
    }
  }

  Future<void> join(channel, token, {int? rtcUid}) async {
    if (_disposedCall || _agoraEngine == null) return;
    if (rtcUid != null) {
      uid = rtcUid;
    }
    try {
      const options = ChannelMediaOptions(
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
        channelProfile: ChannelProfileType.channelProfileCommunication,
      );
      await _agoraEngine!.joinChannel(
        token: token,
        channelId: channel,
        options: options,
        uid: uid,
      );
    } catch (e) {
      if (!_disposedCall) {
        callError = 'Unable to join audio call.';
        notifyListeners();
      }
    }
  }

  Future<void> leave() async {
    _disposedCall = true;
    _timer?.cancel();
    _timer = null;
    stopwatch
      ..stop()
      ..reset();
    isJoined = false;
    _remoteUid = null;
    muteUnmute = false;
    isLoading = false;
    callError = null;
    final rtc = _agoraEngine;
    _agoraEngine = null;
    if (rtc != null) {
      try { await rtc.leaveChannel(); } catch (_) {}
      try { await rtc.release(); } catch (_) {}
    }
    notifyListeners();
  }

  void handleStartStop() {
    if (stopwatch.isRunning) {
      stopwatch.stop();
    } else {
      stopwatch.start();
    }
  }

  void managetimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_disposedCall && stopwatch.isRunning) {
        notifyListeners();
      }
    });
  }

  String returnFormattedText() {
    if (_remoteUid == null && !stopwatch.isRunning) {
      return isJoined ? 'Connected — Waiting for peer...' : 'Connecting...';
    }
    return CallSignalHelper.formatDuration(stopwatch.elapsed);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}
