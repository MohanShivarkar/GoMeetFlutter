// ignore_for_file: avoid_web_libraries_in_flutter, undefined_prefixed_name

import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';
import 'dart:ui_web' as ui_web;
import 'package:dating/core/ui.dart';
import 'package:dating/presentation/widgets/main_button.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

/// Mandatory live-camera selfie capture step for Flutter Web PWA.
/// Uses native browser getUserMedia (front camera) — gallery uploads are blocked.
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
  static int _viewSeq = 0;

  html.MediaStream? _stream;
  html.VideoElement? _videoEl;
  String? _viewType;
  bool _isOpening = false;
  bool _isCameraLive = false;
  bool _isCapturing = false;
  String? _errorText;

  @override
  void dispose() {
    _stopCamera();
    super.dispose();
  }

  void _stopCamera() {
    final stream = _stream;
    _stream = null;
    if (stream != null) {
      for (final track in stream.getTracks()) {
        try {
          track.stop();
        } catch (_) {}
      }
    }
    final video = _videoEl;
    _videoEl = null;
    if (video != null) {
      try {
        video.pause();
        video.srcObject = null;
      } catch (_) {}
    }
    _isCameraLive = false;
  }

  Future<html.MediaStream> _requestFrontCameraStream() async {
    final mediaDevices = html.window.navigator.mediaDevices;
    if (mediaDevices == null) {
      throw StateError('CAMERA_UNSUPPORTED');
    }

    final attempts = <Map<String, dynamic>>[
      {
        'video': {
          'facingMode': 'user',
          'width': {'ideal': 720},
          'height': {'ideal': 960},
        },
        'audio': false,
      },
      {
        'video': {'facingMode': 'user'},
        'audio': false,
      },
      {
        'video': true,
        'audio': false,
      },
    ];

    Object? lastErr;
    for (final constraints in attempts) {
      try {
        return await mediaDevices.getUserMedia(constraints);
      } catch (e) {
        lastErr = e;
        final errStr = e.toString().toLowerCase();
        if (errStr.contains('notallowed') ||
            errStr.contains('permission') ||
            errStr.contains('notfound') ||
            errStr.contains('devicesnotfound')) {
          rethrow;
        }
      }
    }
    throw lastErr ?? StateError('CAMERA_FAILED');
  }

  String _friendlyCameraError(Object err) {
    final raw = err.toString().toLowerCase();
    if (raw.contains('camera_unsupported')) {
      return 'Live camera is not supported in this browser or requires HTTPS. Please open LoveCloud in Chrome or Safari over HTTPS.';
    }
    if (raw.contains('notallowed') || raw.contains('permission')) {
      return 'Camera permission was denied. Please allow camera access in your browser settings and tap "Open Camera" again.';
    }
    if (raw.contains('notfound') || raw.contains('devicesnotfound')) {
      return 'No camera was found on this device. A working camera is required to take a live selfie.';
    }
    if (raw.contains('notreadable') || raw.contains('trackstart')) {
      return 'Your camera is currently being used by another app. Close the other app and try again.';
    }
    return 'Unable to open your camera right now. Please allow camera permission and try again.';
  }

  Future<void> _openCamera() async {
    if (_isOpening) return;
    _stopCamera();
    setState(() {
      _isOpening = true;
      _errorText = null;
      _isCameraLive = false;
    });

    try {
      final stream = await _requestFrontCameraStream();
      if (!mounted) {
        for (final t in stream.getTracks()) {
          t.stop();
        }
        return;
      }

      final video = html.VideoElement()
        ..autoplay = true
        ..muted = true
        ..srcObject = stream
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.objectFit = 'cover'
        ..style.transform = 'scaleX(-1)';
      video.setAttribute('playsinline', 'true');
      video.setAttribute('webkit-playsinline', 'true');

      final vt = 'lovecloud-live-selfie-${++_viewSeq}';
      ui_web.platformViewRegistry.registerViewFactory(vt, (int viewId) => video);

      _stream = stream;
      _videoEl = video;
      _viewType = vt;

      // Ensure playback begins cleanly across Chrome & iOS Safari
      try {
        await video.play();
      } catch (_) {}

      if (!mounted) {
        _stopCamera();
        return;
      }
      setState(() {
        _isOpening = false;
        _isCameraLive = true;
      });
    } catch (e) {
      _stopCamera();
      if (!mounted) return;
      setState(() {
        _isOpening = false;
        _isCameraLive = false;
        _errorText = _friendlyCameraError(e);
      });
    }
  }

  Future<void> _captureSelfie() async {
    if (_isCapturing || !_isCameraLive || _videoEl == null) return;
    setState(() {
      _isCapturing = true;
      _errorText = null;
    });

    try {
      final video = _videoEl!;
      // Wait briefly if video metadata dimensions haven't populated yet
      int tries = 0;
      while ((video.videoWidth == 0 || video.videoHeight == 0) && tries < 20) {
        await Future.delayed(const Duration(milliseconds: 100));
        tries++;
      }

      final srcW = video.videoWidth > 0 ? video.videoWidth : 640;
      final srcH = video.videoHeight > 0 ? video.videoHeight : 480;
      const maxDim = 720;
      final scale = (srcW > maxDim || srcH > maxDim)
          ? (maxDim / (srcW > srcH ? srcW : srcH))
          : 1.0;
      final outW = (srcW * scale).round().clamp(240, maxDim);
      final outH = (srcH * scale).round().clamp(240, maxDim);

      final canvas = html.CanvasElement(width: outW, height: outH);
      final ctx = canvas.context2D;
      // Match mirrored selfie preview so captured image looks natural to the user
      ctx.translate(outW, 0);
      ctx.scale(-1, 1);
      ctx.drawImageScaled(video, 0, 0, outW, outH);

      final dataUrl = canvas.toDataUrl('image/jpeg', 0.85);
      final commaIdx = dataUrl.indexOf(',');
      if (commaIdx < 0) {
        throw StateError('CAPTURE_FAILED');
      }
      final bytes = base64Decode(dataUrl.substring(commaIdx + 1));
      if (bytes.isEmpty) {
        throw StateError('CAPTURE_EMPTY');
      }

      final filename = 'live_selfie_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final xfile = XFile.fromData(
        bytes,
        name: filename,
        mimeType: 'image/jpeg',
      );

      _stopCamera();
      if (!mounted) return;
      setState(() {
        _isCapturing = false;
        _isCameraLive = false;
      });
      widget.onCaptured(xfile, bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCapturing = false;
        _errorText = 'Could not capture selfie frame. Please try clicking again.';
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
            "Your account will only be created after you open your camera and click a live selfie. Gallery uploads are disabled for this step.",
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          Center(
            child: Container(
              width: 280,
              height: 340,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: hasSelfie
                      ? const Color(0xFF00A884)
                      : (_isCameraLive ? AppColors.appColor : AppColors.appColor.withOpacity(0.45)),
                  width: 2.5,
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
                  : _isCameraLive && _viewType != null
                      ? Stack(
                          fit: StackFit.expand,
                          children: [
                            HtmlElementView(viewType: _viewType!),
                            // Subtle face alignment guide
                            IgnorePointer(
                              child: Center(
                                child: Container(
                                  width: 185,
                                  height: 235,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(110),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.75),
                                      width: 2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              top: 12,
                              left: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.6),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.fiber_manual_record, color: Colors.redAccent, size: 11),
                                    SizedBox(width: 5),
                                    Text(
                                      "LIVE CAMERA",
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        )
                      : Container(
                          color: theme.cardColor,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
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
                              Text(
                                "Live Camera Verification",
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                "Tap \"Open Camera\" below, center your face in the frame, and click a real-time selfie to finish creating your account.",
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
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
          if (hasSelfie) ...[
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
                        _openCamera();
                      },
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text("Retake Selfie"),
              ),
            ),
          ] else if (_isCameraLive) ...[
            SizedBox(
              width: double.infinity,
              child: MainButton(
                title: _isCapturing ? "Capturing..." : "Click Selfie",
                bgColor: AppColors.appColor,
                onTap: _isCapturing ? () {} : _captureSelfie,
              ),
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              child: MainButton(
                title: _isOpening ? "Opening Camera..." : "Open Camera",
                bgColor: AppColors.appColor,
                onTap: _isOpening ? () {} : _openCamera,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
