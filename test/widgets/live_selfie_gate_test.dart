import 'dart:convert';
import 'package:dating/core/ui.dart';
import 'package:dating/presentation/widgets/live_selfie_camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Minimal valid 1x1 transparent PNG
final _samplePng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  testWidgets(
    'LiveSelfieCameraView blocks Create Account until a live selfie is captured (no gallery option)',
    (tester) async {
      bool createCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: Themes.defaultTheme,
          home: Scaffold(
            body: LiveSelfieCameraView(
              capturedBytes: null,
              onCaptured: (_, __) {},
              onRetake: () {},
              onCreateAccount: () => createCalled = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Take a Live Selfie'), findsOneWidget);
      expect(find.text('Open Camera'), findsOneWidget);
      expect(find.text('Create Account'), findsNothing);
      expect(find.textContaining('Gallery'), findsOneWidget); // explains gallery is not allowed
      expect(createCalled, isFalse);
    },
  );

  testWidgets(
    'LiveSelfieCameraView shows captured preview, Retake Selfie, and triggers Create Account in dark mode',
    (tester) async {
      bool createCalled = false;
      bool retakeCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: Themes.darkTheme,
          home: Scaffold(
            body: LiveSelfieCameraView(
              capturedBytes: _samplePng,
              onCaptured: (_, __) {},
              onRetake: () => retakeCalled = true,
              onCreateAccount: () => createCalled = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Live Selfie Captured'), findsOneWidget);
      expect(find.text('Create Account'), findsOneWidget);
      expect(find.text('Retake Selfie'), findsOneWidget);

      await tester.tap(find.text('Create Account'));
      await tester.pump();
      expect(createCalled, isTrue);
      expect(retakeCalled, isFalse);
    },
  );
}
