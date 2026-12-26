import 'package:dating/Logic/cubits/match_cubit/match_states.dart';
import 'package:dating/core/config.dart';
import 'package:dating/data/models/like_action_result.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:provider/provider.dart';
import '../../../core/api.dart';
import '../../../data/models/favoritelistmodel.dart';
import '../../../data/models/likememodel.dart';
import '../../../data/models/newmatchmodel.dart';
import '../../../data/models/passedmodel.dart';

class MatchCubit extends Cubit<MatchStates> {
  MatchCubit() : super(MatchInitState());

  final Api _api = Api();

  Future<LikeMeModel> likeMeApi(context) async{
    try{
      Map data = {
        "uid": Provider.of<HomeProvider>(context,listen: false).uid,
        "lats": Provider.of<HomeProvider>(context,listen: false).lat,
        "longs": Provider.of<HomeProvider>(context,listen: false).long
      };
      Response response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.likeMe}",data: data);

      if(response.statusCode == 200){
        if(response.data["Result"] == "true"){
          return LikeMeModel.fromJson(response.data);
        }else{
          return LikeMeModel.fromJson(response.data);
        }
      }else{
        emit(MatchErrorState(response.data["Result"]));
        return LikeMeModel.fromJson(response.data);
      }
    }catch(e){
      emit(MatchErrorState(e.toString()));
      rethrow;
    }
  }

  Future<FavlistModel> favouriteApi(context) async {
    try{

      Map data = {
        "uid": Provider.of<HomeProvider>(context,listen: false).uid,
        "lats": Provider.of<HomeProvider>(context,listen: false).lat,
        "longs": Provider.of<HomeProvider>(context,listen: false).long
      };

      Response response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.favourite}",data: data);

      print("ttttttttttttt${response.data}");
      if(response.statusCode == 200){

        if(response.data["Result"] == "true"){
          return FavlistModel.fromJson(response.data);
        }else{
          return FavlistModel.fromJson(response.data);
        }

      }else{

        emit(MatchErrorState(response.data["ResponseMsg"]));
        return FavlistModel.fromJson(response.data);

      }

    }catch(e){

      emit(MatchErrorState(e.toString()));
      rethrow;

    }
  }


  Future<PassedModel> passedApi(context) async{
    try{
      Map data = {
        "uid": Provider.of<HomeProvider>(context,listen: false).uid,
        "lats": Provider.of<HomeProvider>(context,listen: false).lat,
        "longs": Provider.of<HomeProvider>(context,listen: false).long
      };
      Response response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.passed}",data: data);

      print("ddddddddddd${response.data}");
      if(response.statusCode == 200){
        if(response.data["Result"] == "true"){
          return PassedModel.fromJson(response.data);
        }else{
          return PassedModel.fromJson(response.data);
        }
      }else{
        emit(MatchErrorState(response.data["Result"]));
        return PassedModel.fromJson(response.data);
      }
    }catch(e){
      emit(MatchErrorState(e.toString()));
      rethrow;
    }
  }

  Future<NewMatchModel> newMatchApi(context) async{
    try{
      Map data = {
        "uid": Provider.of<HomeProvider>(context,listen: false).uid,
        "lats": Provider.of<HomeProvider>(context,listen: false).lat,
        "longs": Provider.of<HomeProvider>(context,listen: false).long
      };
      Response response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.newMatch}",data: data);

      if(response.statusCode == 200){
        if(response.data["Result"] == "true"){
          return NewMatchModel.fromJson(response.data);
        }else{
          return NewMatchModel.fromJson(response.data);
        }
      }else{
        emit(MatchErrorState(response.data["Result"]));
        return NewMatchModel.fromJson(response.data);
      }
    }catch(e){
      emit(MatchErrorState(e.toString()));
      rethrow;
    }
  }

  Future<LikeActionResult> profileLikeDislikeApi({
    required String uid,
    required String proId,
    required String action,
    bool emitOnError = false,
  }) async {
    try {
      final data = {"uid": uid, "profile_id": proId, "action": action};
      final Response response = await _api.sendRequest
          .post("${Config.baseUrlApi}${Config.likeDislike}", data: data);
      if (response.statusCode != 200) {
        throw StateError("Unable to save profile action.");
      }
      return LikeActionResult.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } catch (e) {
      if (emitOnError) {
        emit(MatchErrorState(e.toString()));
      }
      return LikeActionResult(
        success: false,
        isMatch: false,
        matchCreated: false,
        message: 'Unable to save action. Restored previous list.',
      );
    }
  }

  /// Optimistically removes [profileId] from all match/explore lists immediately
  /// and returns the previous [MatchCompleteState] snapshot so callers can roll back
  /// cleanly if the server request fails.
  MatchCompleteState? optimisticRemoveProfile(String profileId) {
    final current = state;
    if (current is! MatchCompleteState) return null;
    final cleanId = profileId.trim();
    if (cleanId.isEmpty) return null;

    final nextLikeMe = LikeMeModel(
      responseCode: current.likeMeModel.responseCode,
      result: current.likeMeModel.result,
      responseMsg: current.likeMeModel.responseMsg,
      likemelist: current.likeMeModel.likemelist
          ?.where((p) => (p.profileId ?? '').toString() != cleanId)
          .toList(),
    );
    final nextPassed = PassedModel(
      responseCode: current.passedModel.responseCode,
      result: current.passedModel.result,
      responseMsg: current.passedModel.responseMsg,
      passedlist: current.passedModel.passedlist
          ?.where((p) => (p.profileId ?? '').toString() != cleanId)
          .toList(),
    );
    final nextFav = FavlistModel(
      responseCode: current.favListModel.responseCode,
      result: current.favListModel.result,
      responseMsg: current.favListModel.responseMsg,
      favlist: current.favListModel.favlist
          ?.where((p) => (p.profileId ?? '').toString() != cleanId)
          .toList(),
    );
    final nextNewMatch = NewMatchModel(
      responseCode: current.newMatchModel.responseCode,
      result: current.newMatchModel.result,
      responseMsg: current.newMatchModel.responseMsg,
      profilelist: current.newMatchModel.profilelist
          ?.where((p) => (p.profileId ?? '').toString() != cleanId)
          .toList(),
    );

    emit(MatchCompleteState(nextPassed, nextLikeMe, nextNewMatch, nextFav));
    return current;
  }

  void restoreState(MatchCompleteState snapshot) {
    emit(snapshot);
  }

  loadingState(){
    emit(MatchLoadingState());
  }

  errorState(Object error) {
    emit(MatchErrorState(error.toString()));
  }

  completeState(passedModel,likeMeModel,newMatchModel,favListModel){
    emit(MatchCompleteState(passedModel,likeMeModel,newMatchModel,favListModel));
  }

}