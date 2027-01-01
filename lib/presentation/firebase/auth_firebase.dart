// ignore_for_file: avoid_print

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/config.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

class FirebaseAuthService extends ChangeNotifier {
  FirebaseFirestore get _fireStore => FirebaseFirestore.instance;

  static Future<bool>? _inFlightSync;
  static String? _inFlightUid;

  /// Exchanges the authenticated PHP Bearer session for a Firebase Custom Token
  /// so Firestore requests carry `request.auth.uid == uid` (required for
  /// strict Firestore security rules). Deduplicates concurrent calls and skips
  /// cleanly when Firebase is not initialized (e.g. unit/widget tests).
  static Future<bool> ensureFirebaseCustomAuth(String uid) async {
    final cleanUid = uid.trim();
    if (cleanUid.isEmpty || Firebase.apps.isEmpty) return false;
    try {
      final current = FirebaseAuth.instance.currentUser;
      if (current != null && current.uid == cleanUid) return true;
    } catch (_) {
      return false;
    }
    if (_inFlightSync != null && _inFlightUid == cleanUid) {
      return _inFlightSync!;
    }
    _inFlightUid = cleanUid;
    final future = _performCustomAuthSync(cleanUid);
    _inFlightSync = future;
    try {
      return await future;
    } finally {
      if (_inFlightUid == cleanUid) {
        _inFlightSync = null;
        _inFlightUid = null;
      }
    }
  }

  static Future<bool> _performCustomAuthSync(String uid) async {
    try {
      final current = FirebaseAuth.instance.currentUser;
      if (current != null && current.uid == uid) return true;
      final res = await Api()
          .sendRequest
          .post('${Config.baseUrlApi}${Config.firebaseCustomTokenApi}')
          .timeout(const Duration(seconds: 5));
      dynamic data = res.data;
      if (data is String) {
        try {
          data = jsonDecode(data);
        } catch (_) {}
      }
      if (data is Map && data['Result']?.toString() == 'true') {
        final token = (data['custom_token'] ?? data['firebase_custom_token'])
                ?.toString() ??
            '';
        if (token.isNotEmpty) {
          await FirebaseAuth.instance
              .signInWithCustomToken(token)
              .timeout(const Duration(seconds: 5));
          return FirebaseAuth.instance.currentUser?.uid == uid;
        }
      }
    } catch (_) {
      // Staged rollout / offline: fail gracefully without blocking app navigation.
    }
    return false;
  }

  Future<bool> syncFirebaseCustomAuth(String uid) =>
      ensureFirebaseCustomAuth(uid);

  singInAndStoreData(
      {
        required String name,required String email, required String number, required String uid, required proPicPath
      }) async {
    await syncFirebaseCustomAuth(uid);
    String token = "";
    try {
      token = await FirebaseMessaging.instance.getToken().timeout(const Duration(seconds: 3)) ?? "";
    } catch (e) {
      print("Token fetch skipped/failed: $e");
    }
    try {
      await _fireStore.collection("datingUser").doc(uid).set({
        "uid": uid,
        "name": name,
        "email": email,
        "number": number,
        "token": token,
        "isOnline": true,
        "lastActive": FieldValue.serverTimestamp(),
        "pro_pic": proPicPath
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 4));
    } catch (e) {
      print("+++++++ FirebaseAuthException +++++ $e");
    }
  }

  singUpAndStore({
    required String name,required String email, required String number, required String uid, required proPicPath
  }) async {
    await syncFirebaseCustomAuth(uid);
    String token = "";
    try {
      token = await FirebaseMessaging.instance.getToken().timeout(const Duration(seconds: 3)) ?? "";
    } catch (e) {
      print("Token fetch skipped/failed: $e");
    }
    try {
      await _fireStore.collection("datingUser").doc(uid).set({
        "uid": uid,
        "name": name,
        "email": email,
        "number": number,
        "token": token,
        "isOnline": true,
        "lastActive": FieldValue.serverTimestamp(),
        "pro_pic": proPicPath
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 4));
    } catch (e) {
      print("+++++++ FirebaseAuthException +++++ $e");
    }
  }
}