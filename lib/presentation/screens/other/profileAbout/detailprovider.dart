// ignore_for_file: avoid_print

import 'package:dating/core/api.dart';
import 'package:dating/core/api_result.dart';
import 'package:dating/data/models/detailsmodel.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';
import '../../../../core/config.dart';
import '../../../../data/models/profileblockapimodel.dart';
import '../../../../data/models/reportapimodel.dart';
import '../../../../language/localization/app_localization.dart';
import '../../BottomNavBar/bottombar.dart';
import '../../BottomNavBar/homeProvider/homeprovier.dart';

class DetailProvider extends ChangeNotifier {
  final Api _api = Api();
  bool isLoading = true;
  String? errorMessage;
  late DetailModel detailModel;
  late HomeProvider homeProvider;


  int slider = 0;
  updateSlider(int value) {
    slider = value;
    notifyListeners();
  }

  bool isMatch = false;
  String status = "0";
  updateIsMatch(bool value){
    isMatch = value;
    notifyListeners();
  }

  Future detailsApi(
      {required String uid,
      required String lat,
      required String long,
      required String profileId}) async {
    isLoading = true;
    errorMessage = null;
    try {
      Map data = {
        "uid": uid,
        "profile_id": profileId,
        "lats": lat,
        "longs": long
      };

      var response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.profileInfo}", data: data);

      if (response.statusCode == 200 && response.data is Map && response.data['Result'] == 'true') {
        detailModel = DetailModel.fromJson(response.data);
        errorMessage = null;
        isLoading = false;
        notifyListeners();
        return detailModel;
      } else {
        errorMessage = (response.data is Map && response.data['ResponseMsg'] != null)
            ? response.data['ResponseMsg'].toString()
            : 'Unable to load profile details.';
        isLoading = false;
        notifyListeners();
        return null;
      }
    } catch (e) {
      errorMessage = 'Unable to load profile details. Please try again.';
      isLoading = false;
      notifyListeners();
      return null;
    }
  }



  // ProfileBlock api


  Profileblockuser? profileblockuser;

  /// True while a block/report request is in flight (prevents double submit).
  bool isSafetyActionRunning = false;

  /// Blocks [profileblock]. Returns true only when the server confirmed the
  /// block (or it already existed); failures are surfaced to the user.
  /// Callers navigate back to the home shell on success, which re-creates the
  /// discovery screen and reloads it without the blocked profile.
  Future<bool> profileblockApi({required BuildContext context,required String profileblock}) async {
    if (isSafetyActionRunning) return false;
    final uid = (Provider.of<HomeProvider>(context,listen: false).uid ?? '').toString();
    if (uid.isEmpty || profileblock.trim().isEmpty) {
      Fluttertoast.showToast(msg: 'Please sign in again and retry.');
      return false;
    }
    isSafetyActionRunning = true;
    notifyListeners();
    ApiActionResult result;
    try{
      final response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.profileblock}",
          data: {"uid": uid, "profile_id": profileblock});
      result = ApiActionResult.fromResponseData(response.data);
      if (result.success) {
        profileblockuser = Profileblockuser.fromJson(result.data);
      } else if (result.message.toLowerCase().contains('already')) {
        // Already blocked is the state the user asked for.
        result = ApiActionResult(success: true, message: result.message, data: result.data);
      }
    }catch(e){
      result = ApiActionResult.fromError(e, fallback: 'Unable to block this profile. Please try again.');
    } finally {
      isSafetyActionRunning = false;
      notifyListeners();
    }
    Fluttertoast.showToast(msg: result.message);
    return result.success;
  }



  // ProfileReport api

  Reportapi? reportapi;

  /// Reports [reportid] for [comment]. When [alsoBlock] is true the server
  /// blocks the profile in the same request. Returns true on success.
  Future<bool> profilereportApi({required BuildContext context,required String reportid,required String comment, bool alsoBlock = false, bool navigateHome = true}) async {
    if (isSafetyActionRunning) return false;
    final uid = (Provider.of<HomeProvider>(context,listen: false).uid ?? '').toString();
    if (comment.trim().isEmpty) {
      Fluttertoast.showToast(msg: 'Please choose a reason for the report.');
      return false;
    }
    if (uid.isEmpty || reportid.trim().isEmpty) {
      Fluttertoast.showToast(msg: 'Please sign in again and retry.');
      return false;
    }
    isSafetyActionRunning = true;
    notifyListeners();
    ApiActionResult result;
    try {
      final response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.reportapi}", data: {
        "uid": uid,
        "reporter_id": reportid,
        "comment": comment.trim(),
        if (alsoBlock) "block": "true",
      });
      result = ApiActionResult.fromResponseData(response.data);
      if (result.success) reportapi = Reportapi.fromJson(result.data);
    } catch (e) {
      result = ApiActionResult.fromError(e, fallback: 'Unable to submit the report. Please try again.');
    } finally {
      isSafetyActionRunning = false;
      notifyListeners();
    }
    Fluttertoast.showToast(msg: result.success
        ? (AppLocalizations.of(context)?.translate("Thanks for your report. Our team will review it.") ?? "Thanks for your report. Our team will review it.")
        : result.message);
    if (result.success && context.mounted && navigateHome) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const BottomBar()),
            (route) => false,
      );
    }
    return result.success;
  }



}
