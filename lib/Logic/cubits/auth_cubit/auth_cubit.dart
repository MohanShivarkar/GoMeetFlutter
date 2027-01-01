import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:dating/Logic/cubits/auth_cubit/auth_state.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/api_result.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/push_notification_manager.dart';
import 'package:dating/presentation/firebase/auth_firebase.dart';
import 'package:dating/presentation/firebase/chat_media_helper.dart';
import 'package:dating/presentation/firebase/chat_page.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;
import 'package:dating/presentation/firebase/chatting_provider.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/other/profileScreen/profile_provider.dart';
import 'package:dating/presentation/screens/splash_bording/auth_screen.dart';
import 'package:dating/presentation/screens/splash_bording/onBordingProvider/onbording_provider.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../data/localdatabase.dart';

class AuthCubit extends Cubit<AuthStates> {
  AuthCubit() : super(AuthInitState());
  final Api _api = Api();

  // Future<void> signInWithGoogle(context) async {
  //   try {
  //     emit(AuthLoading());
  //
  //     // final GoogleSignInAccount? googleUser = await GoogleSignIn().signIn();
  //
  //     // final GoogleSignInAuthentication? googleAuth = await googleUser?.authentication;
  //
  //     final credential = GoogleAuthProvider.credential(
  //       accessToken: googleAuth?.accessToken,
  //       idToken: googleAuth?.idToken,
  //     );
  //
  //     UserCredential userCredential = await FirebaseAuth.instance.signInWithCredential(credential);
  //
  //     if (userCredential.user != null) {
  //       checkUserisValide(user: userCredential.user!,context: context);
  //     }
  //
  //   } catch (e) {
  //     emit(AuthErrorGoogle());
  //   }
  // }

  // Future<void> signInWithFacebook(context) async {
  //   try {
  //     emit(AuthLoading());
  //
  //     // final LoginResult loginResult = await FacebookAuth.instance.login();
  //
  //     final OAuthCredential facebookAuthCredential =
  //     FacebookAuthProvider.credential(loginResult.accessToken!.token);
  //     UserCredential userCredential = await FirebaseAuth.instance
  //         .signInWithCredential(facebookAuthCredential);
  //     if (userCredential.user != null) {
  //       checkUserisValide(user: userCredential.user!,context: context);
  //     }
  //   } catch (e) {
  //     emit(AuthErrorState(e.toString()));
  //   }
  // }



  Future checkUserisValide({required User user, required BuildContext context}) async {
    try {
      Map body = {"email": (user.email ?? '').trim()};

      Response response = await _api.sendRequest
          .post("${Config.baseUrlApi}${Config.socialLogin}", data: body);

      final result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to sign in right now. Please try again.',
      );
      if (result.success && result.data["UserLogin"] is Map) {
        final login = Map<String, dynamic>.from(result.data["UserLogin"]);
        await Preferences.saveUserDetails(result.data);
        if (context.mounted) {
          await Provider.of<FirebaseAuthService>(context, listen: false)
              .singInAndStoreData(
            email: (login["email"] ?? "").toString(),
            uid: (login["id"] ?? "").toString(),
            number: (login["mobile"] ?? "").toString(),
            name: (login["name"] ?? "").toString(),
            proPicPath: ChatServices.firstProfileImage(
              (login["other_pic"] ?? login["profile_pic"] ?? "").toString(),
            ),
          );
        }
        emit(AuthUserHomeState(jsonEncode(result.data)));
      } else if (result.data["ResponseCode"]?.toString() == "201") {
        emit(AuthLoggedInState(user));
      } else {
        emit(AuthErrorState(result.message));
      }
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to sign in right now. Please try again.',
      );
      emit(AuthErrorState(err.message));
    }
  }

  Future<void> signOut() async {
    await Preferences.clear();
    emit(AuthLogOut());
  }

  /// Complete awaited logout sequence: marks user offline in Firestore, clears
  /// persistent & in-memory session state across providers, signs out Firebase
  /// Auth if active, and returns to [AuthScreen].
  Future<void> signOutUser(BuildContext context) async {
    final homeProvider = Provider.of<HomeProvider>(context, listen: false);
    final profileProvider = Provider.of<ProfileProvider>(context, listen: false);
    final chattingProvider = Provider.of<ChattingProvider>(context, listen: false);
    final onboardingProvider = Provider.of<OnBordingProvider>(context, listen: false);
    final uid = (homeProvider.uid ?? homeProvider.userlocalDataOrNull?.userLogin?.id ?? '').toString();

    // Clean up FCM token on server/Firestore/device and revoke Bearer session token.
    final activeFcmToken = PushNotificationManager.instance.currentToken;
    await PushNotificationManager.instance.clearTokenOnLogout(uid);

    try {
      final token = await Preferences.getAuthToken();
      if (token != null && token.isNotEmpty) {
        await _api.sendRequest
            .post(
              "${Config.baseUrlApi}${Config.logoutApi}",
              data: {
                if (activeFcmToken != null && activeFcmToken.isNotEmpty)
                  'fcm_token': activeFcmToken,
              },
            )
            .timeout(const Duration(seconds: 3));
      }
    } catch (_) {}

    await isUserLogOut(uid);
    try {
      if (FirebaseAuth.instance.currentUser != null) {
        await FirebaseAuth.instance.signOut().timeout(const Duration(seconds: 4));
      }
    } catch (_) {}

    await Preferences.clear();
    ChatMediaHelper.clearSignedUrlCache();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble("rediuse", 0);
    } catch (_) {}

    emit(AuthLogOut());
    if (context.mounted) {
      Navigator.pushNamedAndRemoveUntil(
        context,
        AuthScreen.authScreenRoute,
        (route) => false,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      homeProvider.clearSession();
      profileProvider.clearSession();
      chattingProvider.clearSession();
      onboardingProvider.passwordLogin.clear();
    });
  }

  String generateNonce([int length = 32]) {
    const charset = '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(length, (_) => charset[random.nextInt(charset.length)])
        .join();
  }

  /// Returns the sha256 hash of [input] in hex notation.
  String sha256ofString(String input) {
    final bytes = utf8.encode(input);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  // Future signInWithApple(context) async {
  //   final rawNonce = generateNonce();
  //   final nonce = sha256ofString(rawNonce);
  //
  //   // Request credential for the currently signed in Apple account.
  //   final appleCredential = await SignInWithApple.getAppleIDCredential(
  //     scopes: [
  //       AppleIDAuthorizationScopes.email,
  //       AppleIDAuthorizationScopes.fullName,
  //     ],
  //     nonce: nonce,
  //   );
  //
  //   final oauthCredential = OAuthProvider("apple.com").credential(
  //     idToken: appleCredential.identityToken,
  //     rawNonce: rawNonce,
  //   );
  //
  //   UserCredential userCredential = await FirebaseAuth.instance
  //       .signInWithCredential(oauthCredential);
  //
  //   if (userCredential.user != null) {
  //     emit(AuthLoggedInState(userCredential.user!));
  //   }
  // }

}