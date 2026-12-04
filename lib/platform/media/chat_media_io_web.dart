// Web implementation of ChatMediaIO bridging web/chat_media_helper.js.
// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:async';
import 'dart:convert';
import 'dart:js' as js;
import 'dart:typed_data';

class PickedChatMedia {
  final Uint8List bytes;
  final String fileName;
  final String mimeType;
  final int? durationMs;

  const PickedChatMedia({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
    this.durationMs,
  });
}

class ChatMediaIO {
  static bool get supportsVoiceRecording => true;
  static bool get supportsAudioPlayback => true;

  static js.JsObject? get _bridge {
    if (js.context.hasProperty('loveCloudChatMedia')) {
      return js.context['loveCloudChatMedia'] as js.JsObject?;
    }
    return null;
  }

  static Future<PickedChatMedia?> pickFile({required String accept}) async {
    final bridge = _bridge;
    if (bridge == null) {
      throw StateError('Web media bridge is unavailable.');
    }
    final completer = Completer<PickedChatMedia?>();
    bridge.callMethod('pickFile', [
      accept,
      (dynamic rawJson) {
        if (completer.isCompleted) return;
        if (rawJson == null || rawJson.toString().isEmpty) {
          completer.complete(null);
          return;
        }
        try {
          final map = jsonDecode(rawJson.toString()) as Map<String, dynamic>;
          final b64 = (map['base64'] ?? '').toString();
          completer.complete(
            PickedChatMedia(
              bytes: base64Decode(b64),
              fileName: (map['name'] ?? 'attachment').toString(),
              mimeType: (map['mimeType'] ?? 'application/octet-stream').toString(),
            ),
          );
        } catch (e) {
          completer.completeError(e);
        }
      },
      (dynamic err) {
        if (!completer.isCompleted) {
          completer.completeError(StateError(err.toString()));
        }
      },
    ]);
    return completer.future;
  }

  static Future<void> startVoiceRecording() async {
    final bridge = _bridge;
    if (bridge == null) {
      throw StateError('Web voice recorder is unavailable.');
    }
    final completer = Completer<void>();
    bridge.callMethod('startRecording', [
      () {
        if (!completer.isCompleted) completer.complete();
      },
      (dynamic err) {
        if (!completer.isCompleted) {
          completer.completeError(StateError(err.toString()));
        }
      },
    ]);
    return completer.future;
  }

  static Future<PickedChatMedia> stopVoiceRecording() async {
    final bridge = _bridge;
    if (bridge == null) {
      throw StateError('Web voice recorder is unavailable.');
    }
    final completer = Completer<PickedChatMedia>();
    bridge.callMethod('stopRecording', [
      (dynamic rawJson) {
        if (completer.isCompleted) return;
        try {
          final map = jsonDecode(rawJson.toString()) as Map<String, dynamic>;
          final b64 = (map['base64'] ?? '').toString();
          completer.complete(
            PickedChatMedia(
              bytes: base64Decode(b64),
              fileName: (map['name'] ?? 'voice.webm').toString(),
              mimeType: (map['mimeType'] ?? 'audio/webm').toString(),
              durationMs: int.tryParse((map['durationMs'] ?? '').toString()),
            ),
          );
        } catch (e) {
          completer.completeError(e);
        }
      },
      (dynamic err) {
        if (!completer.isCompleted) {
          completer.completeError(StateError(err.toString()));
        }
      },
    ]);
    return completer.future;
  }

  static void cancelVoiceRecording() {
    try {
      _bridge?.callMethod('cancelRecording');
    } catch (_) {}
  }

  static void playAudio({
    required String id,
    required String url,
    required void Function(int positionMs, int durationMs) onProgress,
    required void Function() onEnded,
    required void Function(String error) onError,
  }) {
    final bridge = _bridge;
    if (bridge == null) {
      onError('Audio playback is unavailable.');
      return;
    }
    bridge.callMethod('playAudio', [
      id,
      url,
      (dynamic pos, dynamic dur) {
        onProgress(
          int.tryParse(pos.toString()) ?? 0,
          int.tryParse(dur.toString()) ?? 0,
        );
      },
      () => onEnded(),
      (dynamic err) => onError(err.toString()),
    ]);
  }

  static void pauseAudio(String id) {
    try {
      _bridge?.callMethod('pauseAudio', [id]);
    } catch (_) {}
  }

  static void seekAudio(String id, double ratio) {
    try {
      _bridge?.callMethod('seekAudio', [id, ratio]);
    } catch (_) {}
  }

  static void stopAllAudio() {
    try {
      _bridge?.callMethod('stopAllAudio');
    } catch (_) {}
  }

  static void downloadFile(String url, {String? fileName}) {
    try {
      _bridge?.callMethod('downloadFile', [url, fileName ?? '']);
    } catch (_) {}
  }
}
