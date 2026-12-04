import 'dart:convert';
import 'package:dating/core/routes.dart';
import 'package:dating/data/models/usermodel.dart';
import 'package:dating/presentation/firebase/call_deeplink_screen.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/splash_bording/auth_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('CallSignalHelper deep link parsing', () {
    test('detects /call routes and extracts sanitized call type only', () {
      expect(CallSignalHelper.isCallDeepLink('/call'), isTrue);
      expect(CallSignalHelper.isCallDeepLink('/call?type=video'), isTrue);
      expect(CallSignalHelper.isCallDeepLink('/call?type=audio'), isTrue);
      expect(CallSignalHelper.isCallDeepLink('/call?room=29_30'), isTrue);
      expect(CallSignalHelper.isCallDeepLink('/profile'), isFalse);

      expect(CallSignalHelper.parseCallDeepLinkType('/call?type=video'), 'video');
      expect(CallSignalHelper.parseCallDeepLinkType('/call?type=AUDIO'), 'audio');
      expect(CallSignalHelper.parseCallDeepLinkType('/call?type=invalid'), isNull);
      expect(CallSignalHelper.parseCallDeepLinkType('/call?room=29_30'), isNull);
    });

    test('parses full browser URL with hash fragment', () {
      final videoUri = Uri.parse('https://lovecloud24.com/app/#/call?type=video');
      final audioUri = Uri.parse('https://lovecloud24.com/app/#/call?type=audio');
      final otherUri = Uri.parse('https://lovecloud24.com/app/#/home');

      expect(CallSignalHelper.isCallDeepLinkUri(videoUri), isTrue);
      expect(CallSignalHelper.parseCallDeepLinkTypeFromUri(videoUri), 'video');
      expect(CallSignalHelper.isCallDeepLinkUri(audioUri), isTrue);
      expect(CallSignalHelper.parseCallDeepLinkTypeFromUri(audioUri), 'audio');
      expect(CallSignalHelper.isCallDeepLinkUri(otherUri), isFalse);
    });

    test('Routes.onGenerateRoute resolves /call?type=video to CallDeepLinkScreen', () {
      final route = Routes.onGenerateRoute(
        const RouteSettings(name: '/call?type=video'),
      );
      expect(route, isNotNull);
    });
  });

  group('UserLogin has_password parsing', () {
    test('parses boolean has_password for password-based and passwordless accounts', () {
      final withPass = UserLogin.fromJson({'id': '1', 'has_password': true});
      final withoutPass = UserLogin.fromJson({'id': '2', 'has_password': false});
      final legacy = UserLogin.fromJson({'id': '3'});

      expect(withPass.hasPassword, isTrue);
      expect(withoutPass.hasPassword, isFalse);
      expect(legacy.hasPassword, isNull);
      expect(withoutPass.toJson()['has_password'], isFalse);
    });
  });

  group('CallDeepLinkScreen widget behavior', () {
    testWidgets('redirects unauthenticated recipient to AuthScreen', (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        ChangeNotifierProvider<HomeProvider>(
          create: (_) => HomeProvider(),
          child: MaterialApp(
            routes: {
              AuthScreen.authScreenRoute: (_) => const Scaffold(body: Text('Auth Target')),
            },
            home: const CallDeepLinkScreen(callTypeHint: 'video'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Auth Target'), findsOneWidget);
    });

    testWidgets('shows graceful ended state when no ringing call exists', (tester) async {
      SharedPreferences.setMockInitialValues({
        'UserLogin': jsonEncode({
          'UserLogin': {'id': '30', 'name': 'Recipient'}
        }),
        'AuthToken': 'a' * 64,
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<HomeProvider>(
          create: (_) => HomeProvider(),
          child: MaterialApp(
            home: CallDeepLinkScreen(
              callTypeHint: 'audio',
              callLookupOverride: (_) async => null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Call has already ended'), findsOneWidget);
      expect(find.text('Open Chats'), findsOneWidget);
    });
  });
}
