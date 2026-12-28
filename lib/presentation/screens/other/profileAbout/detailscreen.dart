// ignore_for_file: deprecated_member_use, prefer_typing_uninitialized_variables, avoid_print

import 'dart:ui';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:dating/core/config.dart';
import 'package:dating/data/models/detailsmodel.dart';
import 'package:dating/presentation/firebase/chat_page.dart';
import 'package:dating/presentation/screens/other/profileAbout/detailprovider.dart';
import 'package:dating/presentation/widgets/profile_match_card.dart';
import 'package:dating/presentation/widgets/sizeboxx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import '../../../../Logic/cubits/Home_cubit/home_cubit.dart';
import '../../../../Logic/cubits/Home_cubit/homestate.dart';
import '../../../../Logic/cubits/match_cubit/match_cubit.dart';
import '../../../../Logic/cubits/onBording_cubit/onbording_cubit.dart';
import '../../../../core/ui.dart';
import '../../../../language/localization/app_localization.dart';
import '../../../widgets/main_button.dart';
import '../../BottomNavBar/bottombar.dart';
import '../../BottomNavBar/homeProvider/homeprovier.dart';
import '../../BottomNavBar/home_screen.dart';
import '../../BottomNavBar/mapscreen.dart';
import '../likeMatch/like_match.dart';
import '../likeMatch/likematch_provider.dart';
import '../premium/premium.dart';

enum SampleItem2 { itemOne, itemTwo, itemThree, itemfour }

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key});

  static const String detailScreenRoute = "/detailScreen";

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late DetailProvider detailProvider;
  late OnbordingCubit onbordingCubit;


  @override
  void initState() {
    homeProvider = Provider.of<HomeProvider>(context, listen: false);
    BlocProvider.of<OnbordingCubit>(context).smstypeapi(context);
    // TODO: implement initState
    super.initState();
  }

  @override
  void dispose() {
    super.dispose();
    detailProvider.isLoading = true;
    detailProvider.slider = 0;
  }

  var selectedRadioTile;
  String rejectmsg = "";
  bool _isSavingProfileAction = false;

  List cancelList = [
    {"id": 1, "title": "Harassment"},
    {"id": 2, "title": "Inappropriate Content"},
    {"id": 3, "title": "Violation of Terms"},
    {"id": 4, "title": "Offensive Language"},
    {"id": 5, "title": "Disrespectful Behavior"},
    {"id": 6, "title": "Threats"},
    {"id": 7, "title": "Catfishing"},
    {"id": 7, "title": "Unwanted Advances"},
    {"id": 7, "title": "Unsolicited Explicit Content"},
    {"id": 7, "title": "Privacy Concerns"},
    {"id": 7, "title": "Scam or Spam"},
    {"id": 7, "title": "Something else"},
  ];

  late HomeProvider homeProvider;
  Future<void> _refreshMapAfterAction() async {
    if (!homeProvider.hasLocation) {
      return;
    }

    await homeProvider.loadDataFrorMap(context);
    if (!mounted || !homeProvider.mapModelLoaded) {
      return;
    }
    final profiles = homeProvider.mapModel.profilelist;
    if (profiles == null || profiles.isEmpty) {
      return;
    }
    final profile = profiles.first;
    final latitude = double.tryParse(profile.profileLat ?? '');
    final longitude = double.tryParse(profile.profileLongs ?? '');
    if (latitude == null || longitude == null) {
      return;
    }
    await updateMarker(
      context: context,
      profileuimage: "assets/icons/Pin.png",
      id: profile.profileId,
      lat1: latitude,
      long1: longitude,
      title: profile.profileName,
      subTitle: profile.profileBio,
    );
  }

  Future<void> _saveProfileAction(String action) async {
    if (_isSavingProfileAction) {
      return;
    }
    final profile = detailProvider.detailModel.profileinfo;
    final uid = (homeProvider.uid ?? '').toString();
    if (profile == null || (profile.profileId ?? '').isEmpty || uid.isEmpty) {
      Fluttertoast.showToast(msg: 'This profile is no longer available.');
      return;
    }

    _isSavingProfileAction = true;
    try {
      final result = await BlocProvider.of<MatchCubit>(context, listen: false)
          .profileLikeDislikeApi(
        uid: uid,
        proId: profile.profileId!,
        action: action,
      );
      if (!mounted) {
        return;
      }
      if (!result.success) {
        Fluttertoast.showToast(
          msg: result.message.isEmpty ? 'Unable to save your action.' : result.message,
        );
        return;
      }

      try {
        await BlocProvider.of<HomePageCubit>(context, listen: false).getHomeData(
          uid: uid,
          lat: homeProvider.lat?.toString() ?? '',
          long: homeProvider.long?.toString() ?? '',
          context: context,
        );
        await _refreshMapAfterAction();
      } catch (_) {
        Fluttertoast.showToast(msg: 'Action saved, but profiles could not refresh.');
      }

      if (!mounted) {
        return;
      }
      final showMatch = action == 'LIKE' && result.matchCreated;
      if (showMatch) {
        final likeMatchProvider =
            Provider.of<LikeMatchProvider>(context, listen: false);
        likeMatchProvider.updateList([profile]);
        likeMatchProvider.updateIsHome(false);
      }

      final navigator = Navigator.of(context);
      navigator.pop();
      if (showMatch) {
        await navigator.pushNamed(LikeMatchScreen.likeMatchScreenRoute);
      }
    } finally {
      _isSavingProfileAction = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    homeProvider = Provider.of<HomeProvider>(context);
    detailProvider = Provider.of<DetailProvider>(context);
    onbordingCubit = Provider.of<OnbordingCubit>(context);
    return Scaffold(
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: BlocBuilder<HomePageCubit, HomePageStates>(
          builder: (context, state){
            if(state is HomeCompleteState){
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                      sigmaX: 5, sigmaY: 5,),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6,horizontal: 8),
                    decoration: BoxDecoration(
                       color: Colors.black,
                        borderRadius: BorderRadius.circular(100),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [

                        (detailProvider.status == "1" || detailProvider.status == "2") ? Row(
                          children: [
                            InkWell(
                              onTap: () => _saveProfileAction('UNLIKE'),
                              child: Container(height: 55,width: 55,decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color:  Colors.white
                              ),child: Center(child: SvgPicture.asset("assets/icons/times.svg",colorFilter: ColorFilter.mode(AppColors.black, BlendMode.srcIn),)),),
                            ),
                            (detailProvider.status == "3" || state.homeData.directChat == "1") ? const SizedBox(width: 14) : const SizedBox.shrink(),
                          ],
                        ) : const SizedBox(),

                        (detailProvider.status == "3" || state.homeData.directChat == "1") ? Row(
                          children: [
                            InkWell(
                              onTap: () {
                                Navigator.push(context, MaterialPageRoute(builder: (context) => ChattingPage(
                                  proPic: detailProvider.detailModel.profileinfo!.profileImages!.first,
                                  resiverUserId: detailProvider.detailModel.profileinfo!.profileId.toString(),
                                  resiverUseremail: detailProvider.detailModel.profileinfo!.profileName.toString(),
                                )));
                              },
                              child: Container(height: 55,width: 55,decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color:  Colors.white
                              ),child: Center(child: SvgPicture.asset("assets/icons/Chat-fill.svg",colorFilter: ColorFilter.mode(AppColors.black, BlendMode.srcIn),)),),
                            ),
                          ],
                        ) : const SizedBox(),

                        state.homeData.planId == "0" ? Row(
                          children: [
                            const SizedBox(width: 14),
                            InkWell(
                              onTap: () {
                                Navigator.pushNamed(context, PremiumScreen.premiumScreenRoute);
                              },
                              child: Container(height: 55,width: 55,decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color:  Colors.white
                              ),child: Center(child: SvgPicture.asset("assets/icons/star.svg",colorFilter: ColorFilter.mode(AppColors.black, BlendMode.srcIn),)),),
                            ),
                            if(detailProvider.status == "3" || (detailProvider.status != "3" && detailProvider.status != "2"))
                              (detailProvider.status != "3" && detailProvider.status != "2") ? const SizedBox(width: 14) : const SizedBox.shrink(),
                          ],
                        ) : const SizedBox(),

                        (detailProvider.status != "3") ? Row(
                          children: [
                            state.homeData.planId == "0" ? const SizedBox() :
                            const SizedBox(width: 14),
                            InkWell(
                              onTap: () => _saveProfileAction('LIKE'),
                              child: Container(height: 55,width: 55,decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color:  Colors.red
                              ),
                                child: Center(child: SvgPicture.asset("assets/icons/Heart-fill1.svg",colorFilter: ColorFilter.mode(AppColors.white, BlendMode.srcIn),height: 25,width: 25,)),),
                            ),
                          ],
                        ) : const SizedBox(),

                        onbordingCubit.smaTypeApiModel?.giftFun == "Enabled" ? const SizedBox(width: 14) : const SizedBox(),

                       onbordingCubit.smaTypeApiModel?.giftFun == "Enabled" ? InkWell(
                          onTap: () {
                            // print("++++: (${state.homeData.profilelist![homeProvider.currentIndex].profileId})");
                            selectedItems.clear();
                            coinlist.clear();
                            imagelist.clear();
                            sum = 0;

                            showModalBottomSheet(
                              context: context,
                              constraints: BoxConstraints(maxHeight: MediaQuery
                                  .of(context)
                                  .size
                                  .height - 350),
                              isScrollControlled: true,
                              builder: (context) {
                                return StatefulBuilder(builder: (context, setState) {
                                  return ClipRRect(
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                                    child: Scaffold(
                                      floatingActionButtonAnimator: FloatingActionButtonAnimator.scaling,
                                      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
                                      floatingActionButton: Padding(
                                        padding: const EdgeInsets.all(12.0),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment
                                              .center,
                                          children: [
                                            Expanded(child:
                                            MainButton(
                                              bgColor: AppColors.appColor,
                                              title: AppLocalizations.of(context)
                                                  ?.translate("Send") ??
                                                  "Send", onTap: () {
                                              print("hello");


                                              if(selectedItems.isEmpty){
                                                Fluttertoast.showToast(msg: AppLocalizations.of(context)?.translate("Please select gift") ?? "Please select gift");
                                              }else{
                                                homeProvider.giftbuyApi(context: context,coin: sum.toString(), receiver_id: "${detailProvider.detailModel.profileinfo!.profileId}", gift_img: imagelist.join(",")).then((value) {
                                                  print("hello");
                                                  Navigator.pop(context);
                                                  sum == 0 ?
                                                  state.homeData.coin = state.homeData.coin
                                                      :
                                                  state.homeData.coin = value['coin'];
                                                  showModalBottomSheet(
                                                    context: context,
                                                    constraints: const BoxConstraints(maxHeight: 250),
                                                    isScrollControlled: true,
                                                    builder: (context) {
                                                      return StatefulBuilder(builder: (context, setState) {
                                                        return ClipRRect(
                                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
                                                          child: Scaffold(
                                                            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                                                            body: Padding(
                                                              padding: const EdgeInsets.all(15),
                                                              child: Column(
                                                                crossAxisAlignment: CrossAxisAlignment.center,
                                                                children: [
                                                                  Row(
                                                                    children: [
                                                                      const Spacer(),
                                                                      Container(
                                                                        height: 3,
                                                                        width: 60,
                                                                        decoration: BoxDecoration(
                                                                            color: Colors.grey,
                                                                            borderRadius: BorderRadius.circular(10),
                                                                        ),
                                                                      ),
                                                                      const Spacer(),
                                                                    ],
                                                                  ),
                                                                  const SizedBox(height: 40,),
                                                                  Row(
                                                                    children: [
                                                                      const Spacer(),
                                                                      Lottie.asset("assets/lottie/giftsend.json",height: 100),
                                                                      const Spacer(),
                                                                    ],
                                                                  ),
                                                                  const SizedBox(height: 30,),
                                                                  Text("You`ve sent a gift to ${detailProvider.detailModel.profileinfo!.profileName}",style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.bold),)
                                                                ],
                                                              ),
                                                            ),
                                                          ),
                                                        );
                                                      },);
                                                    },);

                                                },);
                                              }





                                            },
                                            )),
                                          ],
                                        ),
                                      ),
                                      body: Padding(
                                        padding: const EdgeInsets.all(15),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Text(AppLocalizations.of(context)?.translate("Send Gifts") ?? "Send Gifts",style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontSize: 18,fontWeight: FontWeight.bold),),
                                                const Spacer(),
                                                SvgPicture.asset("assets/icons/finalcoinicon.svg",height: 25,),
                                                const SizedBox(width: 5,),
                                                Text("${state.homeData.coin}",style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontSize: 16),),
                                              ],
                                            ),
                                            const SizedBox(height: 10,),
                                            Expanded(
                                              child: GridView.builder(
                                                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4,mainAxisSpacing: 10,mainAxisExtent: 100,crossAxisSpacing: 10),
                                                scrollDirection: Axis.vertical,
                                                itemCount: homeProvider.giftListApiModel.giftlist.length,
                                                shrinkWrap: true,
                                                itemBuilder: (context, a) {
                                                  return InkWell(
                                                    onTap: () {
                                                      setState((){




                                                        if(state.homeData.coin == "0"){

                                                          if(homeProvider.giftListApiModel.giftlist[a].price == "0"){
                                                            if (selectedItems.contains(a)){
                                                              coinlist.remove(homeProvider.giftListApiModel.giftlist[a].price);
                                                              imagelist.remove(homeProvider.giftListApiModel.giftlist[a].img);
                                                              sum -= int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                              selectedItems.remove(a);
                                                            } else {
                                                              coinlist.add(homeProvider.giftListApiModel.giftlist[a].price);
                                                              imagelist.add(homeProvider.giftListApiModel.giftlist[a].img);
                                                              sum += int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                              selectedItems.add(a);
                                                            }
                                                          }else{
                                                            Fluttertoast.showToast(msg: AppLocalizations.of(context)?.translate("Insufficient coins in wallet") ?? "Insufficient coins in wallet");
                                                          }

                                                        }else{
                                                          if (selectedItems.contains(a)){
                                                            coinlist.remove(homeProvider.giftListApiModel.giftlist[a].price);
                                                            imagelist.remove(homeProvider.giftListApiModel.giftlist[a].img);
                                                            sum -= int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                            selectedItems.remove(a);
                                                          } else {
                                                            coinlist.add(homeProvider.giftListApiModel.giftlist[a].price);
                                                            imagelist.add(homeProvider.giftListApiModel.giftlist[a].img);
                                                            int temp=0;
                                                            temp=sum+int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                            if(temp > int.parse(state.homeData.coin.toString())){
                                                              Fluttertoast.showToast(msg: AppLocalizations.of(context)?.translate("Insufficient coins in wallet") ?? "Insufficient coins in wallet");
                                                            }else{
                                                              sum += int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                              selectedItems.add(a);
                                                            }
                                                          }
                                                        }

                                                      });
                                                    },
                                                    child: Stack(
                                                      clipBehavior: Clip.none,
                                                      children: [
                                                        Container(
                                                          alignment: Alignment.center,
                                                          decoration: BoxDecoration(
                                                              borderRadius: BorderRadius.circular(10),
                                                              border: Border.all(color: selectedItems.contains(a) ?  AppColors.appColor : Colors.grey.withOpacity(0.4))),
                                                          child: Column(
                                                            mainAxisAlignment: MainAxisAlignment.center,
                                                            crossAxisAlignment: CrossAxisAlignment.center,
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              Image(image: NetworkImage("${Config.baseUrl}${homeProvider.giftListApiModel.giftlist[a].img}"),height: 40,),
                                                              const SizedBox(height: 10,),
                                                              homeProvider.giftListApiModel.giftlist[a].price == "0" ?
                                                              Text(AppLocalizations.of(context)?.translate("Free") ?? "Free",style: Theme.of(context).textTheme.bodySmall!.copyWith())
                                                                  :  Row(
                                                                mainAxisAlignment: MainAxisAlignment.center,
                                                                crossAxisAlignment: CrossAxisAlignment.center,
                                                                children: [
                                                                  SvgPicture.asset("assets/icons/finalcoinicon.svg",height: 12,),
                                                                  SizedBox(width: 2,),
                                                                  Text(homeProvider.giftListApiModel.giftlist[a].price,style: Theme.of(context).textTheme.bodySmall!.copyWith()),
                                                                ],
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                        selectedItems.contains(a) ? Positioned(
                                                          top: -5,
                                                          right: -5,
                                                          child: Container(
                                                            height: 20,
                                                            width: 20,
                                                            decoration: BoxDecoration(
                                                                color: AppColors.appColor,
                                                                shape: BoxShape.circle
                                                            ),
                                                            child: const Icon(Icons.check,color: Colors.white,size: 13,),
                                                          ),
                                                        ):const SizedBox()
                                                      ],
                                                    ),
                                                  );
                                                },),
                                            ),
                                            const SizedBox(height: 50,),

                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },);
                              },);
                          },
                          child: Container(height: 55,width: 55,decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color:  Colors.white
                          ),child: Center(child: SvgPicture.asset("assets/icons/gifticon.svg",colorFilter: ColorFilter.mode(AppColors.black, BlendMode.srcIn),)),),
                        ) : const SizedBox(),





                      ],
                    ),
                  ),
                ),
                ),
                ),
              );
            }else{
              return const SizedBox();
            }
          }
        ),
        body: detailProvider.isLoading
            ? Center(child: CircularProgressIndicator(color: AppColors.appColor))
            : CustomScrollView(
                slivers: [
                  SliverAppBar(
                    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                    surfaceTintColor: Colors.transparent,
                    elevation: 0,
                    floating: true,
                    expandedHeight: 380,
                    title: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        InkWell(
                          onTap: () {
                            Navigator.pop(context);
                          },
                          child: Container(
                              alignment: Alignment.center,
                              height: 40,
                              width: 40,
                              decoration: BoxDecoration(
                                color: Theme.of(context).cardColor,
                                shape: BoxShape.circle,
                              ),
                              child:  Icon(Icons.close, size: 20, color: Theme.of(context).indicatorColor)),
                        ),
                        const Spacer(),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(
                                vertical: 6, horizontal: 12),
                            decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.4),
                                borderRadius: BorderRadius.circular(20)
                            ),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                              child: Text(
                                ProfileMatchCard.formatDistanceLabel(
                                  (detailProvider.detailModel.profileinfo?.profileDistance ?? '').toString(),
                                  awayWord: AppLocalizations.of(context)?.translate("Away") ?? "Away",
                                ),
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                        PopupMenuButton(
                          tooltip: '',
                          padding: const EdgeInsets.all(0),
                          offset: const Offset(110, 30),
                          shape: RoundedRectangleBorder(
                            side: BorderSide(color: Colors.grey.withOpacity(0.2)),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 0,
                          constraints: const BoxConstraints(
                            maxWidth: 310,
                            maxHeight: 540,
                          ),
                          color: Theme.of(context).scaffoldBackgroundColor,
                          child: const Icon(Icons.more_vert,color: Colors.white),
                          itemBuilder: (context) =>
                          <PopupMenuEntry<SampleItem2>>[
                            PopupMenuItem(
                                enabled: true,
                                onTap: () {},
                                child: Column(
                                  children: [
                                    const SizedBox(height: 10),
                                      Column(children: [
                                        InkWell(
                                          onTap: () {
                                            Navigator.pop(context);
                                            showDialog<String>(
                                              barrierDismissible: true,
                                              context: context,
                                              builder: (BuildContext context) => AlertDialog(
                                                elevation: 0,
                                                insetPadding: const EdgeInsets.only(left: 10,right: 10),
                                                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                                                shape: RoundedRectangleBorder(
                                                    borderRadius: BorderRadius.circular(20),
                                                ),
                                                title: Column(
                                                  children: [
                                                    Align(
                                                      alignment: Alignment.topRight,
                                                      child: IconButton(
                                                        tooltip: 'Close',
                                                        padding: EdgeInsets.zero,
                                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                        icon: const Icon(Icons.close_rounded),
                                                        onPressed: () => Navigator.pop(context),
                                                      ),
                                                    ),
                                                    SizedBox(
                                                        height: 200,
                                                        width: 200,
                                                        child: Lottie.asset('assets/lottie/block.json',fit: BoxFit.cover),
                                                    ),
                                                    Text('Blocking ${detailProvider.detailModel.profileinfo!.profileName}',style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 22),),
                                                    const SizedBox(height: 12,),
                                                    Text('Please tell us why you are blocking ${detailProvider.detailModel.profileinfo!.profileName}. Don`t worry we won`t tell them.',style: Theme.of(context).textTheme.bodySmall!,textAlign: TextAlign.center,),
                                                    const SizedBox(height: 10,),
                                                    Divider(color: Colors.grey.withOpacity(0.2)),
                                                    const SizedBox(height: 10,),
                                                    Row(
                                                      mainAxisAlignment: MainAxisAlignment.start,
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Icon(Icons.add_box_sharp,color: AppColors.appColor),
                                                        const SizedBox(width: 10,),
                                                        // Flexible(child: Text('They will not be able to find your profile and send you messages.'.tr,style: Theme.of(context).textTheme.bodySmall!,)),
                                                        Flexible(child: Text(AppLocalizations.of(context)?.translate("They will not be able to find your profile and send you messages.") ?? "They will not be able to find your profile and send you messages.",style: Theme.of(context).textTheme.bodySmall!,)),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 10,),
                                                    Row(
                                                      mainAxisAlignment: MainAxisAlignment.start,
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Icon(Icons.notifications_off_outlined,color: AppColors.appColor),
                                                        const SizedBox(width: 10,),
                                                        // Flexible(child: Text('They will not be notified if you block them.'.tr,style: Theme.of(context).textTheme.bodySmall!,)),
                                                        Flexible(child: Text(AppLocalizations.of(context)?.translate("They will not be notified if you block them.") ?? "They will not be notified if you block them.",style: Theme.of(context).textTheme.bodySmall!,)),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 10,),
                                                    Row(
                                                      mainAxisAlignment: MainAxisAlignment.start,
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Icon(Icons.settings,color: AppColors.appColor),
                                                        const SizedBox(width: 10,),
                                                        // Flexible(child: Text('You can unblock them anytime in Settings.'.tr,style: Theme.of(context).textTheme.bodySmall!,)),
                                                        Flexible(child: Text(AppLocalizations.of(context)?.translate("You can unblock them anytime in Settings.") ?? "You can unblock them anytime in Settings.",style: Theme.of(context).textTheme.bodySmall!,)),
                                                      ],
                                                    ),
                                                    const SizedBox(height: 30,),
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: OutlinedButton(
                                                            onPressed: () {
                                                              Navigator.pop(context);
                                                            },
                                                            style: ButtonStyle(side: MaterialStatePropertyAll(BorderSide(color: AppColors.appColor)),shape: MaterialStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),backgroundColor:  const MaterialStatePropertyAll(Colors.white)),
                                                            child:  Text(AppLocalizations.of(context)?.translate("Cancel") ?? "Cancel",style: TextStyle(color: AppColors.appColor)),
                                                          ),
                                                        ),
                                                        const SizedBox(width: 5,),
                                                        Expanded(
                                                          child: ElevatedButton(
                                                            onPressed: () {
                                                              // Navigator.pop(context);
                                                              detailProvider.profileblockApi(context: context, profileblock: "${detailProvider.detailModel.profileinfo!.profileId}").then((blocked) {
                                                                if (!blocked || !context.mounted) return;
                                                                Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (context) => const BottomBar()), (route) => false);
                                                              },);
                                                            },
                                                            style: ButtonStyle(elevation: const MaterialStatePropertyAll(0),shape: MaterialStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),backgroundColor: MaterialStatePropertyAll(AppColors.appColor)),
                                                            // child:  Text('Yes, Block'.tr,style: TextStyle(color: Colors.white)),
                                                            child:  Text(AppLocalizations.of(context)?.translate("Yes, Block") ?? "Yes, Block",style: TextStyle(color: Colors.white)),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                          child: Row(
                                            crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                            children: [
                                              const Image(image: AssetImage("assets/icons/block.png"),height: 20,width: 20),
                                              const SizedBox(width: 10,),
                                              Flexible(
                                                child: Column(
                                                  children: [
                                                    Text(
                                                        AppLocalizations.of(context)?.translate("Block") ?? "Block",
                                                        style: Theme.of(context).textTheme.bodySmall!,
                                                        maxLines: 2,
                                                        softWrap: true
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 50,)
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Divider(
                                            color: Colors.grey.withOpacity(0.2)),
                                        const SizedBox(height: 10),
                                        InkWell(
                                          onTap: () {
                                            Navigator.pop(context);
                                            showDialog<String>(
                                              barrierDismissible: true,
                                              context: context,
                                              builder: (BuildContext context) => StatefulBuilder(builder: (context, setState) {
                                                return SingleChildScrollView(
                                                  child: AlertDialog(
                                                    elevation: 0,
                                                    insetPadding: const EdgeInsets.only(left: 10,right: 10),
                                                    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius: BorderRadius.circular(20),
                                                    ),
                                                    title: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Row(
                                                          children: [
                                                            Expanded(
                                                              child: Text(
                                                                'Reporting ${detailProvider.detailModel.profileinfo!.profileName}',
                                                                style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 21),
                                                                overflow: TextOverflow.ellipsis,
                                                              ),
                                                            ),
                                                            IconButton(
                                                              tooltip: 'Close',
                                                              padding: EdgeInsets.zero,
                                                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                              icon: const Icon(Icons.close_rounded),
                                                              onPressed: () => Navigator.pop(context),
                                                            ),
                                                          ],
                                                        ),
                                                        const SizedBox(height: 12,),
                                                        Text('Please tell us why you are reporting ${detailProvider.detailModel.profileinfo!.profileName}. Don`t worry we won`t tell them.',style: Theme.of(context).textTheme.bodySmall!,textAlign: TextAlign.center,),
                                                        const SizedBox(height: 10,),
                                                        Text(AppLocalizations.of(context)?.translate("Why did you report this user?") ?? "Why did you report this user?",style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 18)),
                                                        const SizedBox(height: 10,),
                                                        SizedBox(
                                                          height: 570,
                                                          width: MediaQuery.of(context).size.width,
                                                          child: ListView.builder(
                                                            itemCount: cancelList.length,
                                                            shrinkWrap: true,
                                                            physics: const NeverScrollableScrollPhysics(),
                                                            itemBuilder: (ctx, i) {
                                                              return Transform.translate(
                                                                offset: const Offset(-10, 0),
                                                                child: RadioListTile(
                                                                  contentPadding: EdgeInsets.zero,
                                                                  dense: true,
                                                                  value: i,
                                                                  fillColor:  MaterialStatePropertyAll(AppColors.appColor),
                                                                  activeColor: AppColors.appColor,
                                                                  tileColor: AppColors.appColor,
                                                                  selected: true,
                                                                  groupValue: selectedRadioTile,
                                                                  title: Text(AppLocalizations.of(context)?.translate("${cancelList[i]["title"]}") ?? "${cancelList[i]["title"]}", style: Theme.of(context).textTheme.bodyMedium!.copyWith(fontSize: 16),),
                                                                  onChanged: (val) {
                                                                    setState(() {});
                                                                    selectedRadioTile = val;
                                                                    rejectmsg = cancelList[i]["title"];
                                                                  },
                                                                ),
                                                              );
                                                            },
                                                          ),
                                                        ),
                                                        const SizedBox(height: 30,),
                                                        Row(
                                                          children: [
                                                            Expanded(
                                                              child: OutlinedButton(
                                                                onPressed: () => Navigator.pop(context),
                                                                style: ButtonStyle(
                                                                  side: MaterialStatePropertyAll(BorderSide(color: AppColors.appColor)),
                                                                  shape: MaterialStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),
                                                                ),
                                                                child: Text(
                                                                  AppLocalizations.of(context)?.translate("Cancel") ?? "Cancel",
                                                                  style: TextStyle(color: AppColors.appColor),
                                                                ),
                                                              ),
                                                            ),
                                                            const SizedBox(width: 8),
                                                            Expanded(
                                                              child: ElevatedButton(
                                                                onPressed: () async {
                                                                  final reported = await detailProvider.profilereportApi(context: context, reportid: "${detailProvider.detailModel.profileinfo!.profileId}", comment: rejectmsg, navigateHome: false);
                                                                  if (!reported || !context.mounted) return;
                                                                  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (context) => const BottomBar()), (route) => false);
                                                                },
                                                                style: ButtonStyle(elevation: const MaterialStatePropertyAll(0),shape: MaterialStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),backgroundColor: MaterialStatePropertyAll(AppColors.appColor)),
                                                                child: Text(AppLocalizations.of(context)?.translate("Continue") ?? "Continue",style: TextStyle(color: Colors.white)),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                );
                                              },),
                                            );
                                          },
                                          child: Row(
                                            crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                            children: [
                                              const Image(image: AssetImage("assets/icons/report.png"),height: 20,width: 20),
                                              const SizedBox(width: 10,),
                                              Flexible(
                                                child: Column(
                                                  children: [
                                                    Text(
                                                        AppLocalizations.of(context)?.translate("Report") ?? "Report",
                                                        style: Theme.of(context).textTheme.bodySmall!,
                                                        maxLines: 2,
                                                        softWrap: true
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                      ]),
                                  ],
                                ))
                          ],
                        ),
                      ],
                    ),
                    automaticallyImplyLeading: false,
                    bottom: PreferredSize(
                      preferredSize: const Size.fromHeight(50),
                      child: Column(
                        children: [
                          detailProvider.detailModel.profileinfo!.profileImages!.length > 1 ? SizedBox(
                            height: 25,
                            width: MediaQuery.of(context).size.width,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ...List.generate(
                                detailProvider.detailModel.profileinfo!.profileImages!.length,
                                  (index) {
                                  return Indicator(
                                    isActive: detailProvider.slider == index
                                        ? true
                                        : false,
                                  );
                                }),
                              ],
                            ),
                          ) : const SizedBox(),
                          Container(
                            height: 25,
                            decoration: BoxDecoration(
                              color: Theme.of(context).scaffoldBackgroundColor,
                              border: Border.all(color: Theme.of(context).scaffoldBackgroundColor,width: 5),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(20),
                                topRight: Radius.circular(20),
                              ),
                            ),
                          ),

                        ],
                      ),
                    ),
                  flexibleSpace: FlexibleSpaceBar(
                      background: CarouselSlider.builder(
                          itemCount: detailProvider
                              .detailModel.profileinfo!.profileImages!.length,
                          itemBuilder: (BuildContext context, int itemIndex,
                              int pageViewIndex) {
                            return Container(
                              height: MediaQuery.of(context).size.height / 2,
                              width: MediaQuery.of(context).size.width,
                              decoration: BoxDecoration(
                                image: DecorationImage(
                                    image: NetworkImage("${Config.baseUrl}${detailProvider.detailModel.profileinfo!.profileImages![itemIndex]}"),
                                    fit: BoxFit.cover
                                ),
                              ),
                            );
                          },
                          options: CarouselOptions(
                              viewportFraction: 1,
                              height: MediaQuery.of(context).size.height / 2,
                              autoPlay:detailProvider.detailModel.profileinfo!.profileImages!.length > 1 ? true : false,
                              enableInfiniteScroll:detailProvider.detailModel.profileinfo!.profileImages!.length > 1 ? true : false,
                              onPageChanged: (i, r) {
                                detailProvider.updateSlider(i);
                              }
                             )
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                "${detailProvider.detailModel.profileinfo!.profileName} (${detailProvider.detailModel.profileinfo!.profileAge})",
                                style: Theme.of(context).textTheme.headlineSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(width: 10,),
                              detailProvider.detailModel.profileinfo!.isVerify == "0" ? const Padding(
                                padding: EdgeInsets.only(top: 4.0),
                                child: Image(image: AssetImage("assets/icons/newverfy.png"),height: 22,width: 22,),
                              ) : detailProvider.detailModel.profileinfo!.isVerify == "2" ? const Padding(
                                padding: EdgeInsets.only(top: 4.0),
                                child: Image(image: AssetImage("assets/icons/approveicon.png"),height: 22,width: 22,),
                              ) : const SizedBox()
                            ],
                          ),
                          Text(
                            detailProvider.detailModel.profileinfo!.profileBio ??
                                "",
                            style: Theme.of(context).textTheme.bodyMedium!,
                          ),
                          const SizedBox(
                            height: 15,
                          ),
                          Text(
                            AppLocalizations.of(context)?.translate("Interests") ?? "Interests",
                            style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 20),
                          ),
                          const SizBoxH(size: 0.02),
                          Wrap(
                            spacing: 13,
                            runSpacing: 13,
                            children: [
                              for (int a = 0; a < detailProvider.detailModel.profileinfo!.interestList!.length; a++)
                                Builder(builder: (context) {
                                  InterestListElement data = detailProvider.detailModel.profileinfo!.interestList![a];
                                  return InkWell(
                                    onTap: () {

                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                          color: Theme.of(context).cardColor,
                                          borderRadius:
                                              BorderRadius.circular(40),
                                          border: Border.all(
                                              color: Theme.of(context).dividerTheme.color!)),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(data.title.toString(), style: Theme.of(context).textTheme.bodySmall!),
                                          const SizedBox(
                                            width: 5,
                                          ),
                                          Image.network(
                                            "${Config.baseUrl}${data.img}",
                                            height: 24,
                                            width: 24,
                                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                          )
                                        ],
                                      ),
                                    ),
                                  );
                                })
                            ],
                          ),

                          const SizBoxH(size: 0.03),

                          Text(
                            AppLocalizations.of(context)?.translate("Languages I Know") ?? "Languages I Know",
                            style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 20),
                          ),

                          const SizBoxH(size: 0.02),

                          Wrap(
                            spacing: 13,
                            runSpacing: 13,
                            children: [
                              for (int a = 0; a < detailProvider.detailModel.profileinfo!.languageList!.length; a++)
                              Builder(
                                    builder: (context) {
                                    InterestListElement data = detailProvider.detailModel.profileinfo!.languageList![a];

                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(40), border: Border.all(color: Theme.of(context).dividerTheme.color!)),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [

                                        Text(data.title.toString(),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall!
                                                ),

                                        const SizedBox(
                                          width: 5,
                                        ),

                                        Image.network(
                                          "${Config.baseUrl}${data.img}",
                                          height: 24,
                                          width: 24,
                                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                                        )

                                      ],
                                    ),
                                  );

                                })
                            ],
                          ),

                          const SizBoxH(size: 0.03),
                          Text(
                            AppLocalizations.of(context)?.translate("Relationship Goals") ?? "Relationship Goals",
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall!
                                .copyWith(fontSize: 20),
                          ),
                          const SizBoxH(size: 0.02),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                                color: Theme.of(context).cardColor,
                                borderRadius: BorderRadius.circular(40),
                                border: Border.all(color: Theme.of(context).dividerTheme.color!)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(detailProvider.detailModel.profileinfo!.relationTitle ?? "",
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall!
                                        ),
                              ],
                            ),
                          ),

                          const SizBoxH(size: 0.03),
                          Text(
                            AppLocalizations.of(context)?.translate("Religion") ?? "Religion",
                            style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 20),
                          ),
                          const SizBoxH(size: 0.02),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                                color: Theme.of(context).cardColor,
                                borderRadius: BorderRadius.circular(40),
                                border: Border.all(color: Theme.of(context).dividerTheme.color!)
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                    detailProvider.detailModel.profileinfo!
                                            .religionTitle ??
                                        "",
                                    style: Theme.of(context).textTheme.bodySmall!),
                              ],
                            ),
                          ),
                          const SizBoxH(size: 0.03),
                          if ((detailProvider.detailModel.profileinfo?.height ?? "")
                              .toString()
                              .trim()
                              .isNotEmpty)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  AppLocalizations.of(context)?.translate("Height") ?? "Height",
                                  style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 20),
                                ),
                                const SizBoxH(size: 0.01),
                                Text(
                                  "${detailProvider.detailModel.profileinfo!.height.toString().trim()} cm",
                                  style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 18),
                                ),
                                const SizBoxH(size: 0.03),
                              ],
                            ),
                          const SizedBox(height: 110),
                        ],
                      ),
                    ),
                  ),
                ],
    ));
  }
}
