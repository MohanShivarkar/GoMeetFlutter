import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/data/localdatabase.dart';
import 'package:dating/presentation/firebase/auth_firebase.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:dating/presentation/firebase/pickup_callpage.dart';
import 'package:dating/presentation/screens/BottomNavBar/bottombar.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/splash_bording/auth_screen.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';

/// Resolves the `/call` deep link (e.g. from WhatsApp offline call alerts).
///
/// Security: The public URL contains no user IDs, room IDs, or call tokens.
/// Instead, this screen verifies the recipient's own authenticated session and
/// reads their Firestore `user_calls/{myUid}` signaling document to route them
/// into [PickUpCall] if a fresh ringing call is active, or gracefully into
/// Chats / Home if the call has already ended.
class CallDeepLinkScreen extends StatefulWidget {
  static const String callRoute = '/call';

  final String? callTypeHint;

  /// Optional test seam for resolving the active call payload without live Firestore.
  final Future<Map<String, dynamic>?> Function(String myUid)? callLookupOverride;

  const CallDeepLinkScreen({
    super.key,
    this.callTypeHint,
    this.callLookupOverride,
  });

  @override
  State<CallDeepLinkScreen> createState() => _CallDeepLinkScreenState();
}

class _CallDeepLinkScreenState extends State<CallDeepLinkScreen> {
  static const int _deepLinkMaxAgeSeconds = 120;

  bool _loading = true;
  String _statusTitle = 'Connecting to your call...';
  String _statusSubtitle = 'Checking for an active incoming call.';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _resolveIncomingCall();
    });
  }

  Future<String?> _authenticatedUid() async {
    try {
      final token = await Preferences.getAuthToken();
      if (token == null || token.isEmpty) return null;
      final raw = await Preferences.fetchUserDetails();
      if (raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        if (Preferences.hasValidUserId(map)) {
          final userLogin = map['UserLogin'];
          if (userLogin is Map && userLogin['id'] != null) {
            return userLogin['id'].toString().trim();
          }
          if (map['id'] != null) {
            return map['id'].toString().trim();
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<Map<String, dynamic>?> _fetchActiveCall(String myUid) async {
    if (widget.callLookupOverride != null) {
      return widget.callLookupOverride!(myUid);
    }
    if (Firebase.apps.isEmpty) return null;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('user_calls')
          .doc(myUid)
          .get()
          .timeout(const Duration(seconds: 5));
      return snap.data();
    } catch (_) {
      return null;
    }
  }

  Future<void> _resolveIncomingCall() async {
    final myUid = await _authenticatedUid();
    if (!mounted) return;

    if (myUid == null || myUid.isEmpty) {
      try {
        Fluttertoast.showToast(msg: 'Please sign in to answer your call.');
      } catch (_) {}
      Navigator.pushNamedAndRemoveUntil(
        context,
        AuthScreen.authScreenRoute,
        (route) => false,
      );
      return;
    }

    if (widget.callLookupOverride == null) {
      await FirebaseAuthService.ensureFirebaseCustomAuth(myUid);
      if (!mounted) return;
    }

    final data = await _fetchActiveCall(myUid);
    if (!mounted) return;

    if (data != null &&
        CallSignalHelper.shouldAcceptIncomingCall(
          data: data,
          myUid: myUid,
          isAlreadyInCall: CallSignalHelper.isInActiveCall,
          maxAgeSeconds: _deepLinkMaxAgeSeconds,
        )) {
      CallSignalHelper.isInActiveCall = true;
      final channel = (data['channel'] ?? '').toString().trim();
      final callerId = (data['callerId'] ?? '').toString().trim();
      final callerName = (data['callerName'] ?? 'User').toString().trim();
      final callerPic = (data['callerPic'] ?? '').toString().trim();
      final callType = (data['callType'] ?? widget.callTypeHint ?? 'video')
          .toString()
          .trim()
          .toLowerCase();
      final isAudio = callType == 'audio';

      final userData = <String, dynamic>{
        'id': callerId,
        'name': callerName.isEmpty ? 'User' : callerName,
        'senderName': callerName.isEmpty ? 'User' : callerName,
        'propic': callerPic,
        'pro_pic': callerPic,
        if (isAudio) 'Audio': channel else 'vcId': channel,
      };

      // Place BottomBar underneath so rejecting/ending the call returns cleanly to the app.
      Navigator.pushNamedAndRemoveUntil(
        context,
        BottomBar.bottomBarRoute,
        (route) => false,
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PickUpCall(userData: userData, isAudio: isAudio),
        ),
      );
      return;
    }

    final callLabel = widget.callTypeHint == 'audio'
        ? 'audio call'
        : (widget.callTypeHint == 'video' ? 'video call' : 'call');
    setState(() {
      _loading = false;
      _statusTitle = 'Call has already ended';
      _statusSubtitle =
          'This $callLabel is no longer ringing. Open your chats to message or call back.';
    });
  }

  void _openApp({required int tabIndex}) {
    try {
      Provider.of<HomeProvider>(context, listen: false).setSelectPage(tabIndex);
    } catch (_) {}
    Navigator.pushNamedAndRemoveUntil(
      context,
      BottomBar.bottomBarRoute,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_loading) ...[
                    CircularProgressIndicator(color: AppColors.appColor),
                    const SizedBox(height: 20),
                  ] else ...[
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: AppColors.appColor.withOpacity(0.14),
                      child: Icon(
                        widget.callTypeHint == 'audio'
                            ? Icons.call_missed_rounded
                            : Icons.missed_video_call_rounded,
                        size: 36,
                        color: AppColors.appColor,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Text(
                    _statusTitle,
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _statusSubtitle,
                    style: Theme.of(context).textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  if (!_loading) ...[
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.appColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(30),
                          ),
                        ),
                        onPressed: () => _openApp(tabIndex: 3),
                        child: const Text('Open Chats'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => _openApp(tabIndex: 0),
                      child: const Text('Go to Home'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
