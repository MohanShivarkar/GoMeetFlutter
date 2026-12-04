import 'package:dating/Logic/cubits/match_cubit/match_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

bool errorloader = false;

class MatchProvider extends ChangeNotifier {
  List menuData = ["New Match", "Like Me", "Favourite", "Passed"];

  int selectIndex = 0;

  updateIndex(int index) {
    selectIndex = index;
    notifyListeners();
  }

  Future<void> matchInit(BuildContext context) async {
    await _loadProfiles(context, showLoading: true);
  }

  Future<void> callAllApi(BuildContext context) async {
    await _loadProfiles(context, showLoading: false);
  }

  Future<void> _loadProfiles(
    BuildContext context, {
    required bool showLoading,
  }) async {
    MatchCubit matchCubit = BlocProvider.of<MatchCubit>(context, listen: false);
    if (showLoading) {
      matchCubit.loadingState();
    }
    errorloader = true;
    notifyListeners();
    try {
      final newMatches = await matchCubit.newMatchApi(context);
      final favorites = await matchCubit.favouriteApi(context);
      final passed = await matchCubit.passedApi(context);
      final incomingLikes = await matchCubit.likeMeApi(context);
      matchCubit.completeState(passed, incomingLikes, newMatches, favorites);
    } catch (error) {
      matchCubit.errorState(error);
    } finally {
      errorloader = false;
      notifyListeners();
    }
  }
}
