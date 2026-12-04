import 'dart:typed_data';

import 'package:dating/Logic/cubits/editProfile_cubit/editprofile_cubit.dart';
import 'package:dating/platform/camera/profile_photo_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final validPng = Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  ]);
  final validJpeg = Uint8List.fromList([
    0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46,
    0x49, 0x46, 0x00, 0x01,
  ]);
  final validGif = Uint8List.fromList([
    0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00,
    0x01, 0x00, 0x00, 0x00,
  ]);
  final validWebp = Uint8List.fromList([
    0x52, 0x49, 0x46, 0x46, 0x24, 0x00, 0x00, 0x00,
    0x57, 0x45, 0x42, 0x50,
  ]);

  group('ProfilePhotoValidator', () {
    test('accepts valid JPEG, PNG, GIF, and WebP magic headers', () {
      expect(ProfilePhotoValidator.detectExtension(validJpeg), 'jpg');
      expect(ProfilePhotoValidator.detectExtension(validPng), 'png');
      expect(ProfilePhotoValidator.detectExtension(validGif), 'gif');
      expect(ProfilePhotoValidator.detectExtension(validWebp), 'webp');

      expect(ProfilePhotoValidator.validateBytes(validJpeg), isNull);
      expect(ProfilePhotoValidator.validateBytes(validPng), isNull);
      expect(ProfilePhotoValidator.validateBytes(validGif), isNull);
      expect(ProfilePhotoValidator.validateBytes(validWebp), isNull);
    });

    test('rejects empty bytes, non-image payloads, and oversized images', () {
      expect(ProfilePhotoValidator.validateBytes(Uint8List(0)), isNotNull);

      final fakePhp = Uint8List.fromList('<?php echo "hack"; ?>'.codeUnits);
      expect(ProfilePhotoValidator.detectExtension(fakePhp), isNull);
      expect(ProfilePhotoValidator.validateBytes(fakePhp), isNotNull);

      final oversized = Uint8List(ProfilePhotoValidator.maxBytes + 1);
      oversized.setRange(0, validPng.length, validPng);
      expect(ProfilePhotoValidator.validateBytes(oversized), contains('5 MB'));
    });

    test('safeUploadFilename handles web blob names cleanly', () {
      expect(
        ProfilePhotoValidator.safeUploadFilename('avatar.png', validPng, 0),
        'avatar.png',
      );
      expect(
        ProfilePhotoValidator.safeUploadFilename('', validPng, 0),
        'photo_1.png',
      );
      expect(
        ProfilePhotoValidator.safeUploadFilename('blob:https://app/1234', validJpeg, 1),
        'photo_2.jpg',
      );
    });
  });

  group('EditProfileCubit helpers', () {
    test('normalizeCountryCode prevents duplicate plus prefixes', () {
      expect(EditProfileCubit.normalizeCountryCode('91'), '+91');
      expect(EditProfileCubit.normalizeCountryCode('+1'), '+1');
      expect(EditProfileCubit.normalizeCountryCode('++91'), '+91');
      expect(EditProfileCubit.normalizeCountryCode('  '), '');
    });
  });
}
