import 'package:dating/data/localdatabase.dart';
import 'package:dating/presentation/screens/BottomNavBar/home_screen.dart';
import 'package:dating/presentation/screens/pwa/core_pwa_home_screen.dart';
import 'package:dating/presentation/screens/splash_bording/auth_screen.dart';
import 'package:dating/presentation/screens/splash_bording/onbording_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('CorePwaHomeScreen startup routing smoke tests', () {
    testWidgets('routes returning unauthenticated user to AuthScreen', (tester) async {
      SharedPreferences.setMockInitialValues({'Onbording': false});

      await tester.pumpWidget(
        MaterialApp(
          home: const CorePwaHomeScreen(),
          routes: {
            AuthScreen.authScreenRoute: (_) => const Scaffold(body: Text('Auth Target')),
            OnBoardingScreen.onBoardingScreenRoute: (_) => const Scaffold(body: Text('Onboarding Target')),
            HomeScreen.homeScrennRoute: (_) => const Scaffold(body: Text('Home Target')),
          },
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Auth Target'), findsOneWidget);
    });

    testWidgets('clears corrupt stored session and routes to AuthScreen', (tester) async {
      SharedPreferences.setMockInitialValues({
        'Onbording': false,
        'UserLogin': '{corrupt-json',
        'isLogin': true,
      });

      await tester.pumpWidget(
        MaterialApp(
          home: const CorePwaHomeScreen(),
          routes: {
            AuthScreen.authScreenRoute: (_) => const Scaffold(body: Text('Auth Target')),
            OnBoardingScreen.onBoardingScreenRoute: (_) => const Scaffold(body: Text('Onboarding Target')),
            HomeScreen.homeScrennRoute: (_) => const Scaffold(body: Text('Home Target')),
          },
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Auth Target'), findsOneWidget);
      expect(await Preferences.hasValidSession(), isFalse);
    });

    testWidgets('clears legacy token-less session and routes to AuthScreen', (tester) async {
      SharedPreferences.setMockInitialValues({'Onbording': false});
      await Preferences.saveUserDetails({
        'UserLogin': {'id': '29', 'name': 'QA User', 'mobile': '2125550100'},
      });

      await tester.pumpWidget(
        MaterialApp(
          home: const CorePwaHomeScreen(),
          routes: {
            AuthScreen.authScreenRoute: (_) => const Scaffold(body: Text('Auth Target')),
            OnBoardingScreen.onBoardingScreenRoute: (_) => const Scaffold(body: Text('Onboarding Target')),
            HomeScreen.homeScrennRoute: (_) => const Scaffold(body: Text('Home Target')),
          },
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Auth Target'), findsOneWidget);
      expect(await Preferences.getAuthToken(), isNull);
    });

    testWidgets('routes user with valid stored session and Bearer token directly to HomeScreen', (tester) async {
      SharedPreferences.setMockInitialValues({'Onbording': false});
      await Preferences.saveUserDetails({
        'UserLogin': {'id': '29', 'name': 'QA User', 'mobile': '2125550100'},
        'auth_token': '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        'token_expires_at': '2030-01-01T00:00:00Z',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: const CorePwaHomeScreen(),
          routes: {
            AuthScreen.authScreenRoute: (_) => const Scaffold(body: Text('Auth Target')),
            OnBoardingScreen.onBoardingScreenRoute: (_) => const Scaffold(body: Text('Onboarding Target')),
            HomeScreen.homeScrennRoute: (_) => const Scaffold(body: Text('Home Target')),
          },
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Home Target'), findsOneWidget);
    });
  });
}
