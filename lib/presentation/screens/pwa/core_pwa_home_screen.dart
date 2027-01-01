import 'dart:convert';

import 'package:dating/data/localdatabase.dart';
import 'package:dating/presentation/firebase/auth_firebase.dart';
import 'package:dating/presentation/firebase/call_deeplink_screen.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:dating/presentation/screens/BottomNavBar/home_screen.dart';
import 'package:dating/presentation/screens/splash_bording/auth_screen.dart';
import 'package:dating/presentation/screens/splash_bording/onbording_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';

class CorePwaHomeScreen extends StatefulWidget {
  const CorePwaHomeScreen({super.key});

  static const String routeName = "/corePwaHome";

  @override
  State<CorePwaHomeScreen> createState() => _CorePwaHomeScreenState();
}

class _CorePwaHomeScreenState extends State<CorePwaHomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _redirect();
    });
  }

  Future<Map<String, dynamic>?> _loadSession() async {
    try {
      final raw = await Preferences.fetchUserDetails();
      if (raw.isEmpty) {
        return null;
      }

      // Require a Bearer auth token so legacy token-less sessions cleanly
      // re-authenticate once rather than hitting 401 on protected endpoints.
      final token = await Preferences.getAuthToken();
      if (token == null || token.isEmpty) {
        await Preferences.clear();
        return null;
      }

      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        if (Preferences.hasValidUserId(map)) {
          return map;
        }
      }
    } catch (_) {
      await Preferences.clear();
    }

    return null;
  }

  Future<void> _redirect() async {
    final session = await _loadSession();
    if (!mounted) {
      return;
    }

    if (session != null) {
      final userLogin = session['UserLogin'];
      final uid = (userLogin is Map && userLogin['id'] != null)
          ? userLogin['id'].toString().trim()
          : (session['id'] ?? '').toString().trim();
      if (uid.isNotEmpty) {
        try {
          await FirebaseAuthService.ensureFirebaseCustomAuth(uid)
              .timeout(const Duration(seconds: 5));
        } catch (_) {}
        if (!mounted) {
          return;
        }
      }

      final currentUri = Uri.base;
      if (CallSignalHelper.isCallDeepLinkUri(currentUri)) {
        final typeHint = CallSignalHelper.parseCallDeepLinkTypeFromUri(currentUri);
        final targetRoute = typeHint != null
            ? '${CallDeepLinkScreen.callRoute}?type=$typeHint'
            : CallDeepLinkScreen.callRoute;
        Navigator.pushNamedAndRemoveUntil(
          context,
          targetRoute,
          (route) => false,
        );
        return;
      }
      Navigator.pushNamedAndRemoveUntil(
        context,
        HomeScreen.homeScrennRoute,
        (route) => false,
      );
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final uri = Uri.base;
    final bool forceReset = uri.queryParameters.containsKey('reset') || uri.queryParameters.containsKey('v');
    if (forceReset) {
      await prefs.remove("Onbording");
    }

    final bool onBording = prefs.getBool("Onbording") ?? true;
    if (!mounted) return;

    Navigator.pushNamedAndRemoveUntil(
      context,
      onBording ? OnBoardingScreen.onBoardingScreenRoute : AuthScreen.authScreenRoute,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: const Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text(
                  "Loading your home experience...",
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
