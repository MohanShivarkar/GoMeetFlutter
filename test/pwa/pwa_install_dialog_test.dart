import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dating/core/app_download_helper.dart';
import 'package:dating/features/shell/widgets/offline_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('web/manifest.json PWA installability', () {
    test('defines id, scope, start_url, standalone display, and maskable icons', () {
      final raw = File('web/manifest.json').readAsStringSync();
      final json = jsonDecode(raw) as Map<String, dynamic>;

      expect(json['id'], '/app/');
      expect(json['start_url'], '.');
      expect(json['scope'], '.');
      expect(json['display'], 'standalone');
      final icons = json['icons'] as List<dynamic>;
      expect(icons.length, greaterThanOrEqualTo(4));
      expect(
        icons.any((i) => (i as Map<String, dynamic>)['purpose'] == 'maskable'),
        isTrue,
      );
    });
  });

  group('AppDownloadHelper.showInstallDialog', () {
    testWidgets('shows installed confirmation when running standalone', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => AppDownloadHelper.showInstallDialog(
                  context,
                  isStandaloneOverride: true,
                ),
                child: const Text('Open Install'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Install'));
      await tester.pumpAndSettle();

      expect(find.text('LoveCloud Installed'), findsOneWidget);
      expect(find.textContaining('already using the installed LoveCloud app'), findsOneWidget);
      expect(find.text('Install Web App Now'), findsNothing);
    });

    testWidgets('shows one-tap install button on Android when prompt is available', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => AppDownloadHelper.showInstallDialog(
                  context,
                  isStandaloneOverride: false,
                  canPromptOverride: true,
                  platformOverride: 'android',
                ),
                child: const Text('Open Install'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Install'));
      await tester.pumpAndSettle();

      expect(find.text('Install LoveCloud App'), findsOneWidget);
      expect(find.text('Install Web App Now'), findsOneWidget);
    });

    testWidgets('hides one-tap button and shows Safari steps on iOS', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => AppDownloadHelper.showInstallDialog(
                  context,
                  isStandaloneOverride: false,
                  canPromptOverride: false,
                  platformOverride: 'ios',
                ),
                child: const Text('Open Install'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Install'));
      await tester.pumpAndSettle();

      expect(find.text('iPhone / iPad (Safari)'), findsOneWidget);
      expect(find.textContaining('Add to Home Screen'), findsOneWidget);
      expect(find.text('Install Web App Now'), findsNothing);
    });
  });

  group('OfflineBanner recovery strip', () {
    testWidgets('shows Back online briefly when reconnecting and auto-hides', (tester) async {
      final controller = StreamController<ConnectivityResult>();
      addTearDown(controller.close);

      await tester.pumpWidget(
        MaterialApp(
          home: OfflineBanner(
            connectivityStream: controller.stream,
            child: const Scaffold(body: Text('App Content')),
          ),
        ),
      );

      controller.add(ConnectivityResult.none);
      await tester.pump();
      expect(find.textContaining('offline'), findsOneWidget);

      controller.add(ConnectivityResult.wifi);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Back online'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Back online'), findsNothing);
    });
  });
}
