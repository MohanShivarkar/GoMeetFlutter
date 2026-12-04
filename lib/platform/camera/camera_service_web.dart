// Web camera service — delegates gallery & camera capture to the federated
// `image_picker` / `image_picker_for_web` plugin and live video preview to the
// browser's `getUserMedia` API via a conditional web helper.
//
// This file remains Dart-VM-test-safe because `dart:html` is isolated inside
// `camera_stream_web.dart` behind `if (dart.library.html)`.

import 'package:cross_file/cross_file.dart';
import 'package:image_picker/image_picker.dart';
import 'camera_stream_stub.dart'
    if (dart.library.html) 'camera_stream_web.dart' as web_stream;

typedef PickImageFn = Future<XFile?> Function({
  required ImageSource source,
  double? maxWidth,
  double? maxHeight,
  int? imageQuality,
  CameraDevice preferredCameraDevice,
});

typedef OpenStreamFn = Future<dynamic> Function();

class CameraServiceWeb {
  CameraServiceWeb({
    ImagePicker? picker,
    PickImageFn? pickImageOverride,
    OpenStreamFn? openStreamOverride,
  })  : _picker = picker ?? ImagePicker(),
        _pickImageOverride = pickImageOverride,
        _openStreamOverride = openStreamOverride;

  final ImagePicker _picker;
  final PickImageFn? _pickImageOverride;
  final OpenStreamFn? _openStreamOverride;

  Future<XFile?> _pick(ImageSource source, CameraDevice device) async {
    try {
      if (_pickImageOverride != null) {
        return await _pickImageOverride(
          source: source,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 85,
          preferredCameraDevice: device,
        );
      }
      return await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        preferredCameraDevice: device,
      );
    } catch (_) {
      return null;
    }
  }

  /// Opens the browser file picker for image selection via `image_picker_for_web`.
  /// Returns `null` if the user cancels or picking fails.
  Future<XFile?> pickImageFromGallery() =>
      _pick(ImageSource.gallery, CameraDevice.rear);

  /// Captures a photo using the browser camera (`capture="user"` on mobile web,
  /// graceful file picker fallback on desktop browsers).
  /// Returns `null` if the user cancels or camera access is denied.
  Future<XFile?> capturePhoto() =>
      _pick(ImageSource.camera, CameraDevice.front);

  /// Opens a live user-facing browser video MediaStream via `getUserMedia`.
  /// Returns `null` if unsupported, insecure context, or camera permission is denied.
  Future<dynamic> openCameraStream() async {
    if (_openStreamOverride != null) {
      return await _openStreamOverride();
    }
    return await web_stream.openBrowserCameraStream();
  }
}
