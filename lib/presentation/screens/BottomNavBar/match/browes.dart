import 'package:dating/Logic/cubits/match_cubit/match_cubit.dart';
import 'package:dating/Logic/cubits/match_cubit/match_states.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/data/models/favoritelistmodel.dart';
import 'package:dating/data/models/newmatchmodel.dart';
import 'package:dating/data/models/passedmodel.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/BottomNavBar/match/matchprovider.dart';
import 'package:dating/presentation/screens/other/likeMatch/like_match.dart';
import 'package:dating/presentation/screens/other/likeMatch/likematch_provider.dart';
import 'package:dating/presentation/widgets/profile_match_card.dart';
import 'package:dating/presentation/widgets/sizeboxx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/svg.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import '../../../../data/models/likememodel.dart';
import '../../../../language/localization/app_localization.dart';
import '../../../widgets/appbarr.dart';
import '../../other/profileAbout/detailprovider.dart';
import '../../other/profileAbout/detailscreen.dart';
import '../../splash_bording/onBordingProvider/onbording_provider.dart';

class BrowesPage extends StatefulWidget {
  const BrowesPage({super.key});
  static const browsPageRoute = "/browsPage";
  @override
  State<BrowesPage> createState() => _BrowesPage();
}

class _BrowesPage extends State<BrowesPage> {
  late MatchProvider matchProvider;

  @override
  void initState() {
    super.initState();
    print("suryooooo");
    matchProvider = Provider.of<MatchProvider>(context, listen: false);
    matchProvider.matchInit(context);
  }

  bool _actionInProgress = false;

  Future<void> _saveProfileAction({
    required String profileId,
    required String action,
    required dynamic profile,
  }) async {
    if (_actionInProgress) {
      return;
    }

    final uid = (Provider.of<HomeProvider>(context, listen: false).uid ?? '')
        .toString();
    if (uid.isEmpty) {
      Fluttertoast.showToast(msg: 'Your session is unavailable. Please sign in again.');
      return;
    }

    final matchCubit = BlocProvider.of<MatchCubit>(context, listen: false);
    // Optimistic UI: immediately remove profile card before server responds,
    // saving snapshot for instant rollback on failure.
    final snapshot = matchCubit.optimisticRemoveProfile(profileId);

    _actionInProgress = true;
    try {
      final result = await matchCubit.profileLikeDislikeApi(
        uid: uid,
        proId: profileId,
        action: action,
        emitOnError: false,
      );
      if (!mounted) {
        return;
      }
      if (!result.success) {
        if (snapshot != null) {
          matchCubit.restoreState(snapshot);
        }
        final msg = result.message.isNotEmpty
            ? result.message
            : 'Unable to save action. Restored.';
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(msg)),
        );
        return;
      }

      if (action == 'LIKE' && result.matchCreated) {
        final likeMatchProvider =
            Provider.of<LikeMatchProvider>(context, listen: false);
        likeMatchProvider.updateList([profile]);
        likeMatchProvider.updateIsHome(false);
        await Navigator.pushNamed(context, LikeMatchScreen.likeMatchScreenRoute);
      }

      if (mounted) {
        await matchProvider.callAllApi(context);
      }
    } catch (_) {
      if (mounted && snapshot != null) {
        matchCubit.restoreState(snapshot);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Network error — action rolled back.')),
        );
      }
    } finally {
      _actionInProgress = false;
    }
  }

  bool ontapvarable = false;

  @override
  Widget build(BuildContext context) {
    matchProvider = Provider.of<MatchProvider>(context);
    return Scaffold(
      appBar: appbarr(context, AppLocalizations.of(context)?.translate("Explore") ?? "Explore"),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: BlocBuilder<MatchCubit, MatchStates>(
        builder: (context, state) {
          print("****${errorloader}");
          if (state is MatchCompleteState) {
            return  SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 15,
                        ),
                        SizedBox(
                          height: 40,
                          child: ListView.separated(
                              shrinkWrap: true,
                              scrollDirection: Axis.horizontal,
                              itemBuilder: (c, i) {
                                return InkWell(
                                  onTap: () {
                                    errorloader == true ? Fluttertoast.showToast(msg: "Please wait") : matchProvider.updateIndex(i);
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        color: matchProvider.selectIndex == i
                                            ? AppColors.appColor
                                            : const Color(0xffF7ECFF),
                                    ),
                                    child: Center(
                                      child: Row(
                                        children: [
                                          SvgPicture.asset(
                                            matchProvider.selectIndex == i
                                                ? "assets/icons/Heart-fill.svg"
                                                : "assets/icons/Heart.svg",
                                            colorFilter: ColorFilter.mode(
                                                matchProvider.selectIndex == i
                                                    ? AppColors.white
                                                    : AppColors.appColor,
                                                BlendMode.srcIn),
                                          ),
                                          const SizedBox(width: 10),
                                          Text(
                                            matchProvider.menuData[i],
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall!
                                                .copyWith(
                                                    color: matchProvider
                                                                .selectIndex ==
                                                            i
                                                        ? AppColors.white
                                                        : AppColors.appColor),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                              separatorBuilder: (c, i) {
                                return const SizBoxW(size: 0.03);
                              },
                              itemCount: matchProvider.menuData.length),
                        ),
                        const SizedBox(
                          width: 15,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(
                    height: 15,
                  ),
                  Builder(builder: (context) {
                    switch (matchProvider.selectIndex) {
                      case 0:
                        return newMatch(state.newMatchModel);
                      case 1:
                        return likeMe(state.likeMeModel);
                      case 2:
                        return favourite(state.favListModel);
                      case 3:
                        return passed(state.passedModel);
                      default:
                        return newMatch(state.newMatchModel);
                    }
                  }),
                  // SizedBox(height: 100,)
                ],
              ),
            );
          } else if (state is MatchErrorState) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.error,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () => matchProvider.callAllApi(context),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          } else {
            return Center(
              child: CircularProgressIndicator(color: AppColors.appColor),
            );
          }
        },
      ),
    );
  }

  Future<void> _openProfileDetail({
    required String profileId,
    required String status,
  }) async {
    if (ontapvarable || profileId.trim().isEmpty) {
      return;
    }
    ontapvarable = true;
    try {
      final lat = Provider.of<OnBordingProvider>(context, listen: false).lat;
      final long = Provider.of<OnBordingProvider>(context, listen: false).long;
      final detailProvider = Provider.of<DetailProvider>(context, listen: false);
      detailProvider.updateIsMatch(true);
      detailProvider.status = status;
      await detailProvider.detailsApi(
        uid: Provider.of<HomeProvider>(context, listen: false).uid ?? "",
        lat: lat?.toString() ?? "",
        long: long?.toString() ?? "",
        profileId: profileId,
      );
      if (!mounted) return;
      await Navigator.pushNamed(context, DetailScreen.detailScreenRoute);
      if (mounted) {
        matchProvider.callAllApi(context);
      }
    } catch (_) {
      if (mounted) {
        Fluttertoast.showToast(msg: 'Unable to load profile details. Please try again.');
      }
    } finally {
      ontapvarable = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  Widget newMatch(NewMatchModel newMatchModel) {
    final profiles = newMatchModel.profilelist ?? const <Profilelist>[];
    return profiles.isEmpty
        ? notFoundPage()
        : Expanded(
            child: GridView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(15, 0, 15, 96),
              itemCount: profiles.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 250,
              ),
              itemBuilder: (context, index) {
                final data = profiles[index];
                return ProfileMatchCard(
                  name: data.profileName ?? '',
                  age: data.profileAge,
                  bio: data.profileBio ?? '',
                  distance: data.profileDistance ?? '',
                  matchRatio: data.matchRatio,
                  images: data.profileImages,
                  onTap: () => _openProfileDetail(
                    profileId: data.profileId ?? '',
                    status: '1',
                  ),
                );
              },
            ),
          );
  }

  Widget likeMe(LikeMeModel likeMeModel) {
    final profiles = likeMeModel.likemelist ?? const <Likemelist>[];
    return profiles.isEmpty
        ? notFoundPage()
        : Expanded(
            child: ListView.separated(
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(15, 0, 15, 96),
              itemCount: profiles.length,
              scrollDirection: Axis.vertical,
              itemBuilder: (context, index) {
                final data = profiles[index];
                return SizedBox(
                  height: 250,
                  child: ProfileMatchCard(
                    name: data.profileName ?? '',
                    age: data.profileAge,
                    bio: data.profileBio ?? '',
                    distance: data.profileDistance ?? '',
                    matchRatio: data.matchRatio,
                    images: data.profileImages,
                    wideLayout: true,
                    onTap: () => _openProfileDetail(
                      profileId: data.profileId ?? '',
                      status: '2',
                    ),
                    trailingActions: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () => _saveProfileAction(
                            profileId: data.profileId ?? '',
                            action: 'UNLIKE',
                            profile: data,
                          ),
                          child: Container(
                            height: 48,
                            width: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withOpacity(0.28),
                            ),
                            child: Center(
                              child: SvgPicture.asset(
                                "assets/icons/times.svg",
                                colorFilter: const ColorFilter.mode(
                                  Colors.white,
                                  BlendMode.srcIn,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        InkWell(
                          onTap: () => _saveProfileAction(
                            profileId: data.profileId ?? '',
                            action: 'LIKE',
                            profile: data,
                          ),
                          child: Container(
                            height: 48,
                            width: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.appColor,
                            ),
                            child: Center(
                              child: SvgPicture.asset(
                                "assets/icons/Heart-fill1.svg",
                                colorFilter: const ColorFilter.mode(
                                  Colors.white,
                                  BlendMode.srcIn,
                                ),
                                height: 24,
                                width: 24,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
  }

  Widget favourite(FavlistModel favListModel) {
    final profiles = favListModel.favlist ?? const <Favlist>[];
    return profiles.isEmpty
        ? notFoundPage()
        : Expanded(
            child: GridView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(15, 0, 15, 96),
              itemCount: profiles.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 250,
              ),
              itemBuilder: (context, index) {
                final data = profiles[index];
                return ProfileMatchCard(
                  name: data.profileName ?? '',
                  age: data.profileAge,
                  bio: data.profileBio ?? '',
                  distance: data.profileDistance ?? '',
                  matchRatio: data.matchRatio,
                  images: data.profileImages,
                  onTap: () => _openProfileDetail(
                    profileId: data.profileId ?? '',
                    status: '3',
                  ),
                );
              },
            ),
          );
  }

  Widget passed(PassedModel passedModel) {
    final profiles = passedModel.passedlist ?? const <Passedlist>[];
    return profiles.isEmpty
        ? notFoundPage()
        : Expanded(
            child: GridView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(15, 0, 15, 96),
              itemCount: profiles.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 250,
              ),
              itemBuilder: (context, index) {
                final data = profiles[index];
                return ProfileMatchCard(
                  name: data.profileName ?? '',
                  age: data.profileAge,
                  bio: data.profileBio ?? '',
                  distance: data.profileDistance ?? '',
                  matchRatio: data.matchRatio,
                  images: data.profileImages,
                  onTap: () => _openProfileDetail(
                    profileId: data.profileId ?? '',
                    status: '4',
                  ),
                );
              },
            ),
          );
  }

  Widget notFoundPage() {
    return Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Center(child: Lottie.asset("assets/Image/empty-match.json")),
        ],
      ),
    );
  }

}
