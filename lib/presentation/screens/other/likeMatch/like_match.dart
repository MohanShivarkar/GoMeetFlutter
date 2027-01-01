import 'package:carousel_slider/carousel_slider.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/presentation/firebase/chat_page.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/other/likeMatch/likematch_provider.dart';
import 'package:dating/presentation/widgets/main_button.dart';
import 'package:dating/presentation/widgets/other_widget.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import '../../../../language/localization/app_localization.dart';
import '../../BottomNavBar/home_screen.dart';

class LikeMatchScreen extends StatefulWidget {
  static const String likeMatchScreenRoute = "/likeMatchScreen";
  const LikeMatchScreen({Key? key}) : super(key: key);

  @override
  State<LikeMatchScreen> createState() => _LikeMatchScreenState();
}

class _LikeMatchScreenState extends State<LikeMatchScreen> with TickerProviderStateMixin {
  late LikeMatchProvider likeMatchProvider;
  late AnimationController controller;

  @override
  void initState() {
    super.initState();
    likeMatchProvider = Provider.of<LikeMatchProvider>(context,listen: false);
    controller = AnimationController(vsync: this);
    if(likeMatchProvider.isHome && likeMatchProvider.likeMatchData.isNotEmpty){
      likeMatchProvider.profileViewApi(uid: Provider.of<HomeProvider>(context,listen: false).uid, profileId: likeMatchProvider.likeMatchData.first.profileId);
    }
  }

  @override
  dispose() {
    controller.dispose();
    likeMatchProvider.likeMatchData.clear();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    likeMatchProvider = Provider.of<LikeMatchProvider>(context);
    return Scaffold(
      appBar: AppBar(leading: const BackButtons(),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,),
      body: likeMatchProvider.likeMatchData.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppLocalizations.of(context)?.translate("No match selected.") ??
                          "No match selected.",
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 16),
                    MainButton(
                      title: AppLocalizations.of(context)?.translate("Keep Swiping") ??
                          "Keep Swiping",
                      onTap: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
        alignment: Alignment.center,
        children: [
          Lottie.asset("assets/Image/multiheart.json",controller: controller,
            repeat: true,
            delegates: LottieDelegates(
              values: [
                ValueDelegate.color(
                  const ['**', 'Red Heart Comp 1', '**'],
                  value: AppColors.appColor,
                ),
              ],
            ),
            onLoaded: (p0) {
            controller..duration = const Duration(milliseconds: 4500)..forward().then((value) {
              controller.repeat();
            });
          },),
          Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(flex: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                child: RichText(
                    textAlign: TextAlign.center,
                    text: TextSpan(
                        children: [
                  TextSpan(text: AppLocalizations.of(context)?.translate("You and ") ?? "You and ",style: Theme.of(context).textTheme.headlineSmall!.copyWith(color:AppColors.appColor,fontSize: 25)),
                  TextSpan(text: "${likeMatchProvider.likeMatchData[likeMatchProvider.interIndex].profileName}",style: Theme.of(context).textTheme.headlineSmall!.copyWith(color:AppColors.appColor.withOpacity(0.5),fontSize: 25)),
                  TextSpan(text: AppLocalizations.of(context)?.translate(" liked each other!") ?? " liked each other!",style: Theme.of(context).textTheme.headlineSmall!.copyWith(color:AppColors.appColor,fontSize: 25)),
                ])),
              ),
              const Spacer(flex: 3),
              Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [

                  CarouselSlider(
                      items: [
                        for(int a =0; a<likeMatchProvider.likeMatchData.length; a++)
                        Row(
                        children: [const SizedBox(width: 12,),
                         Expanded(
                          child: Container(
                            height: MediaQuery.of(context).size.height * 0.27,
                            decoration:  BoxDecoration(
                              border: Border.all(color: AppColors.appColor,width: 8),
                              color: Theme.of(context).cardColor,
                              image: DecorationImage(
                                image: NetworkImage("${Config.baseUrl}${Provider.of<HomeProvider>(context).userlocalDataOrNull?.userLogin?.otherPic?.toString().split("\$;").first ?? ''}"),
                                onError: (_, __) {},
                                fit: BoxFit.cover,
                              ),
                              borderRadius: const BorderRadius.only(topLeft: Radius.circular(80),bottomLeft: Radius.circular(80),topRight: Radius.circular(80)),
                            ),
                          ),
                         ),
                        const SizedBox(width: 10,),
                        Expanded(
                          child: Container(
                            height: MediaQuery.of(context).size.height * 0.25,
                            decoration:  BoxDecoration(
                              color: Theme.of(context).cardColor,
                              image: likeMatchProvider.likeMatchData[likeMatchProvider.interIndex].profileImages.isNotEmpty
                                  ? DecorationImage(
                                      image: NetworkImage("${Config.baseUrl}${likeMatchProvider.likeMatchData[likeMatchProvider.interIndex].profileImages.first}"),
                                      onError: (_, __) {},
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                              borderRadius: const BorderRadius.only(topLeft: Radius.circular(80),bottomRight: Radius.circular(80),topRight: Radius.circular(80)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12,),
                          ],
                        ),
                      ],
                      options: CarouselOptions(
                        enableInfiniteScroll:  likeMatchProvider.likeMatchData.length ==1 ? false : true,
                        onPageChanged: (i, r) {

                          if(likeMatchProvider.isHome){
                            likeMatchProvider.profileViewApi(uid: Provider.of<HomeProvider>(context,listen: false).uid, profileId: likeMatchProvider.likeMatchData[i].profileId);
                          }

                          likeMatchProvider.upDateinnerindex(i);

                      },
                      viewportFraction: 1,
                      autoPlay: true
                  )),

                  Container(
                    height: 80,
                    width: 80,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xff4B164C),
                    ),
                    child: Center(
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [

                          SizedBox(
                            height: 50,
                            width: 50,
                            child: CircularProgressIndicator(
                                backgroundColor: AppColors.appColor.withOpacity(0.5),
                                valueColor: AlwaysStoppedAnimation(AppColors.appColor),
                                value: ((double.tryParse(likeMatchProvider.likeMatchData[likeMatchProvider.interIndex].matchRatio.toString()) ?? 0) / 100.0).clamp(0.0, 1.0)),
                          ),

                          Text(
                            "${likeMatchProvider.likeMatchData[likeMatchProvider.interIndex].matchRatio.toString().split(".").first}%",
                            style: Theme.of(context).textTheme.bodySmall!.copyWith(color: Colors.white,fontWeight: FontWeight.w800),
                          ),

                        ],
                      ),
                    ),
                  ),

                  likeMatchProvider.likeMatchData.length == 1 ?
                  const SizedBox() :
                  Positioned(
                    bottom: -30,
                    child : SizedBox(
                      height: 25,
                      width: MediaQuery.of(context).size.width,
                      child: Row(
                        mainAxisAlignment:
                        MainAxisAlignment.center,
                        children: [
                          ...List.generate(
                                likeMatchProvider.likeMatchData.length,
                                (index) {
                                return Indicator(
                                  isActive: likeMatchProvider.interIndex == index ? true : false,
                                );
                             },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              const Spacer(flex: 3),
               Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12.0),
                child: Column(
                  children: [
                    MainButton(title: AppLocalizations.of(context)?.translate("Send a message") ?? "Send a message",iconpath: "assets/icons/chattingIcon.svg",onTap: () {
                      final items = likeMatchProvider.likeMatchData;
                      if (items.isEmpty) {
                        Navigator.pop(context);
                        return;
                      }
                      final safeIdx = likeMatchProvider.interIndex.clamp(0, items.length - 1);
                      final match = items[safeIdx];
                      final profileId = match.profileId;
                      final profileName = match.profileName;
                      final proPic = match.profileImages.isNotEmpty ? match.profileImages.first : '';
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChattingPage(
                            resiverUserId: profileId,
                            resiverUseremail: profileName,
                            proPic: proPic,
                          ),
                        ),
                      );
                    },),
                    const SizedBox(height: 10,),
                    MainButton(title: AppLocalizations.of(context)?.translate("Keep Swiping") ?? "Keep Swiping",iconpath: "assets/icons/swiping.svg",onTap: () {
                      Navigator.pop(context);
                    },),
                  ],
                ),
              ),

              const Spacer(flex: 2),
            ],
          ),
        ],
      ),
    );
  }
}
