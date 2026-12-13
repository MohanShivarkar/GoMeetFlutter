

import 'package:dating/Logic/cubits/editProfile_cubit/editprofile_state.dart';
import 'package:dating/core/api_result.dart';
import 'package:dating/features/auth/services/phone_auth_web_service.dart';
import 'package:dating/platform/camera/profile_photo_validator.dart';
import 'package:dating/presentation/firebase/auth_firebase.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/other/editProfile/editprofile_provider.dart';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../../core/api.dart';
import '../../../core/config.dart';
import '../../../data/localdatabase.dart';
import '../../../data/models/usermodel.dart';
import 'package:flutter/material.dart';

class EditProfileCubit extends Cubit<EditProfileState> {
  EditProfileCubit() : super(EditInitState());
  final Api _api = Api();

  Future mobileCheckApi({required String number, required String ccode}) async {
    try {
      Map body = {"mobile": number, "ccode": "+$ccode"};
      Response response = await _api.sendRequest
          .post("${Config.baseUrlApi}${Config.mobileCheck}", data: body);
      if (response.data["Result"] == "false") {
        Fluttertoast.showToast(msg: response.data["ResponseMsg"]);
      }
      return response.data["Result"];
    } catch (e) {
      emit(EditErrorState(e.toString()));
      rethrow;
    }
  }

  sendOtpFunction({required String number, context}) async {
    emit(EditInnerLoadingState());
    try {
      if (kIsWeb) {
        // Web: Firebase Phone Auth requires an invisible reCAPTCHA verifier.
        // PhoneAuthWebService.sendOtp() calls signInWithPhoneNumber, which
        // auto-creates an invisible verifier -- no visible widget is shown.
        final service = PhoneAuthWebService();
        final confirmationResult = await service.sendOtp(number);
        Provider.of<EditProfileProvider>(context, listen: false)
            .webConfirmationResult = confirmationResult;
        Provider.of<EditProfileProvider>(context, listen: false)
            .otpBottomSheet(context);
        emit(EditSuccess());
      } else {
        // Mobile: native verifyPhoneNumber path (unchanged).
        await FirebaseAuth.instance.verifyPhoneNumber(
          phoneNumber: number,
          verificationCompleted: (PhoneAuthCredential credential) {},
          verificationFailed: (FirebaseAuthException e) {
            emit(EditErrorState(e.toString()));
          },
          codeSent: (String verificationId, int? resendToken) {
            Provider.of<EditProfileProvider>(context, listen: false).vericitionId =
                verificationId;
            Provider.of<EditProfileProvider>(context, listen: false)
                .otpBottomSheet(context);
            emit(EditSuccess());
          },
          codeAutoRetrievalTimeout: (String verificationId) {},
        );
      }
    } catch (e) {
      emit(EditErrorState(e.toString()));
    }
  }



  static String normalizeCountryCode(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^\++'), '');
    return cleaned.isEmpty ? '' : '+$cleaned';
  }

  Future<UserModel?> updateUserData({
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
    required String gender,
    required String lat,
    required String long,
    required String religon,
    required String imlist,
    required String uid,
    required String height,
    required List images,
    required bool isOtp,
    required BuildContext context,
    String? otpToken,
  }) async {
    if (state is EditInerLoadingState) return null;
    emit(EditInerLoadingState());
    try {
      final map = <String, dynamic>{
        'name': name.trim(),
        'email': email.trim(),
        'mobile': mobile.trim(),
        'ccode': normalizeCountryCode(ccode),
        'birth_date': bday.trim(),
        'search_preference': searchPreference,
        'radius_search': rediusSearch,
        'relation_goal': relationGoal,
        'profile_bio': profileBio.trim(),
        'interest': intrest,
        'language': language,
        'password': password,
        'gender': gender,
        'lats': lat,
        'longs': long,
        'imlist': imlist,
        'uid': uid,
        'religion': religon,
        'size': images.length,
        'height': height.trim(),
        if (otpToken != null && otpToken.trim().isNotEmpty)
          'otp_token': otpToken.trim(),
      };

      for (int a = 0; a < images.length; a++) {
        final item = images[a];
        if (kIsWeb || item is XFile) {
          final xfile = item as XFile;
          final bytes = await xfile.readAsBytes();
          final validationError = ProfilePhotoValidator.validateBytes(bytes);
          if (validationError != null) {
            emit(EditErrorState(validationError));
            return null;
          }
          map['otherpic$a'] = MultipartFile.fromBytes(
            bytes,
            filename: ProfilePhotoValidator.safeUploadFilename(xfile.name, bytes, a),
          );
        } else {
          map['otherpic$a'] = await MultipartFile.fromFile(
            item.path,
            filename: item.path.split('/').last,
          );
        }
      }

      final formData = FormData.fromMap(map);
      final response = await _api.sendRequest.post(
        "${Config.baseUrlApi}${Config.editProfile}",
        data: formData,
      );
      final result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to update your profile. Please try again.',
      );

      if (!result.success) {
        emit(EditErrorState(result.message));
        return null;
      }

      await Preferences.saveUserDetails(result.data);
      final userLogin = result.data["UserLogin"];
      if (context.mounted && userLogin is Map) {
        final firstPic = ChatServices.firstProfileImage(
          (userLogin["profile_pic"] ?? userLogin["other_pic"])?.toString(),
        );
        try {
          await Provider.of<FirebaseAuthService>(context, listen: false)
              .singInAndStoreData(
                email: (userLogin["email"] ?? '').toString(),
                uid: (userLogin["id"] ?? uid).toString(),
                number: (userLogin["mobile"] ?? '').toString(),
                name: (userLogin["name"] ?? '').toString(),
                proPicPath: firstPic,
              )
              .timeout(const Duration(seconds: 4));
        } catch (e) {
          debugPrint('Non-fatal Firestore profile sync error: $e');
        }
      }

      if (context.mounted) {
        await Provider.of<HomeProvider>(context, listen: false).localData(context);
      }
      if (context.mounted) {
        await Provider.of<EditProfileProvider>(context, listen: false).dataTransfer(context);
      }

      emit(EditComplete());
      Fluttertoast.showToast(msg: result.message);
      if (context.mounted) {
        if (isOtp) {
          Navigator.pop(context);
        }
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      }
      return UserModel.fromJson(result.data);
    } catch (e) {
      final err = ApiActionResult.fromError(
        e,
        fallback: 'Unable to update your profile. Please try again.',
      );
      emit(EditErrorState(err.message));
      return null;
    }
  }

  loadingState() {
    emit(EditLoadingState());
  }

  compeltDataTransfer() {
    emit(EditDataTransfer());
  }
}
