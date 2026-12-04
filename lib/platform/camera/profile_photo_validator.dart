import 'dart:typed_data';

/// Client-side photo validation matching `admin_panel/inc/ProfileMedia.php`.
class ProfilePhotoValidator {
  static const int maxBytes = 5 * 1024 * 1024; // 5 MB
  static const int maxPhotos = 6;

  /// Detects a supported image format (`jpg`, `png`, `webp`, `gif`) from raw
  /// magic bytes, returning `null` if the payload is not a supported image.
  static String? detectExtension(Uint8List bytes) {
    if (bytes.length < 12) return null;
    // JPEG: FF D8 FF
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'jpg';
    }
    // PNG: 89 50 4E 47 0D 0A 1A 0A
    if (bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'png';
    }
    // GIF: GIF87a or GIF89a
    if (bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38 &&
        (bytes[4] == 0x37 || bytes[4] == 0x39) &&
        bytes[5] == 0x61) {
      return 'gif';
    }
    // WebP: RIFF....WEBP
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }
    return null;
  }

  /// Validates [bytes] and returns a user-friendly error message, or `null`
  /// when valid.
  static String? validateBytes(Uint8List bytes) {
    if (bytes.isEmpty) {
      return 'The selected photo is empty. Please choose another photo.';
    }
    if (bytes.length > maxBytes) {
      return 'Each photo must be 5 MB or smaller.';
    }
    if (detectExtension(bytes) == null) {
      return 'Unsupported image format. Please use JPEG, PNG, WebP, or GIF.';
    }
    return null;
  }

  /// Builds a clean upload filename with a valid image extension so web blob
  /// URLs (which have no `.jpg` suffix) still upload with a proper name.
  static String safeUploadFilename(String? originalName, Uint8List bytes, int index) {
    final ext = detectExtension(bytes) ?? 'jpg';
    final cleaned = (originalName ?? '').trim();
    if (cleaned.isNotEmpty &&
        !cleaned.contains('/') &&
        !cleaned.contains('\\') &&
        cleaned.contains('.')) {
      return cleaned;
    }
    return 'photo_${index + 1}.$ext';
  }
}
