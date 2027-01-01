// ignore_for_file: avoid_print

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/config.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

class FirebaseAuthService extends ChangeNotifier {
  final FirebaseFirestore _fireStore = FirebaseFirestore.instance;

  /// Exchanges the authenticated PHP Bearer session for a Firebase Custom Token
  /// so Firestore requests carry `request.auth.uid == uid` (required for
  /// strict Firestore security rules). Never blocks login if unconfigured.
  Future<void> syncFirebaseCustomAuth(String uid) async {
    if (uid.trim().isEmpty) return;
    try {
      final current = FirebaseAuth.instance.currentUser;
      if (current != null && current.uid == uid) return;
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
        }
      }
    } catch (_) {
      // Staged rollout: ignore gracefully if server service account is not yet configured.
    }
  }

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