import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';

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

/// Non-web implementation using image_picker for images and graceful fallbacks
/// for voice recording/file downloads when native plugins are not attached.
class ChatMediaIO {
  static bool get supportsVoiceRecording => false;
  static bool get supportsAudioPlayback => false;

  static Future<PickedChatMedia?> pickFile({required String accept}) async {
    if (accept.startsWith('image/')) {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked == null) return null;
      final bytes = await picked.readAsBytes();
      return PickedChatMedia(
        bytes: bytes,
        fileName: picked.name.isNotEmpty ? picked.name : 'photo.jpg',
        mimeType: 'image/jpeg',
      );
    }
    throw UnsupportedError(
      'Document file picker is currently supported on Web browsers.',
    );
  }

  static Future<void> startVoiceRecording() async {
    throw UnsupportedError(
      'Voice message recording is currently supported on Web browsers.',
    );
  }

  static Future<PickedChatMedia> stopVoiceRecording() async {
    throw UnsupportedError(
      'Voice message recording is currently supported on Web browsers.',
    );
  }

  static void cancelVoiceRecording() {}

  static void playAudio({
    required String id,
    required String url,
    required void Function(int positionMs, int durationMs) onProgress,
    required void Function() onEnded,
    required void Function(String error) onError,
  }) {
    onError('Inline audio playback is supported on Web browsers.');
  }

  static void pauseAudio(String id) {}

  static void seekAudio(String id, double ratio) {}

  static void stopAllAudio() {}

  static void downloadFile(String url, {String? fileName}) {}
}
