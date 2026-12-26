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
      // Load all 4 relationship tabs in parallel instead of sequentially (3-4x faster).
      final results = await Future.wait<dynamic>([
        matchCubit.newMatchApi(context),
        matchCubit.favouriteApi(context),
        matchCubit.passedApi(context),
        matchCubit.likeMeApi(context),
      ]);
      matchCubit.completeState(
        results[2],
        results[3],
        results[0],
        results[1],
      );
    } catch (error) {
      matchCubit.errorState(error);
    } finally {
      errorloader = false;
      notifyListeners();
    }
  }
}
