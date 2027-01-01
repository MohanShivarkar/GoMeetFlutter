import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dating/core/api.dart';

/// Supported chat message content types.
class ChatMessageType {
  static const String text = 'text';
  static const String image = 'image';
  static const String audio = 'audio';
  static const String file = 'file';
  static const String call = 'call';

  static String normalize(String? raw) {
    final cleaned = (raw ?? '').trim().toLowerCase();
    switch (cleaned) {
      case image:
      case audio:
      case file:
      case call:
        return cleaned;
      default:
        return text;
    }
  }
}

/// Client-side validation & formatting helpers for chat media attachments.
class ChatMediaHelper {
  static const int maxImageBytes = 5 * 1024 * 1024; // 5 MB
  static const int maxAudioBytes = 10 * 1024 * 1024; // 10 MB
  static const int maxFileBytes = 10 * 1024 * 1024; // 10 MB

  static const Set<String> blockedExtensions = {
    'php',
    'phtml',
    'php3',
    'php4',
    'php5',
    'phar',
    'js',
    'mjs',
    'cjs',
    'html',
    'htm',
    'xhtml',
    'svg',
    'exe',
    'dll',
    'bat',
    'cmd',
    'sh',
    'bash',
    'ps1',
    'vbs',
    'msi',
    'com',
  };

  static const Set<String> allowedImageExtensions = {
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
  };

  static const Set<String> allowedAudioExtensions = {
    'webm',
    'ogg',
    'mp3',
    'wav',
    'm4a',
    'aac',
  };

  static const Set<String> allowedFileExtensions = {
    'pdf',
    'txt',
    'csv',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'zip',
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
    'mp3',
    'wav',
    'ogg',
    'm4a',
    'webm',
  };

  static String extensionOf(String fileName) {
    final trimmed = fileName.trim();
    final dot = trimmed.lastIndexOf('.');
    if (dot < 0 || dot == trimmed.length - 1) return '';
    return trimmed.substring(dot + 1).toLowerCase();
  }

  /// Validates media bytes and filename before uploading.
  /// Returns `null` when valid, or a user-facing error message when invalid.
  static String? validate({
    required Uint8List bytes,
    required String mediaType,
    required String fileName,
  }) {
    if (bytes.isEmpty) {
      return 'Selected attachment is empty.';
    }
    final type = ChatMessageType.normalize(mediaType);
    final ext = extensionOf(fileName);
    if (ext.isNotEmpty && blockedExtensions.contains(ext)) {
      return 'This file type is not allowed for security reasons.';
    }

    if (type == ChatMessageType.image) {
      if (bytes.length > maxImageBytes) {
        return 'Images must be 5 MB or smaller.';
      }
      if (!_hasImageMagicBytes(bytes)) {
        return 'Please choose a valid JPEG, PNG, WebP, or GIF image.';
      }
      return null;
    }

    if (type == ChatMessageType.audio) {
      if (bytes.length > maxAudioBytes) {
        return 'Voice messages must be 10 MB or smaller.';
      }
      if (ext.isNotEmpty && !allowedAudioExtensions.contains(ext)) {
        return 'Unsupported audio format.';
      }
      return null;
    }

    if (type == ChatMessageType.file) {
      if (bytes.length > maxFileBytes) {
        return 'Files must be 10 MB or smaller.';
      }
      if (ext.isEmpty || !allowedFileExtensions.contains(ext)) {
        return 'Unsupported file type. Allowed: PDF, TXT, CSV, Office docs, ZIP, images, or audio.';
      }
      if (ext == 'pdf' &&
          (bytes.length < 5 ||
              bytes[0] != 0x25 ||
              bytes[1] != 0x50 ||
              bytes[2] != 0x44 ||
              bytes[3] != 0x46 ||
              bytes[4] != 0x2D)) {
        return 'Invalid PDF file.';
      }
      return null;
    }

    return 'Unsupported media type.';
  }

  static bool _hasImageMagicBytes(Uint8List bytes) {
    if (bytes.length < 4) return false;
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return true;
    // PNG: 89 50 4E 47
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // GIF: GIF87a / GIF89a
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
    // WebP: RIFF....WEBP
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    return false;
  }

  static final Map<String, _SignedMediaEntry> _signedUrlCache = {};
  static final Map<String, Future<String>> _inFlightSignRequests = {};

  static String _normalizeApiBase(String baseUrlApi) => baseUrlApi.endsWith('/')
      ? baseUrlApi.substring(0, baseUrlApi.length - 1)
      : baseUrlApi;

  static String _normalizeMediaPath(String rawUrl) {
    final cleaned = rawUrl.trim();
    return cleaned.startsWith('/') ? cleaned.substring(1) : cleaned;
  }

  static String _cacheKey(String normalizedPath, bool download, String? fileName) {
    final cleanName = (fileName ?? '').trim();
    return '$normalizedPath|${download ? '1' : '0'}|$cleanName';
  }

  /// Clears all cached short-lived signed chat media URLs (call on logout).
  static void clearSignedUrlCache() {
    _signedUrlCache.clear();
    _inFlightSignRequests.clear();
  }

  /// Pre-populates the in-memory signed URL cache (e.g. from chat_media_upload.php).
  static void cacheSignedUrl(
    String rawPath,
    String signedFullUrl, {
    bool download = false,
    String? fileName,
    int? expiresAtEpochSec,
  }) {
    final normalizedPath = _normalizeMediaPath(rawPath);
    if (normalizedPath.isEmpty || signedFullUrl.trim().isEmpty) return;
    final exp = expiresAtEpochSec ??
        ((DateTime.now().millisecondsSinceEpoch ~/ 1000) + 3500);
    _signedUrlCache[_cacheKey(normalizedPath, download, fileName)] =
        _SignedMediaEntry(url: signedFullUrl.trim(), expiresAtSec: exp);
  }

  /// Synchronously returns a cached valid signed URL if one is available.
  static String? getCachedSignedUrl(
    String? rawUrl, {
    bool download = false,
    String? fileName,
  }) {
    final cleaned = (rawUrl ?? '').trim();
    if (cleaned.isEmpty) return null;
    if (cleaned.startsWith('http://') || cleaned.startsWith('https://')) {
      return cleaned;
    }
    final normalizedPath = _normalizeMediaPath(cleaned);
    final key = _cacheKey(normalizedPath, download, fileName);
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final cached = _signedUrlCache[key];
    if (cached != null && cached.expiresAtSec > nowSec + 60) {
      return cached.url;
    }
    if (cached != null) {
      _signedUrlCache.remove(key);
    }
    // For inline display without custom fileName, also check default cache entry
    if (!download && (fileName ?? '').trim().isNotEmpty) {
      final generic = _signedUrlCache[_cacheKey(normalizedPath, false, null)];
      if (generic != null && generic.expiresAtSec > nowSec + 60) {
        return generic.url;
      }
    }
    return null;
  }

  /// Resolves a private chat media path to a short-lived HMAC-signed URL via
  /// authenticated `GET /api/chat_media_file.php?sign=1&path=...`, caching and
  /// deduplicating concurrent requests cleanly.
  static Future<String> resolveSignedMediaUrl(
    String? rawUrl,
    String baseUrlApi, {
    bool download = false,
    String? fileName,
    Future<Map<String, dynamic>?> Function(String signEndpointUrl)? fetcher,
  }) async {
    final cleaned = (rawUrl ?? '').trim();
    if (cleaned.isEmpty) return '';
    if (cleaned.startsWith('http://') || cleaned.startsWith('https://')) {
      return cleaned;
    }

    final cached = getCachedSignedUrl(
      cleaned,
      download: download,
      fileName: fileName,
    );
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    final normalizedApi = _normalizeApiBase(baseUrlApi);
    final normalizedPath = _normalizeMediaPath(cleaned);
    final key = _cacheKey(normalizedPath, download, fileName);

    final inFlight = _inFlightSignRequests[key];
    if (inFlight != null) {
      return inFlight;
    }

    final query = <String, String>{
      'sign': '1',
      'path': normalizedPath,
      if (download) 'download': '1',
      if (fileName != null && fileName.trim().isNotEmpty) 'name': fileName.trim(),
    };
    final signUri = Uri.parse('$normalizedApi/chat_media_file.php')
        .replace(queryParameters: query)
        .toString();

    final future = () async {
      try {
        Map<String, dynamic>? payload;
        if (fetcher != null) {
          payload = await fetcher(signUri);
        } else {
          final res = await Api()
              .sendRequest
              .get(signUri)
              .timeout(const Duration(seconds: 10));
          dynamic raw = res.data;
          if (raw is String) {
            try {
              raw = jsonDecode(raw);
            } catch (_) {}
          }
          if (raw is Map) {
            payload = Map<String, dynamic>.from(raw);
          }
        }
        final signedRel = (payload?['signed_url'] ?? '').toString().trim();
        if (signedRel.isNotEmpty) {
          final fullSignedUrl = signedRel.startsWith('http://') ||
                  signedRel.startsWith('https://')
              ? signedRel
              : '$normalizedApi/${signedRel.startsWith('/') ? signedRel.substring(1) : signedRel}';
          final exp = int.tryParse((payload?['expires_at'] ?? '').toString());
          cacheSignedUrl(
            normalizedPath,
            fullSignedUrl,
            download: download,
            fileName: fileName,
            expiresAtEpochSec: exp,
          );
          return fullSignedUrl;
        }
      } catch (_) {
        // Fall through to deterministic endpoint URL if offline or in widget tests.
      }
      return resolveMediaUrl(
        cleaned,
        baseUrlApi,
        download: download,
        fileName: fileName,
      );
    }();

    _inFlightSignRequests[key] = future;
    try {
      return await future;
    } finally {
      _inFlightSignRequests.remove(key);
    }
  }

  /// Resolves a stored chat media URL (relative path or full HTTP URL) to a
  /// CORS-safe endpoint URL on the configured API host.
  static String resolveMediaUrl(
    String? rawUrl,
    String baseUrlApi, {
    bool download = false,
    String? fileName,
  }) {
    final cleaned = (rawUrl ?? '').trim();
    if (cleaned.isEmpty) return '';
    if (cleaned.startsWith('http://') || cleaned.startsWith('https://')) {
      return cleaned;
    }
    final normalizedApi = _normalizeApiBase(baseUrlApi);
    final normalizedPath = _normalizeMediaPath(cleaned);
    final query = <String, String>{'path': normalizedPath};
    if (download) {
      query['download'] = '1';
    }
    if (fileName != null && fileName.trim().isNotEmpty) {
      query['name'] = fileName.trim();
    }
    final uri = Uri.parse('$normalizedApi/chat_media_file.php')
        .replace(queryParameters: query);
    return uri.toString();
  }

  /// Generates a clean human-readable preview string for chat room `lastMessage`
  /// and push notification bodies.
  static String previewText({
    required String messageType,
    String? caption,
    String? fileName,
    int? durationMs,
  }) {
    final normalized = ChatMessageType.normalize(messageType);
    final trimmedCaption = (caption ?? '').trim();
    switch (normalized) {
      case ChatMessageType.image:
        return trimmedCaption.isNotEmpty ? '📷 $trimmedCaption' : '📷 Photo';
      case ChatMessageType.audio:
        if (durationMs != null && durationMs > 0) {
          return '🎤 Voice message (${formatDuration(durationMs)})';
        }
        return '🎤 Voice message';
      case ChatMessageType.file:
        final label = (fileName ?? '').trim();
        return label.isNotEmpty ? '📎 $label' : '📎 Attachment';
      case ChatMessageType.call:
        return trimmedCaption.isNotEmpty ? trimmedCaption : '📞 Call';
      default:
        return trimmedCaption;
    }
  }

  /// Formats a call duration in seconds as `MM:SS` or `HH:MM:SS`.
  static String formatCallDuration(int? seconds) {
    if (seconds == null || seconds <= 0) return '';
    final hrs = seconds ~/ 3600;
    final mins = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    final mm = mins.toString().padLeft(2, '0');
    final ss = secs.toString().padLeft(2, '0');
    if (hrs > 0) {
      return '${hrs.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  /// Builds a concise, human-readable call log summary for chat bubbles and
  /// chat-list previews (e.g. `📞 Voice call · 02:15`, `📹 Missed video call`).
  static String callPreviewText({
    required String callType,
    required String callStatus,
    int? durationSec,
  }) {
    final isVideo = callType.trim().toLowerCase() == 'video';
    final status = callStatus.trim().toLowerCase();
    final isMissed = status == 'missed' || status == 'declined' || status == 'cancelled';
    if (isMissed) {
      return isVideo ? '📹 Missed video call' : '📞 Missed voice call';
    }
    final dur = formatCallDuration(durationSec);
    if (dur.isNotEmpty) {
      return isVideo ? '📹 Video call · $dur' : '📞 Voice call · $dur';
    }
    return isVideo ? '📹 Video call' : '📞 Voice call';
  }

  static String formatFileSize(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String formatDuration(int? durationMs) {
    if (durationMs == null || durationMs <= 0) return '0:00';
    final totalSeconds = (durationMs / 1000).round();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

class _SignedMediaEntry {
  final String url;
  final int expiresAtSec;
  const _SignedMediaEntry({required this.url, required this.expiresAtSec});
}

/// Represents a local in-flight or failed chat media upload shown optimistically
/// in the conversation with upload progress and retry/cancel controls.
class PendingChatMedia {
  final String localId;
  final String receiverId;
  final String? receiverName;
  final String? receiverPic;
  final String mediaType;
  final Uint8List bytes;
  final String fileName;
  final String mimeType;
  final int? durationMs;
  final String caption;
  final DateTime createdAt;
  double progress;
  bool isFailed;
  String? errorMessage;

  PendingChatMedia({
    required this.localId,
    required this.receiverId,
    this.receiverName,
    this.receiverPic,
    required this.mediaType,
    required this.bytes,
    required this.fileName,
    required this.mimeType,
    this.durationMs,
    this.caption = '',
    DateTime? createdAt,
    this.progress = 0.0,
    this.isFailed = false,
    this.errorMessage,
  }) : createdAt = createdAt ?? DateTime.now();
}
