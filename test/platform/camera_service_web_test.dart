import 'package:cross_file/cross_file.dart';
import 'package:dating/platform/camera/camera_service_web.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

void main() {
  group('CameraServiceWeb', () {
    test('CameraServiceWeb can be instantiated', () {
      final sut = CameraServiceWeb();
      expect(sut, isNotNull);
    });

    test('XFile from known path has correct path property', () {
      const fakePath = 'blob:https://gomeet.app/abc-123';
      final file = XFile(fakePath);
      expect(file.path, equals(fakePath));
    });

    test('XFile mimeType from image picker is accessible', () {
      final file = XFile(
        'blob:https://gomeet.app/abc-123',
        mimeType: 'image/jpeg',
      );
      expect(file.mimeType, equals('image/jpeg'));
    });

    test('pickImageFromGallery delegates to ImageSource.gallery', () async {
      ImageSource? usedSource;
      final fake = XFile('blob:https://lovecloud24.com/gallery-1', mimeType: 'image/png');
      final sut = CameraServiceWeb(
        pickImageOverride: ({
          required ImageSource source,
          double? maxWidth,
          double? maxHeight,
          int? imageQuality,
          CameraDevice preferredCameraDevice = CameraDevice.rear,
        }) async {
          usedSource = source;
          expect(maxWidth, 1600);
          expect(imageQuality, 85);
          return fake;
        },
      );

      final result = await sut.pickImageFromGallery();
      expect(usedSource, ImageSource.gallery);
      expect(result?.path, fake.path);
    });

    test('capturePhoto delegates to ImageSource.camera with front camera', () async {
      ImageSource? usedSource;
      CameraDevice? usedDevice;
      final fake = XFile('blob:https://lovecloud24.com/cam-1', mimeType: 'image/jpeg');
      final sut = CameraServiceWeb(
        pickImageOverride: ({
          required ImageSource source,
          double? maxWidth,
          double? maxHeight,
          int? imageQuality,
          CameraDevice preferredCameraDevice = CameraDevice.rear,
        }) async {
          usedSource = source;
          usedDevice = preferredCameraDevice;
          return fake;
        },
      );

      final result = await sut.capturePhoto();
      expect(usedSource, ImageSource.camera);
      expect(usedDevice, CameraDevice.front);
      expect(result?.path, fake.path);
    });

    test('returns null gracefully when picker throws permission error', () async {
      final sut = CameraServiceWeb(
        pickImageOverride: ({
          required ImageSource source,
          double? maxWidth,
          double? maxHeight,
          int? imageQuality,
          CameraDevice preferredCameraDevice = CameraDevice.rear,
        }) async {
          throw StateError('NotAllowedError');
        },
      );

      expect(await sut.capturePhoto(), isNull);
      expect(await sut.pickImageFromGallery(), isNull);
    });

    test('openCameraStream returns stream when supported and null on VM stub', () async {
      final stubbed = CameraServiceWeb();
      expect(await stubbed.openCameraStream(), isNull);

      final fakeStream = Object();
      final withStream = CameraServiceWeb(openStreamOverride: () async => fakeStream);
      expect(await withStream.openCameraStream(), same(fakeStream));
    });
  });
}
