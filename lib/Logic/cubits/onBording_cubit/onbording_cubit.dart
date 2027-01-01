import 'dart:convert';

import 'package:dating/Logic/cubits/onBording_cubit/onbording_state.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/api_result.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/lookup_cache.dart';
import 'package:dating/data/localdatabase.dart';
import 'package:dating/data/models/languagemodel.dart';
import 'package:dating/data/models/religionmodel.dart';
import 'package:dating/data/models/usermodel.dart';
import 'package:dating/features/auth/services/phone_auth_web_service.dart';
import 'package:dating/platform/camera/profile_photo_validator.dart';
import 'package:dating/presentation/firebase/auth_firebase.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;
import 'package:dating/presentation/screens/splash_bording/onBordingProvider/onbording_provider.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart'
    if (dart.library.html) 'package:dating/stubs/onesignal_stub.dart';
import 'package:provider/provider.dart';
import '../../../core/push_notification_function.dart';
import '../../../data/models/getinterest_model.dart';
import '../../../data/models/relationgoalmodel.dart';
import 'package:flutter/material.dart';

import '../../../extra_otp_code/msg_api_model.dart';
import '../../../extra_otp_code/sms_type_api_model.dart';
import '../../../extra_otp_code/twilyo_api_model.dart';
import '../../../presentation/screens/splash_bording/auth_screen.dart';

class OnbordingCubit extends Cubit<OnbordingState> {
  OnbordingCubit() : super(InitState());

  final Api _api = Api();

  /// Normalizes country dialing codes to a single leading `+` (defaults `+91`).
  static String normalizeCountryCode(String raw, {String fallback = '+91'}) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^\++'), '');
    if (cleaned.isEmpty) return fallback;
    return '+$cleaned';
  }

  sendOtpFunction({required String number, context, required bool isForgot}) async {
    emit(LoadingState());
    try {
      if (kIsWeb) {
        // Web: Firebase Phone Auth requires an invisible reCAPTCHA verifier.
        // PhoneAuthWebService.sendOtp() calls signInWithPhoneNumber, which
        // auto-creates an invisible verifier -- no visible widget is shown.
        final service = PhoneAuthWebService();
        final confirmationResult = await service.sendOtp(number);
        Provider.of<OnBordingProvider>(context, listen: false)
            .webConfirmationResult = confirmationResult;
        emit(otpComplete());
        Provider.of<OnBordingProvider>(context, listen: false)
            .otpBottomSheet(context, isForgot);
      } else {
        // Mobile: native verifyPhoneNumber path (unchanged).
        await FirebaseAuth.instance.verifyPhoneNumber(
          phoneNumber: number,
          verificationCompleted: (PhoneAuthCredential credential) {},
          verificationFailed: (FirebaseAuthException e) {
            emit(ErrorState(e.toString()));
          },
          codeSent: (String verificationId, int? resendToken) {
            Provider.of<OnBordingProvider>(context, listen: false).vericitionId =
                verificationId;
            emit(otpComplete());
            Provider.of<OnBordingProvider>(context, listen: false)
                .otpBottomSheet(context, isForgot);
          },
          codeAutoRetrievalTimeout: (String verificationId) {},
        );
      }
    } catch (e) {
      emit(ErrorState(e.toString()));
    }
  }

  Future mobileCheckApi({required String number, required String ccode}) async {
    try {
      Map body = {
        "mobile": number.trim(),
        "ccode": normalizeCountryCode(ccode),
      };

      Response response = await _api.sendRequest
          .post("${Config.baseUrlApi}${Config.mobileCheck}", data: body);

      final result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to check mobile number right now.',
      );
      if (!result.success) {
        Fluttertoast.showToast(msg: result.message);
      }

      return result.success ? "true" : "false";
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to check mobile number right now.',
      );
      emit(ErrorState(err.message));
      return "false";
    }
  }

  Future<RelationGoalModel> relationGoalListApi({bool forceRefresh = false}) async {
    try {
      return await LookupCache.instance.getOrFetch<RelationGoalModel>(
        'lookup:relation_goals',
        () async {
          final response = await _api.sendRequest
              .get("${Config.baseUrlApi}${Config.relationGoalList}");
          if (response.statusCode == 200) {
            return RelationGoalModel.fromJson(response.data);
          }
          emit(ErrorState(response.statusMessage.toString()));
          return RelationGoalModel.fromJson(response.data);
        },
        forceRefresh: forceRefresh,
      );
    } catch (e) {
      emit(ErrorState(e.toString()));
      rethrow;
    }
  }

  Future<InterestModel> getInterestApi({bool forceRefresh = false}) async {
    try {
      return await LookupCache.instance.getOrFetch<InterestModel>(
        'lookup:interests',
        () async {
          final response = await _api.sendRequest
              .get("${Config.baseUrlApi}${Config.getInterestList}");
          if (response.statusCode == 200) {
            return InterestModel.fromJson(response.data);
          }
          emit(ErrorState(response.statusMessage.toString()));
          return InterestModel.fromJson(response.data);
        },
        forceRefresh: forceRefresh,
      );
    } catch (e) {
      emit(ErrorState(e.toString()));
      rethrow;
    }
  }

  Future<LanguageModel> languagelistApi({bool forceRefresh = false}) async {
    try {
      return await LookupCache.instance.getOrFetch<LanguageModel>(
        'lookup:languages',
        () async {
          final response = await _api.sendRequest
              .get("${Config.baseUrlApi}${Config.languagelist}");
          if (response.statusCode == 200) {
            return LanguageModel.fromJson(response.data);
          }
          emit(ErrorState(response.statusMessage.toString()));
          return LanguageModel.fromJson(response.data);
        },
        forceRefresh: forceRefresh,
      );
    } catch (e) {
      emit(ErrorState(e.toString()));
      rethrow;
    }
  }

  Future<ReligionModel> religionApi({bool forceRefresh = false}) async {
    try {
      return await LookupCache.instance.getOrFetch<ReligionModel>(
        'lookup:religions',
        () async {
          final response = await _api.sendRequest
              .get("${Config.baseUrlApi}${Config.religionlist}");
          if (response.statusCode == 200) {
            return ReligionModel.fromJson(response.data);
          }
          emit(ErrorState(response.statusMessage.toString()));
          return ReligionModel.fromJson(response.data);
        },
        forceRefresh: forceRefresh,
      );
    } catch (e) {
      emit(ErrorState(e.toString()));
      rethrow;
    }
  }

  Future<UserModel> registerUserApi({
    required String name,
    required String email,
    required String mobile,
    required String ccode,
    required String bday,
    required String searchPreference,
    required String rediusSearch,
    required String relationGoal,
    required String profileBio,
    required String intrest,
    required String language,
    required String password,
    required String refCode,
    required String gender,
    required String lat,
    required String long,
    required String religon,
    required List images,
    required context,
    String? otpToken,
    dynamic selfiePhoto,
    List<int>? selfieBytes,
  }) async {
    emit(LoadingState());
    try {
      // FormData formData = FormData.fromMap({
      //   'name': name,
      //   'email': email,
      //   'mobile': mobile,
      //   'ccode': ccode,
      //   'birth_date': bday,
      //   'search_preference': searchPreference,
      //   'radius_search': rediusSearch,
      //   'relation_goal': relationGoal,
      //   'profile_bio': profileBio,
      //   'interest': intrest,
      //   'language': language,
      //   'password': password,
      //   'refercode': refCode,
      //   'gender': gender,
      //   'lats': lat,
      //   'longs': long,
      //   'religion': religon,
      //   'size': images.length,
      //   for (int a = 0; a < images.length; a++)
      //     'otherpic$a': await MultipartFile.fromFile(images[a].path,
      //         filename: images[a].path.split('/').last)
      // });

      final normalizedCode = normalizeCountryCode(ccode);
      final Map<String, dynamic> fields = {
        'name': name.trim(),
        'email': email.trim(),
        'mobile': mobile.trim(),
        'ccode': normalizedCode,
        'birth_date': bday.trim(),
        'search_preference': searchPreference,
        'radius_search': rediusSearch,
        'relation_goal': relationGoal,
        'profile_bio': profileBio.trim(),
        'interest': intrest,
        'language': language,
        'password': password,
        'refercode': refCode.trim(),
        'gender': gender,
        'lats': lat,
        'longs': long,
        'religion': religon,
        'size': images.length,
        if (otpToken != null && otpToken.trim().isNotEmpty)
          'otp_token': otpToken.trim(),
      };
      if (selfieBytes != null && selfieBytes.isNotEmpty) {
        fields['live_selfie_captured'] = '1';
        fields['live_selfie'] = MultipartFile.fromBytes(
          selfieBytes,
          filename: 'live_selfie_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
      } else if (selfiePhoto != null) {
        fields['live_selfie_captured'] = '1';
        if (kIsWeb) {
          final bytes = await selfiePhoto.readAsBytes();
          fields['live_selfie'] = MultipartFile.fromBytes(
            bytes,
            filename: 'live_selfie_${DateTime.now().millisecondsSinceEpoch}.jpg',
          );
        } else {
          fields['live_selfie'] = await MultipartFile.fromFile(
            selfiePhoto.path,
            filename: 'live_selfie_${DateTime.now().millisecondsSinceEpoch}.jpg',
          );
        }
      }
      for (int a = 0; a < images.length; a++) {
        if (kIsWeb) {
          final bytes = await images[a].readAsBytes();
          final filename = ProfilePhotoValidator.safeUploadFilename(
            images[a].name?.toString(),
            bytes,
            a,
          );
          fields['otherpic$a'] = MultipartFile.fromBytes(
            bytes,
            filename: filename,
          );
        } else {
          fields['otherpic$a'] = await MultipartFile.fromFile(
            images[a].path,
            filename: images[a].path.split('/').last,
          );
        }
      }
      FormData formData = FormData.fromMap(fields);

      Response response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.regiseruser}", data: formData);

      final result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to complete registration. Please try again.',
      );
      if (result.success && result.data["UserLogin"] is Map) {
        final login = Map<String, dynamic>.from(result.data["UserLogin"]);
        await Preferences.saveUserDetails(result.data);
        final primaryPic = ChatServices.firstProfileImage(
          (login["profile_pic"] ?? login["other_pic"] ?? "").toString(),
        );
        await setUpFirebase(
          context,
          email: (login["email"] ?? "").toString(),
          uid: (login["id"] ?? "").toString(),
          proPic: primaryPic,
          number: (login["mobile"] ?? "").toString(),
          name: (login["name"] ?? "").toString(),
        );
        emit(CompletSteps());
        if (!kIsWeb) {
          await initPlatformState();
          OneSignal.User.addTagWithKey("user_id", (login["id"] ?? "").toString());
        }
        return UserModel.fromJson(result.data);
      } else {
        emit(ErrorState(result.message));
        return UserModel.fromJson(result.data);
      }
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to complete registration. Please try again.',
      );
      emit(ErrorState(err.message));
      rethrow;
    }
  }


  Future<void> setUpFirebase(context,
      {required String email,
      required String name,
      required String number,
      required String uid,
      required String proPic}) async {
    try {
      await Provider.of<FirebaseAuthService>(context, listen: false).singUpAndStore(
          email: email,
          uid: uid,
          proPicPath: proPic,
          name: name,
          number: number);
    } catch (e) {
      emit(ErrorState(e.toString()));
    }
  }

  Future loginWithEmailPass({required String mobile, required String password, required String ccode, required context}) async {
    emit(LoadingState());
    try {
      final cleanMobile = mobile
          .replaceAll('\u00A0', ' ')
          .replaceAll(RegExp(r'[\u200B-\u200F\u202A-\u202E\u2060\uFEFF]'), '')
          .trim();
      Map data = {
        "mobile": cleanMobile,
        "password": password,
        "ccode": normalizeCountryCode(ccode),
      };
      Response response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.userLogin}", data: data);
      final result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Invalid Email/Mobile No or Password!!!',
      );
      if (result.data["mfa_required"] == true &&
          (result.data["challenge_id"]?.toString().isNotEmpty ?? false)) {
        emit(MfaRequiredState(
          challengeId: result.data["challenge_id"].toString(),
          expiresInSeconds: int.tryParse(
                result.data["expires_in_seconds"]?.toString() ?? '300',
              ) ??
              300,
          message: result.message.isNotEmpty
              ? result.message
              : 'Enter the 6-digit code from your authenticator app.',
        ));
        return;
      }
      if (result.success && result.data["UserLogin"] is Map) {
        await _completeAuthenticatedLogin(context, result.data);
      } else {
        emit(ErrorState(result.message));
      }
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to sign in right now. Please try again.',
      );
      emit(ErrorState(err.message));
    }
  }

  Future<bool> verifyMfaChallenge({
    required String challengeId,
    required String code,
    required BuildContext context,
  }) async {
    emit(LoadingState());
    try {
      final cleanCode = code.trim();
      final isTotpCode = RegExp(r'^\d{6}$').hasMatch(cleanCode);
      final response = await _api.sendRequest.post(
        "${Config.baseUrlApi}${Config.mfaVerifyApi}",
        data: {
          "challenge_id": challengeId.trim(),
          if (isTotpCode) "code": cleanCode else "recovery_code": cleanCode,
        },
      );
      final result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Invalid two-factor authentication code.',
      );
      if (result.success && result.data["UserLogin"] is Map) {
        await _completeAuthenticatedLogin(context, result.data);
        return true;
      }
      emit(ErrorState(result.message));
      return false;
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to verify two-factor code right now.',
      );
      emit(ErrorState(err.message));
      return false;
    }
  }

  Future<void> _completeAuthenticatedLogin(
    BuildContext context,
    Map<String, dynamic> payload,
  ) async {
    final login = Map<String, dynamic>.from(payload["UserLogin"]);
    await Preferences.saveUserDetails(payload);
    final primaryPic = ChatServices.firstProfileImage(
      (login["other_pic"] ?? login["profile_pic"] ?? "").toString(),
    );
    if (context.mounted) {
      await Provider.of<FirebaseAuthService>(context, listen: false)
          .singInAndStoreData(
        email: (login["email"] ?? "").toString(),
        uid: (login["id"] ?? "").toString(),
        number: (login["mobile"] ?? "").toString(),
        name: (login["name"] ?? "").toString(),
        proPicPath: primaryPic,
      );
    }
    emit(CompletSteps());
    if (!kIsWeb) {
      OneSignal.User.addTagWithKey("user_id", (login["id"] ?? "").toString());
      await initPlatformState();
    }
  }

  Future forgotPassApi({
    required String mobile,
    required String password,
    required String ccode,
    required context,
    String? otpToken,
  }) async {
    try {
      Map data = {
        "mobile": mobile.trim(),
        "password": password,
        "ccode": normalizeCountryCode(ccode),
        if (otpToken != null && otpToken.trim().isNotEmpty)
          "otp_token": otpToken.trim(),
      };
      Response response = await _api.sendRequest
          .post("${Config.baseUrlApi}${Config.forgetPassword}", data: data);
      final result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to update password right now. Please try again.',
      );
      if (result.success) {
        if (context.mounted) {
          final prov = Provider.of<OnBordingProvider>(context, listen: false);
          prov.passwordLogin.clear();
          prov.pass.clear();
          prov.newPass.clear();
          Fluttertoast.showToast(msg: result.message);
          Navigator.pushNamedAndRemoveUntil(context, AuthScreen.authScreenRoute, (route) => false);
        }
        emit(InitState());
      } else {
        if (context.mounted && Navigator.canPop(context)) {
          Navigator.pop(context);
        }
        emit(ErrorState(result.message));
      }
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to update password right now. Please try again.',
      );
      emit(ErrorState(err.message));
    }
  }



  // Another Otp System

   SmaTypeApiModel? smaTypeApiModel;


  Future smstypeapi(context) async {
    try {
      Response response = await _api.sendRequest.get("${Config.baseUrlApi}${Config.smstypeapi}");

      var data1;
      if (response.data is String) {
        data1 = jsonDecode(response.data);
      } else {
        data1 = response.data;
      }

      if (response.statusCode == 200) {
        if (data1["Result"] == "true") {
          smaTypeApiModel = smaTypeApiModelFromJson(jsonEncode(data1));
          return data1;
        } else {
          Fluttertoast.showToast(msg: "${data1["ResponseMsg"]}");
        }
      } else {
        Fluttertoast.showToast(msg: "${data1["ResponseMsg"]}");
      }

    } catch (e) {
      print("smstypeapi error: $e");
      return null;
    }
  }



  late MsgApiModel msgApiModel;

  Future msgotpapi({required String mobile, required context,}) async {

    Map data = {
      'mobile': mobile,
    };

    try{
      var response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.msgotpapi}",data: data);
      if(response.statusCode == 200){
        msgApiModel = MsgApiModel.fromJson(response.data);

      }else{
      }

    }catch(e){
      Fluttertoast.showToast(msg: e.toString());
    }

  }


  late TwilioApiModel twilioApiModel;

  Future twilyootp({required String mobile, required context,}) async {

    Map data = {
      'mobile': mobile,
    };

    try{
      var response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.twilyootpapi}",data: data);
      if(response.statusCode == 200){
        twilioApiModel = TwilioApiModel.fromJson(response.data);

      }else{

      }

    }catch(e){
      Fluttertoast.showToast(msg: e.toString());
    }

  }



}
