import 'dart:typed_data';
import 'package:dating/core/ui.dart';
import 'package:dating/presentation/widgets/main_button.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Mandatory live-camera selfie capture step (mobile / VM test implementation).
/// Gallery uploads are intentionally disabled — only live front camera capture is allowed.
class LiveSelfieCameraView extends StatefulWidget {
  final Uint8List? capturedBytes;
  final void Function(XFile file, Uint8List bytes) onCaptured;
  final VoidCallback onRetake;
  final VoidCallback onCreateAccount;
  final bool isSubmitting;

  const LiveSelfieCameraView({
    super.key,
    required this.capturedBytes,
    required this.onCaptured,
    required this.onRetake,
    required this.onCreateAccount,
    this.isSubmitting = false,
  });

  @override
  State<LiveSelfieCameraView> createState() => _LiveSelfieCameraViewState();
}

class _LiveSelfieCameraViewState extends State<LiveSelfieCameraView> {
  final ImagePicker _picker = ImagePicker();
  String? _errorText;
  bool _isOpening = false;

  Future<void> _openMobileCamera() async {
    if (_isOpening) return;
    setState(() {
      _isOpening = true;
      _errorText = null;
    });
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 85,
      );
      if (!mounted) return;
      if (file == null) {
        setState(() => _isOpening = false);
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _isOpening = false);
      widget.onCaptured(file, bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isOpening = false;
        _errorText = 'Unable to access camera. Please grant camera permission and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasSelfie = widget.capturedBytes != null && widget.capturedBytes!.isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Take a Live Selfie",
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            "Your account will only be created after you open your camera and click a live selfie. Gallery uploads are not allowed for this step.",
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          Center(
            child: Container(
              width: 280,
              height: 340,
              decoration: BoxDecoration(
                color: theme.cardColor,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: hasSelfie ? const Color(0xFF00A884) : AppColors.appColor.withOpacity(0.5),
                  width: 2,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: hasSelfie
                  ? Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.memory(
                          widget.capturedBytes!,
                          fit: BoxFit.cover,
                        ),
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF00A884),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.verified_user, color: Colors.white, size: 15),
                                SizedBox(width: 5),
                                Text(
                                  "Live Selfie Captured",
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: AppColors.appColor.withOpacity(0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.camera_alt_rounded,
                            size: 40,
                            color: AppColors.appColor,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Text(
                            "Position your face clearly in good lighting and click a live selfie.",
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.withOpacity(0.35)),
              ),
              child: Text(
                _errorText!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (!hasSelfie)
            SizedBox(
              width: double.infinity,
              child: MainButton(
                title: _isOpening ? "Opening Camera..." : "Open Camera",
                bgColor: AppColors.appColor,
                onTap: _openMobileCamera,
              ),
            )
          else ...[
            SizedBox(
              width: double.infinity,
              child: MainButton(
                title: widget.isSubmitting ? "Creating Account..." : "Create Account",
                bgColor: AppColors.appColor,
                onTap: widget.isSubmitting ? () {} : widget.onCreateAccount,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: widget.isSubmitting
                    ? null
                    : () {
                        widget.onRetake();
                        _openMobileCamera();
                      },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text("Retake Selfie"),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
