import 'package:dating/Logic/cubits/Home_cubit/homestate.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/config.dart';
import 'package:dating/data/localdatabase.dart';
import 'package:dating/data/models/homemodel.dart';
import 'package:dating/data/models/like_action_result.dart';
import 'package:dating/data/models/usermodel.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/splash_bording/onBordingProvider/onbording_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';

import '../../../presentation/screens/other/premium/premium_provider.dart';

class HomePageCubit extends Cubit<HomePageStates> {
  HomePageCubit() : super(HomeInitState());

  final Api _api = Api();
  Map<String, dynamic>? _activeFilters;

  Future<void> initforHome(context) async {
    emit(HomeLoadingState());
    try {
      final double? lat =
          Provider.of<OnBordingProvider>(context, listen: false).lat;
      final double? long =
          Provider.of<OnBordingProvider>(context, listen: false).long;
      final session = await Preferences.fetchUserDetails();
      if (session.isEmpty) {
        emit(HomeErrorState(
          "Your saved session is incomplete. Please sign in again.",
        ));
        return;
      }
      final user = userModelFromJson(session).userLogin;
      final uid = user?.id;
      if (uid == null || uid.isEmpty) {
        emit(HomeErrorState(
          "Your saved session is incomplete. Please sign in again.",
        ));
        return;
      }
      await getHomeData(
        uid: uid,
        lat: lat?.toString() ?? user?.lats ?? "",
        long: long?.toString() ?? user?.longs ?? "",
        context: context,
      );
    } catch (e) {
      if (state is! HomeErrorState) {
        emit(HomeErrorState(e.toString()));
      }
    }
  }

  Future<HomeModel> getHomeData({required String uid, required String lat, required String long,required context}) async {
    try {
      final data = <String, dynamic>{
        "uid": uid,
        "lats": lat,
        "longs": long
      };
      if (_activeFilters != null) {
        data.addAll(_activeFilters!);
      }

      Response response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.homeData}", data: data);

      if (response.statusCode == 200) {
        HomeModel homeData = HomeModel.fromJson(response.data);

        Preferences.setDatawithKeyFromLocal(key: "currency", data: response.data["currency"]);

        print(homeData.plandata!.amount!);
        emit(HomeCompleteState(homeData));
        try{
          Provider.of<PremiumProvider>(context,listen: false).selectedPlan = int.parse(homeData.planId.toString());
          Provider.of<HomeProvider>(context,listen: false).currency = homeData.currency;
        } catch(e){
          // emit(HomeErrorState("e.toString()"));
          print("***:- ${e.toString()}");
        }

        return HomeModel.fromJson(response.data);
      } else {
        emit(HomeErrorState(response.data["ResponseMsg"]));
        return HomeModel.fromJson(response.data);
      }
    } catch (e) {
      emit(HomeErrorState(e.toString()));
      rethrow;
    }
  }

  Future delUnlikeApi(context) async {
    try{
      Map data = {
        "uid" : Provider.of<HomeProvider>(context,listen: false).uid,
      };
      Response response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.delUnlike}",data: data);
      if(response.statusCode == 200){
        initforHome(context);
        // Navigator.of(context).pushNamedAndRemoveUntil("/bottomBar", (route) => false,);
        Navigator.pop(context);
      }
    }catch(e){
      emit(HomeErrorState(e.toString()));
      rethrow;
    }
  }

  // Future<void> delUnlikeApi(BuildContext context) async {
  //   try {
  //
  //     final homeProvider = Provider.of<HomeProvider>(context, listen: false);
  //     String uid = homeProvider.uid;
  //
  //     Map<String, dynamic> data = {
  //       "uid": uid,
  //     };
  //
  //     Response response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.delUnlike}", data: data);
  //
  //     if (response.statusCode == 200) {
  //       initforHome(context);
  //       Navigator.pop(context);
  //     }
  //   } catch (e) {
  //     emit(HomeErrorState(e.toString()));
  //     rethrow;
  //   }
  // }

  Future<LikeActionResult> profileLikeDislikeApi({
    required String uid,
    required String proId,
    required String action,
    lat,
    long,
    bool emitOnError = true,
  }) async {
    try {
      final data = {"uid": uid, "profile_id": proId, "action": action};
      final Response response = await _api.sendRequest
          .post("${Config.baseUrlApi}${Config.likeDislike}", data: data);
      if (response.statusCode != 200) {
        throw StateError("Unable to save profile action.");
      }
      final result = LikeActionResult.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
      if (!result.success && result.message.isNotEmpty) {
        Fluttertoast.showToast(msg: result.message);
      }
      return result;
    } catch (e) {
      if (emitOnError) {
        emit(HomeErrorState(e.toString()));
        rethrow;
      }
      return LikeActionResult(
        success: false,
        isMatch: false,
        matchCreated: false,
        message: 'Unable to save your action. Changes were restored.',
      );
    }
  }

  Future<void> filterHome({
    required String uid,
    required String lat,
    required String long,
    required String radiusSearch,
    required String searchPreference,
    required String minage,
    required String maxage,
    required String relationGoal,
    required String interest,
    required String religion,
    required String language,
    required String isverify,
  }) async {
    final previousFilters = _activeFilters;
    _activeFilters = {
      "radius_search": radiusSearch,
      "search_preference": searchPreference,
      "minage": minage,
      "maxage": maxage,
      "relation_goal": relationGoal,
      "interest": interest,
      "religion": religion,
      "language": language,
      "is_verify": isverify,
    };
    try {
      final data = <String, dynamic>{
        "uid": uid,
        "lats": lat,
        "longs": long,
        ..._activeFilters!,
      };
      final Response response = await _api.sendRequest
          .post("${Config.baseUrlApi}${Config.filter}", data: data);
      if (response.statusCode == 200) {
        if (response.data["Result"] == "true") {
          final homeData = HomeModel.fromJson(response.data);
          emit(HomeCompleteState(homeData));
        } else {
          _activeFilters = previousFilters;
          final message = response.data["ResponseMsg"]?.toString();
          Fluttertoast.showToast(
            msg: message?.isNotEmpty == true
                ? message!
                : "Unable to apply your filters.",
          );
        }
      } else {
        _activeFilters = previousFilters;
        throw StateError("Unable to apply your filters.");
      }
    } catch (e) {
      _activeFilters = previousFilters;
      emit(HomeErrorState(e.toString()));
      rethrow;
    }
  }

  void resetHomeFilters() {
    _activeFilters = null;
  }

  Future planDataApi(context,uid) async {
    Map data = {
      "uid": uid
    };
    try{
      Response  response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.userInfo}",data: data);
      if(response.statusCode == 200){
        if(response.data["Result"] == "true"){
         return response.data["direct_chat"];
        }
      }
    }catch(e){
      print(e);
    }
  }

}
