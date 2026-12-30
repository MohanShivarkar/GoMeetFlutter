// ignore_for_file: avoid_print, prefer_typing_uninitialized_variables

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/language/localization/app_localization.dart';
import 'package:dating/presentation/firebase/call_signal_helper.dart';
import 'package:dating/presentation/firebase/chat_service.dart';
import 'package:dating/presentation/firebase/chatting_provider.dart';
import 'package:dating/presentation/firebase/videocall_screen.dart';
import 'package:dating/presentation/screens/AudioCall/audio_callingscreen.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/other/premium/premium.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/web_call_helper.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart' as emoji;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import '../../EMOJICODE.dart';
import '../../Logic/cubits/Home_cubit/home_cubit.dart';
import '../../Logic/cubits/Home_cubit/homestate.dart';
import '../../core/config.dart';
import '../../core/app_route_observer.dart';
import '../../core/ui.dart';
import '../../data/localdatabase.dart';
import '../../data/models/usermodel.dart';
import '../screens/BottomNavBar/bottombar.dart';
import '../screens/BottomNavBar/home_screen.dart';
import '../screens/other/premium/premium_provider.dart';
import '../screens/other/profileAbout/detailprovider.dart';
import '../screens/other/profileAbout/detailscreen.dart';
import '../screens/other/profileScreen/profile_provider.dart';
import 'package:flutter/foundation.dart' as foundation;
import '../../core/app_download_helper.dart';

import '../widgets/main_button.dart';
import '../widgets/other_widget.dart';

class ChattingPage extends StatefulWidget {
  static String? activeChatUserId;
  final String resiverUserId;
  final String resiverUseremail;
  final String proPic;
  final Map<String, dynamic>? userData;
   ChattingPage({super.key, required this.resiverUserId, required this.resiverUseremail, required this.proPic, this.userData,});

  @override
  State<ChattingPage> createState() => _ChattingPageState();
}

class _ChattingPageState extends State<ChattingPage> with RouteAware {
  late ChattingProvider chattingProvider;
  late PremiumProvider premiumProvider;
  late DetailProvider detailProvider;
  late HomeProvider homeProvider;
  late ChatServices chatService;
  String? _currentChatUserId;
  PageRoute<dynamic>? _observedRoute;

  @override
  void initState() {
    super.initState();
    ChattingPage.activeChatUserId = widget.resiverUserId.toString();
    print("+++++++++++++RRRRRRR++++++++++++++++++++++${widget.resiverUserId}");
    print("-------------SSSSSSS-----------------------------${Provider.of<HomeProvider>(context, listen: false).uid}");
    chattingProvider = Provider.of<ChattingProvider>(context, listen: false);
    detailProvider = Provider.of<DetailProvider>(context, listen: false);
    chatService = Provider.of<ChatServices>(context, listen: false);

    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    homeProvider = homeProv;
    String myUid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? "").toString();

    if (myUid.isNotEmpty) {
      chattingProvider.updateUid(myUid);
      unawaited(_openConversation(myUid));
    } else {
      unawaited(() async {
        try {
          final raw = await Preferences.fetchUserDetails();
          if (raw.isEmpty) {
            throw StateError('No signed-in user is available for chat.');
          }
          final userModel = userModelFromJson(raw);
          final fetchedId = (userModel.userLogin?.id ?? '').toString();
          if (fetchedId.isEmpty) {
            throw StateError('The signed-in user has no user ID.');
          }
          homeProv.uid = fetchedId;
          homeProv.userlocalData = userModel;
          chattingProvider.updateUid(fetchedId);
          await _openConversation(fetchedId);
        } catch (error) {
          debugPrint('Unable to initialize the conversation: $error');
          if (mounted) {
            Provider.of<ChatServices>(context, listen: false).reportInitializationError(error);
          }
        }
      }());
    }

    chattingProvider.getblockklisttApi(context);
    chattingProvider.isMeassageAvalable(widget.resiverUserId.toString());
    if (myUid.isNotEmpty) {
      Provider.of<PremiumProvider>(context, listen: false)
          .planDataApi(context, myUid);
    }

    _focusNode = FocusNode();
    final fontSize = 24 * (isApple ? 1.2 : 1.0);
    _textStyle = emoji.DefaultEmojiTextStyle.copyWith(
      fontSize: fontSize,
    );

    if (chattingProvider.controller is! emoji.EmojiTextEditingController) {
      chattingProvider.controller.dispose();
      chattingProvider.controller =
          emoji.EmojiTextEditingController(emojiTextStyle: _textStyle);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _observedRoute) {
      if (_observedRoute != null) {
        appRouteObserver.unsubscribe(this);
      }
      _observedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPushNext() {
    if (ChattingPage.activeChatUserId == widget.resiverUserId.toString()) {
      ChattingPage.activeChatUserId = null;
    }
    final userId = _currentChatUserId;
    if (userId != null) {
      unawaited(
        chatService.stopListening(
          userId: userId,
          otherUserId: widget.resiverUserId,
        ),
      );
    }
  }

  @override
  void didPopNext() {
    ChattingPage.activeChatUserId = widget.resiverUserId.toString();
    final userId = _currentChatUserId;
    if (userId != null) {
      unawaited(_openConversation(userId));
    }
  }

  Future<void> _openConversation(String userId) async {
    _currentChatUserId = userId;
    try {
      // Subscribe first so cached/existing messages load immediately even when
      // offline or on slow connections; sync room metadata non-blockingly.
      await chatService.getMessageNew(
        userId: userId,
        otherUserId: widget.resiverUserId,
      );
      unawaited(
        chatService
            .createOrGetConversation(
              userId: userId,
              otherUserId: widget.resiverUserId,
              userName: homeProviderName,
              userPic: homeProviderPic,
              otherUserName: widget.resiverUseremail,
              otherUserPic: ChatServices.firstProfileImage(widget.proPic),
            )
            .catchError((Object error) {
          debugPrint('Non-fatal conversation metadata sync error: $error');
          return '';
        }),
      );
    } catch (error) {
      debugPrint('Unable to open the conversation: $error');
      if (mounted) {
        chatService.reportInitializationError(error);
      }
    }
  }

  String get homeProviderName =>
      homeProvider.userlocalDataOrNull?.userLogin?.name ?? 'User';
  String get homeProviderPic => ChatServices.firstProfileImage(
        homeProvider.userlocalDataOrNull?.userLogin?.otherPic ??
            homeProvider.userlocalDataOrNull?.userLogin?.profilePic?.toString(),
      );

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    chattingProvider.cancelVoiceRecording();
    chattingProvider.stopAllAudio();
    chattingProvider.cancelEditingMessage(silent: true);
    if (ChattingPage.activeChatUserId == widget.resiverUserId.toString()) {
      ChattingPage.activeChatUserId = null;
    }
    if (_currentChatUserId != null) {
      unawaited(
        chatService.stopListening(
          userId: _currentChatUserId!,
          otherUserId: widget.resiverUserId,
        ),
      );
    }
    _focusNode.dispose();
    super.dispose();
  }

  void _showDownloadAppDialog(BuildContext context, String callType) {
    AppDownloadHelper.showInstallDialog(context);
  }

  var selectedRadioTile;
  String rejectmsg = "";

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

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  late final FocusNode _focusNode;
  late final TextStyle _textStyle;
  final bool isApple = [TargetPlatform.iOS, TargetPlatform.macOS].contains(foundation.defaultTargetPlatform);
  bool _emojiShowing = false;

 int sum1 = 0;

  @override
  Widget build(BuildContext context) {
    chattingProvider = Provider.of<ChattingProvider>(context);
    premiumProvider = Provider.of<PremiumProvider>(context);
    detailProvider = Provider.of<DetailProvider>(context);
   homeProvider = Provider.of<HomeProvider>(context);
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: appbar(
          proPic: widget.proPic,
          resiverUseremail: widget.resiverUseremail,
          resiverUserId: widget.resiverUserId,
          context: context
      ),
      body: BlocBuilder<HomePageCubit, HomePageStates>(
          builder: (context, state){
            final blockModel = chattingProvider.getblockListApi;
            final blockedUids = blockModel?.blockedUids ?? const <String>{};
            final targetIdStr = widget.resiverUserId.toString();
            final isBlocked = blockedUids.contains(targetIdStr);
            final blockedByMe = (blockModel?.blockByMe ?? const <String>[])
                .map((e) => e.toString())
                .contains(targetIdStr);
            final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
            return Container(
                color: isDarkTheme ? const Color(0xFF13111C) : const Color(0xFFF7F3F8),
                child: Stack(
                alignment: Alignment.center,
                children: [
                  Column(
                    children: [
                      Expanded(
                        child: chattingProvider.buildMessageList(
                          context: context,
                          resiverUserId: widget.resiverUserId.toString(),
                          focusNode: _focusNode,
                        ),
                      ),
                      if (isBlocked)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          color: Theme.of(context).cardColor,
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  blockedByMe
                                      ? "You blocked this user. Unblock to message or call again."
                                      : (AppLocalizations.of(context)?.translate("You cannot send messages to this user.") ??
                                          "You cannot send messages to this user."),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              if (blockedByMe) ...[
                                const SizedBox(width: 10),
                                ElevatedButton(
                                  onPressed: () async {
                                    final profProv = Provider.of<ProfileProvider>(context, listen: false);
                                    await profProv.unblockApi(
                                      context: context,
                                      profileblock: targetIdStr,
                                    );
                                    if (!mounted) return;
                                    await chattingProvider.getblockklisttApi(context);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.appColor,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                  ),
                                  child: const Text("Unblock", style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                ),
                              ],
                            ],
                          ),
                        )
                      else
                      chattingProvider.buildMessageInpurt(
                        resiverUserId: widget.resiverUserId,
                        receiverName: widget.resiverUseremail,
                        receiverPic: ChatServices.firstProfileImage(widget.proPic),
                        context: context,
                        ontap: () {
                        setState(() {
                          _emojiShowing = !_emojiShowing;
                          if (!_emojiShowing) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              _focusNode.requestFocus();
                            });
                          } else {
                            _focusNode.unfocus();
                          }
                        });

                      },
                        focusnodee: _focusNode,
                        icon: Icon(
                        _emojiShowing
                            ? Icons.keyboard
                            : Icons.emoji_emotions_outlined,
                        color: secondaryColor,
                        size: 30,
                      ),
                        images: "assets/icons/gifticon.svg",
                        ontap1: () {
                          if (state is! HomeCompleteState) {
                            Fluttertoast.showToast(
                              msg: AppLocalizations.of(context)?.translate("Loading gifts...") ?? "Loading gifts...",
                            );
                            return;
                          }


                          selectedItems.clear();
                          coinlist.clear();
                          imagelist.clear();
                          sum1 = 0;

                          showModalBottomSheet(
                            context: context,
                            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height - 350),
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
                                        mainAxisAlignment: MainAxisAlignment.center,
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

                                              homeProvider.giftbuyApi(context: context,coin: sum1.toString(), receiver_id: "${widget.resiverUserId}", gift_img: imagelist.join(",")).then((value) {
                                                Navigator.pop(context);
                                                if (value != null && value['Result'] == 'true') {
                                                  sum1 == 0 ?
                                                  state.homeData.coin = state.homeData.coin
                                                      : state.homeData.coin = value['coin'];

                                                  // Send gift message to chat room
                                                  try {
                                                    Provider.of<ChatServices>(context, listen: false).sendMessage(
                                                      receiverId: widget.resiverUserId.toString(),
                                                      receiverName: widget.resiverUseremail,
                                                      receiverPic: ChatServices.firstProfileImage(widget.proPic),
                                                      messeage: "🎁 Sent a gift",
                                                      context: context,
                                                    );
                                                  } catch (_) {}

                                                  selectedItems.clear();
                                                  imagelist.clear();
                                                  coinlist.clear();
                                                  sum1 = 0;

                                                  showModalBottomSheet(
                                                    context: context,
                                                    constraints: const BoxConstraints(maxHeight: 280),
                                                    isScrollControlled: true,
                                                    builder: (bottomSheetContext) {
                                                      Timer(const Duration(milliseconds: 2200), () {
                                                        if (bottomSheetContext.mounted) {
                                                          Navigator.pop(bottomSheetContext);
                                                        }
                                                      });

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
                                                                          borderRadius: BorderRadius.circular(10)
                                                                      ),
                                                                    ),
                                                                    const Spacer(),
                                                                  ],
                                                                ),
                                                                const SizedBox(height: 25,),
                                                                Row(
                                                                  children: [
                                                                    const Spacer(),
                                                                    Lottie.asset("assets/lottie/giftsend.json",height: 90, repeat: false),
                                                                    const Spacer(),
                                                                  ],
                                                                ),
                                                                const SizedBox(height: 15,),
                                                                Text("You've sent a gift to ${widget.resiverUseremail}",style: Theme.of(context).textTheme.bodyLarge!.copyWith(fontWeight: FontWeight.bold),),
                                                                const SizedBox(height: 15,),
                                                                InkWell(
                                                                  onTap: () {
                                                                    Navigator.pop(bottomSheetContext);
                                                                  },
                                                                  child: Container(
                                                                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
                                                                    decoration: BoxDecoration(
                                                                      color: AppColors.appColor,
                                                                      borderRadius: BorderRadius.circular(20),
                                                                    ),
                                                                    child: const Text("Done", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                  );
                                                }
                                              });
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
                                              shrinkWrap: true,
                                              itemCount: homeProvider.giftListApiModel.giftlist.length,
                                              itemBuilder: (context, a) {
                                                return InkWell(
                                                  onTap: () {
                                                    setState((){


                                                      if(state.homeData.coin == "0"){

                                                        if(homeProvider.giftListApiModel.giftlist[a].price == "0"){

                                                          if (selectedItems.contains(a)){
                                                            coinlist.remove(homeProvider.giftListApiModel.giftlist[a].price);
                                                            imagelist.remove(homeProvider.giftListApiModel.giftlist[a].img);
                                                            sum1 -= int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                            selectedItems.remove(a);
                                                          } else {
                                                            coinlist.add(homeProvider.giftListApiModel.giftlist[a].price);
                                                            imagelist.add(homeProvider.giftListApiModel.giftlist[a].img);
                                                            sum1 += int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                            selectedItems.add(a);
                                                          }

                                                        }else{
                                                          Fluttertoast.showToast(msg: AppLocalizations.of(context)?.translate("Insufficient coins in wallet") ?? "Insufficient coins in wallet");
                                                        }

                                                      }
                                                      else{
                                                        if (selectedItems.contains(a)){
                                                          coinlist.remove(homeProvider.giftListApiModel.giftlist[a].price);
                                                          imagelist.remove(homeProvider.giftListApiModel.giftlist[a].img);
                                                          sum1 -= int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                          selectedItems.remove(a);
                                                          print("+++++:-- ${sum1}");
                                                        } else {
                                                          coinlist.add(homeProvider.giftListApiModel.giftlist[a].price);
                                                          imagelist.add(homeProvider.giftListApiModel.giftlist[a].img);
                                                          int temp = 0;
                                                          temp= sum1 + int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                          if(temp > int.parse(state.homeData.coin.toString())){
                                                            // Fluttertoast.showToast(msg: "Insufficient coins in wallet");
                                                            Fluttertoast.showToast(msg: AppLocalizations.of(context)?.translate("Insufficient coins in wallet") ?? "Insufficient coins in wallet");
                                                          }else{
                                                            sum1 += int.parse(homeProvider.giftListApiModel.giftlist[a].price);
                                                            selectedItems.add(a);
                                                            print("+++++:-- ${sum1}");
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
                                                            Image(image: NetworkImage("${Config.baseUrl}${homeProvider.giftListApiModel.giftlist[a].img}"),height: 40),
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
                                          SizedBox(height: 50,),

                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },);
                            },
                          );


                        },
                      ),
                      emjiui(),
                    ],
                  ),
                  chattingProvider.isLoading
                      ? CircularProgressIndicator(color: AppColors.appColor)
                      : const SizedBox(),
                ],
              ),
            );
          }
      ),
    );
  }

  Future<void> _checkPresenceAndCall({
    required BuildContext context,
    required String myUid,
    required String myName,
    required String myPic,
    required String targetUid,
    required String targetName,
    required String callType,
  }) async {
    final blockedUids = chattingProvider.getblockListApi?.blockedUids ?? const <String>{};
    if (blockedUids.contains(targetUid.trim())) {
      Fluttertoast.showToast(msg: "You cannot call this user.");
      return;
    }
    if (myUid.trim().isEmpty || targetUid.trim().isEmpty || myUid.trim() == targetUid.trim()) {
      Fluttertoast.showToast(msg: "Unable to start call right now.");
      return;
    }
    chattingProvider.updateIsLoading(true);
    try {
      // 1. Check receiver's live presence (requires recent heartbeat within 65s)
      bool isReceiverOnline = false;
      try {
        final presenceSnap = await FirebaseFirestore.instance.collection("datingUser").doc(targetUid).get();
        if (presenceSnap.exists && presenceSnap.data() != null) {
          isReceiverOnline = _isUserActiveOnline(presenceSnap.data());
        }
      } catch (e) {
        print("Presence check error: $e");
      }

      final String channelId = CallSignalHelper.channelIdFor(myUid, targetUid);

      // 2. Always notify the recipient via server-side push (background/mobile/web)
      unawaited(
        chattingProvider.dispatchServerPush(
          context: context,
          receiverId: targetUid,
          type: callType == "video" ? "video_call" : "audio_call",
          title: "Incoming ${callType == "video" ? "Video" : "Audio"} Call",
          body: "$myName is calling you",
          channelId: channelId,
        ),
      );

      // 3. If receiver is online, proceed to direct Agora call.
      // IMPORTANT: Set isVc/isAudio active BEFORE writing user_calls so the
      // receiver never reads stale `isVc: false` from a previous call.
      if (isReceiverOnline) {
        if (callType == "video") {
          await isvc(channelId, true);
        } else {
          await isAudio(channelId, null);
        }

        await FirebaseFirestore.instance.collection("user_calls").doc(targetUid).set(
          CallSignalHelper.buildInvitePayload(
            channelId: channelId,
            callerId: myUid,
            callerName: myName,
            callerPic: myPic,
            callType: callType,
          ),
        );

        if (callType == "video") {
          if (!mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (c) => VideoCall(
                channel: channelId,
                targetUid: targetUid,
                isCaller: true,
                callerId: myUid,
                callerName: myName,
                callerPic: myPic,
                targetName: targetName,
                targetPic: ChatServices.firstProfileImage(widget.proPic),
              ),
            ),
          );
        } else {
          if (!mounted) return;
          final callUserData = {
            "id": targetUid,
            "receiverId": targetUid,
            "name": targetName,
            "senderName": targetName,
            "pro_pic": ChatServices.firstProfileImage(widget.proPic),
            "propic": ChatServices.firstProfileImage(widget.proPic),
            "isCaller": true,
            "callerId": myUid,
            "callerName": myName,
            "callerPic": myPic,
            "targetName": targetName,
            "targetPic": ChatServices.firstProfileImage(widget.proPic),
          };
          Navigator.push(context, MaterialPageRoute(builder: (c) => AudioCallingScreen(userData: callUserData, channel: channelId)));
        }
        return;
      }

      // 3. If receiver is offline / away, prepare WhatsApp alert
      chattingProvider.updateIsLoading(false);
      String whatsappLink = "";
      try {
        final res = await Api().sendRequest.post(
          "${Config.baseUrlApi}/notify_call_whatsapp.php",
          data: {
            "caller_uid": myUid,
            "target_uid": targetUid,
            "caller_name": myName,
            "call_type": callType,
            "channel_id": channelId,
          },
        );
        if (res.data is Map && res.data["Result"] == "true" && res.data["whatsapp_link"] != null) {
          whatsappLink = res.data["whatsapp_link"].toString();
        }
      } catch (e) {
        print("Failed to fetch WhatsApp notify link: $e");
      }

      // 4. Show friendly away dialog with 1-tap WhatsApp button
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: const Color(0xFF1E2428),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: Colors.white.withOpacity(0.12)),
          ),
          contentPadding: const EdgeInsets.all(22),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.phone_paused_rounded, color: Colors.amber, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  "$targetName is Away",
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                ),
              ),
              IconButton(
                tooltip: 'Close',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.close_rounded, color: Colors.white70),
                onPressed: () => Navigator.pop(dialogCtx),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "$targetName is currently offline. A push notification has already been sent to their device.",
                style: const TextStyle(fontSize: 14, color: Colors.white70, height: 1.4),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF00A884).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF00A884).withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.mark_chat_unread_rounded, color: Color(0xFF00A884), size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        whatsappLink.isNotEmpty
                            ? "Tap below to open WhatsApp with a pre-filled call link and start ringing them in LoveCloud."
                            : "WhatsApp number is unavailable for this user. You can still ring them directly below.",
                        style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (whatsappLink.isNotEmpty)
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      Navigator.pop(dialogCtx);
                      // Open WhatsApp synchronously within user gesture so mobile browsers do not block it.
                      WebCallHelper.openUrl(whatsappLink);
                      try {
                        if (callType == "video") {
                          await isvc(channelId, true);
                        } else {
                          await isAudio(channelId, null);
                        }
                        await FirebaseFirestore.instance.collection("user_calls").doc(targetUid).set(
                          CallSignalHelper.buildInvitePayload(
                            channelId: channelId,
                            callerId: myUid,
                            callerName: myName,
                            callerPic: myPic,
                            callType: callType,
                          ),
                        );
                        if (!mounted) return;
                        if (callType == "video") {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (c) => VideoCall(
                                channel: channelId,
                                targetUid: targetUid,
                                isCaller: true,
                                callerId: myUid,
                                callerName: myName,
                                callerPic: myPic,
                                targetName: targetName,
                                targetPic: ChatServices.firstProfileImage(widget.proPic),
                              ),
                            ),
                          );
                        } else {
                          final callUserData = {
                            "id": targetUid,
                            "receiverId": targetUid,
                            "name": targetName,
                            "senderName": targetName,
                            "pro_pic": ChatServices.firstProfileImage(widget.proPic),
                            "propic": ChatServices.firstProfileImage(widget.proPic),
                            "isCaller": true,
                            "callerId": myUid,
                            "callerName": myName,
                            "callerPic": myPic,
                            "targetName": targetName,
                            "targetPic": ChatServices.firstProfileImage(widget.proPic),
                          };
                          Navigator.push(context, MaterialPageRoute(builder: (c) => AudioCallingScreen(userData: callUserData, channel: channelId)));
                        }
                      } catch (_) {}
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00A884),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                      elevation: 2,
                    ),
                    icon: const Icon(Icons.chat_bubble_rounded, size: 18),
                    label: const Text(
                      "Open WhatsApp & Call",
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(dialogCtx);
                    chattingProvider.updateIsLoading(true);
                    try {
                      if (callType == "video") {
                        await isvc(channelId, true);
                      } else {
                        await isAudio(channelId, null);
                      }
                      await FirebaseFirestore.instance.collection("user_calls").doc(targetUid).set(
                        CallSignalHelper.buildInvitePayload(
                          channelId: channelId,
                          callerId: myUid,
                          callerName: myName,
                          callerPic: myPic,
                          callType: callType,
                        ),
                      );
                      if (callType == "video") {
                        if (!mounted) return;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (c) => VideoCall(
                              channel: channelId,
                              targetUid: targetUid,
                              isCaller: true,
                              callerId: myUid,
                              callerName: myName,
                              callerPic: myPic,
                              targetName: targetName,
                              targetPic: ChatServices.firstProfileImage(widget.proPic),
                            ),
                          ),
                        );
                      } else {
                        if (!mounted) return;
                        final callUserData = {
                          "id": targetUid,
                          "receiverId": targetUid,
                          "name": targetName,
                          "senderName": targetName,
                          "pro_pic": ChatServices.firstProfileImage(widget.proPic),
                          "propic": ChatServices.firstProfileImage(widget.proPic),
                          "isCaller": true,
                          "callerId": myUid,
                          "callerName": myName,
                          "callerPic": myPic,
                          "targetName": targetName,
                          "targetPic": ChatServices.firstProfileImage(widget.proPic),
                        };
                        Navigator.push(context, MaterialPageRoute(builder: (c) => AudioCallingScreen(userData: callUserData, channel: channelId)));
                      }
                    } finally {
                      chattingProvider.updateIsLoading(false);
                    }
                  },
                  icon: const Icon(Icons.ring_volume_rounded, size: 16, color: Colors.white54),
                  label: const Text(
                    "Try Calling Anyway",
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (err) {
      print("Call dispatch error: $err");
      Fluttertoast.showToast(msg: "Call error: ${err.toString()}");
    } finally {
      chattingProvider.updateIsLoading(false);
    }
  }

  static bool _isUserActiveOnline(
    Map<String, dynamic>? data, {
    int maxAgeSeconds = 65,
  }) {
    if (data == null || data['isOnline'] != true) return false;
    final lastActive = data['lastActive'];
    if (lastActive is! Timestamp) return false;
    final diffSeconds = DateTime.now().difference(lastActive.toDate()).inSeconds;
    return diffSeconds <= maxAgeSeconds;
  }

  PreferredSizeWidget appbar({required String resiverUserId,required String resiverUseremail,required String proPic,required context}) {
    return AppBar(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: BackButtons(),
      title: BlocBuilder<HomePageCubit, HomePageStates>(
          builder: (context1, state) {
            final audioVideoEnabled =
                state is HomeCompleteState ? state.homeData.audioVideo != "0" : true;
            final avatarUrl = ChatServices.resolveAvatarUrl(proPic, Config.baseUrl);
            return Row(
                children: [
                  avatarUrl.isEmpty
                      ? const CircleAvatar(
                      backgroundColor: Colors.transparent,
                      radius: 20,
                      backgroundImage: AssetImage(
                        "assets/Image/05.png",
                      ))
                      : CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.transparent,
                      backgroundImage: NetworkImage(avatarUrl),
                      onBackgroundImageError: (_, __) {},
                  ),
                  const SizedBox(width: 10,),
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        Text(
                          resiverUseremail,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),

                        const SizedBox(
                          height: 3,
                        ),

                        StreamBuilder<DocumentSnapshot>(
                          stream: FirebaseFirestore.instance.collection("datingUser").doc(resiverUserId).snapshots(),
                          builder: (ctx, snap) {
                            final uData = snap.hasData && snap.data?.data() is Map<String, dynamic>
                                ? snap.data!.data() as Map<String, dynamic>
                                : null;
                            return StreamBuilder<int>(
                              stream: Stream<int>.periodic(const Duration(seconds: 15), (i) => i),
                              builder: (_, __) {
                                final isOnline = _isUserActiveOnline(uData);
                                return Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: isOnline ? const Color(0xFF00A884) : Colors.grey,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      isOnline ? "Online" : "Offline",
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: isOnline ? const Color(0xFF00A884) : Colors.grey,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            );
                          },
                        ),

                      ],
                    ),
                  ),
                  const Spacer(flex: 2),
                  InkWell(
                      onTap: () async {
                        if (!audioVideoEnabled) {
                          Navigator.pushNamed(context, PremiumScreen.premiumScreenRoute);
                        } else {
                          final homeProv = Provider.of<HomeProvider>(context, listen: false);
                          String myUid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? "").toString();
                          final myName = homeProv.userlocalDataOrNull?.userLogin?.name ?? 'User';
                          final myPic = ChatServices.firstProfileImage(
                            homeProv.userlocalDataOrNull?.userLogin?.otherPic ??
                                homeProv.userlocalDataOrNull?.userLogin?.profilePic?.toString(),
                          );

                          await _checkPresenceAndCall(
                            context: context,
                            myUid: myUid,
                            myName: myName,
                            myPic: myPic,
                            targetUid: resiverUserId,
                            targetName: resiverUseremail,
                            callType: "audio",
                          );
                        }
                      },
                      child: SvgPicture.asset(
                        "assets/icons/Call.svg",
                        height: 25,
                        width: 25,
                        colorFilter: ColorFilter.mode(!audioVideoEnabled ? Theme.of(context).indicatorColor.withOpacity(0.2) : Theme.of(context).indicatorColor, BlendMode.srcIn),
                      )),
                  const Spacer(),
                  InkWell(
                      onTap: () async {
                        if (!audioVideoEnabled) {
                          Navigator.pushNamed(context, PremiumScreen.premiumScreenRoute);
                        } else {
                          final homeProv = Provider.of<HomeProvider>(context, listen: false);
                          String myUid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? "").toString();
                          final myName = homeProv.userlocalDataOrNull?.userLogin?.name ?? 'User';
                          final myPic = ChatServices.firstProfileImage(
                            homeProv.userlocalDataOrNull?.userLogin?.otherPic ??
                                homeProv.userlocalDataOrNull?.userLogin?.profilePic?.toString(),
                          );

                          await _checkPresenceAndCall(
                            context: context,
                            myUid: myUid,
                            myName: myName,
                            myPic: myPic,
                            targetUid: resiverUserId,
                            targetName: resiverUseremail,
                            callType: "video",
                          );
                        }
                      },
                      child: SvgPicture.asset(
                        "assets/icons/Video.svg",
                        height: 25,
                        width: 25,
                        colorFilter: ColorFilter.mode(!audioVideoEnabled ? Theme.of(context).indicatorColor.withOpacity(0.2) : Theme.of(context).indicatorColor, BlendMode.srcIn),
                      )),
                  const Spacer(),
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
                    child: SvgPicture.asset(
                      "assets/icons/More Circle.svg",
                      height: 25,
                      width: 25,
                      colorFilter: ColorFilter.mode(Theme.of(context).indicatorColor, BlendMode.srcIn),
                    ),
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
                                    showDialog<void>(
                                      context: context,
                                      builder: (BuildContext dCtx) => AlertDialog(
                                        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(18),
                                        ),
                                        title: Text(
                                          'Clear Chat?',
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineSmall
                                              ?.copyWith(fontSize: 20),
                                        ),
                                        content: Text(
                                          'This will clear all messages in this conversation from your view. ${widget.resiverUseremail} will still keep their copy.',
                                          style: Theme.of(context).textTheme.bodySmall,
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(dCtx),
                                            child: Text(
                                              AppLocalizations.of(context)?.translate("Cancel") ??
                                                  "Cancel",
                                            ),
                                          ),
                                          ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: AppColors.appColor,
                                              foregroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.circular(20),
                                              ),
                                            ),
                                            onPressed: () async {
                                              Navigator.pop(dCtx);
                                              final myUid = (homeProvider.uid ??
                                                      homeProvider.userlocalDataOrNull?.userLogin?.id ??
                                                      '')
                                                  .toString()
                                                  .trim();
                                              if (myUid.isEmpty) return;
                                              try {
                                                await chatService.clearChatForUser(
                                                  userId: myUid,
                                                  otherUserId: widget.resiverUserId,
                                                );
                                                chattingProvider.cancelEditingMessage();
                                                chattingProvider.cancelReplyingMessage();
                                                Fluttertoast.showToast(msg: 'Chat cleared');
                                              } catch (e) {
                                                debugPrint('Clear chat error: $e');
                                                Fluttertoast.showToast(
                                                  msg: 'Unable to clear chat. Please try again.',
                                                );
                                              }
                                            },
                                            child: const Text('Clear Chat'),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.cleaning_services_outlined,
                                        size: 20,
                                        color: Theme.of(context).indicatorColor,
                                      ),
                                      const SizedBox(width: 10),
                                      Flexible(
                                        child: Text(
                                          'Clear Chat',
                                          style: Theme.of(context).textTheme.bodySmall!,
                                          maxLines: 2,
                                          softWrap: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Divider(color: Colors.grey.withOpacity(0.2)),
                                const SizedBox(height: 10),
                                InkWell(
                                  onTap: () {
                                    Navigator.pop(context);
                                    showDialog<String>(
                                      barrierDismissible: true,
                                      context: context,
                                      builder: (BuildContext dialogCtx) {
                                        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
                                        final dividerCol = Theme.of(dialogCtx).dividerColor.withOpacity(0.35);
                                        return Dialog(
                                          elevation: 0,
                                          insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
                                          backgroundColor: Theme.of(dialogCtx).scaffoldBackgroundColor,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxWidth: 400,
                                              maxHeight: MediaQuery.of(dialogCtx).size.height * 0.82,
                                            ),
                                            child: SingleChildScrollView(
                                              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Row(
                                                    children: [
                                                      const SizedBox(width: 32),
                                                      Expanded(
                                                        child: Text(
                                                          'Block ${widget.resiverUseremail}?',
                                                          textAlign: TextAlign.center,
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: Theme.of(dialogCtx).textTheme.headlineSmall?.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
                                                        ),
                                                      ),
                                                      IconButton(
                                                        tooltip: 'Close',
                                                        padding: EdgeInsets.zero,
                                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                        icon: const Icon(Icons.close_rounded, size: 22),
                                                        onPressed: () => Navigator.pop(dialogCtx),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 6),
                                                  SizedBox(
                                                    height: 110,
                                                    width: 110,
                                                    child: Lottie.asset('assets/lottie/block.json', fit: BoxFit.contain),
                                                  ),
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    "Don't worry — we won't notify ${widget.resiverUseremail}.",
                                                    style: Theme.of(dialogCtx).textTheme.bodySmall,
                                                    textAlign: TextAlign.center,
                                                  ),
                                                  const SizedBox(height: 14),
                                                  Container(
                                                    padding: const EdgeInsets.all(14),
                                                    decoration: BoxDecoration(
                                                      color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.03),
                                                      borderRadius: BorderRadius.circular(16),
                                                      border: Border.all(color: dividerCol),
                                                    ),
                                                    child: Column(
                                                      children: [
                                                        Row(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Icon(Icons.block, color: AppColors.appColor, size: 20),
                                                            const SizedBox(width: 10),
                                                            Expanded(child: Text(AppLocalizations.of(dialogCtx)?.translate("They will not be able to find your profile and send you messages.") ?? "They will not be able to find your profile and send you messages.", style: Theme.of(dialogCtx).textTheme.bodySmall)),
                                                          ],
                                                        ),
                                                        const SizedBox(height: 10),
                                                        Row(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Icon(Icons.notifications_off_outlined, color: AppColors.appColor, size: 20),
                                                            const SizedBox(width: 10),
                                                            Expanded(child: Text(AppLocalizations.of(dialogCtx)?.translate("They will not be notified if you block them.") ?? "They will not be notified if you block them.", style: Theme.of(dialogCtx).textTheme.bodySmall)),
                                                          ],
                                                        ),
                                                        const SizedBox(height: 10),
                                                        Row(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Icon(Icons.settings, color: AppColors.appColor, size: 20),
                                                            const SizedBox(width: 10),
                                                            Expanded(child: Text(AppLocalizations.of(dialogCtx)?.translate("You can unblock them anytime in Settings.") ?? "You can unblock them anytime in Settings.", style: Theme.of(dialogCtx).textTheme.bodySmall)),
                                                          ],
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(height: 20),
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: SizedBox(
                                                          height: 46,
                                                          child: OutlinedButton(
                                                            onPressed: () => Navigator.pop(dialogCtx),
                                                            style: OutlinedButton.styleFrom(
                                                              side: BorderSide(color: AppColors.appColor),
                                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                                                            ),
                                                            child: Text(AppLocalizations.of(dialogCtx)?.translate("Cancel") ?? "Cancel", style: TextStyle(color: AppColors.appColor, fontWeight: FontWeight.w600)),
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: SizedBox(
                                                          height: 46,
                                                          child: ElevatedButton(
                                                            onPressed: () {
                                                              Navigator.pop(dialogCtx);
                                                              detailProvider.profileblockApi(context: this.context, profileblock: widget.resiverUserId).then((blocked) async {
                                                                if (!blocked || !mounted) return;
                                                                await chattingProvider.getblockklisttApi(this.context);
                                                                if (!mounted) return;
                                                                WidgetsBinding.instance.addPostFrameCallback((_) {
                                                                  if (!mounted) return;
                                                                  final nav = Navigator.of(this.context);
                                                                  if (nav.canPop()) {
                                                                    nav.popUntil((route) => route.isFirst);
                                                                  } else {
                                                                    nav.pushAndRemoveUntil(
                                                                      MaterialPageRoute(builder: (_) => const BottomBar()),
                                                                      (route) => false,
                                                                    );
                                                                  }
                                                                });
                                                              });
                                                            },
                                                            style: ElevatedButton.styleFrom(
                                                              elevation: 0,
                                                              backgroundColor: AppColors.appColor,
                                                              foregroundColor: Colors.white,
                                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                                                            ),
                                                            child: Text(AppLocalizations.of(dialogCtx)?.translate("Yes, Block") ?? "Yes, Block", style: const TextStyle(fontWeight: FontWeight.w700)),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      },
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
                                            Text(AppLocalizations.of(context)?.translate("Block") ?? "Block", style: Theme.of(context).textTheme.bodySmall!, maxLines: 2, softWrap: true),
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
                                    selectedRadioTile = null;
                                    rejectmsg = "";
                                    showDialog<String>(
                                      barrierDismissible: true,
                                      context: context,
                                      builder: (BuildContext dialogCtx) => StatefulBuilder(builder: (dialogCtx, setDialogState) {
                                        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
                                        final hasSelection = rejectmsg.trim().isNotEmpty;
                                        return Dialog(
                                          elevation: 0,
                                          insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
                                          backgroundColor: Theme.of(dialogCtx).scaffoldBackgroundColor,
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxWidth: 420,
                                              maxHeight: MediaQuery.of(dialogCtx).size.height * 0.82,
                                            ),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Padding(
                                                  padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
                                                  child: Row(
                                                    children: [
                                                      Container(
                                                        padding: const EdgeInsets.all(8),
                                                        decoration: BoxDecoration(
                                                          color: AppColors.appColor.withOpacity(0.12),
                                                          shape: BoxShape.circle,
                                                        ),
                                                        child: Icon(Icons.flag_outlined, color: AppColors.appColor, size: 20),
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment: CrossAxisAlignment.start,
                                                          children: [
                                                            Text(
                                                              'Report ${widget.resiverUseremail}',
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                              style: Theme.of(dialogCtx).textTheme.headlineSmall?.copyWith(fontSize: 19, fontWeight: FontWeight.w700),
                                                            ),
                                                            const SizedBox(height: 2),
                                                            Text(
                                                              "Your report is anonymous. We won't tell them.",
                                                              style: Theme.of(dialogCtx).textTheme.bodySmall,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      IconButton(
                                                        tooltip: 'Close',
                                                        padding: EdgeInsets.zero,
                                                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                                        icon: const Icon(Icons.close_rounded, size: 22),
                                                        onPressed: () => Navigator.pop(dialogCtx),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Divider(height: 1, color: Theme.of(dialogCtx).dividerColor.withOpacity(0.35)),
                                                Padding(
                                                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                                                  child: Text(
                                                    AppLocalizations.of(dialogCtx)?.translate("Why did you report this user?") ?? "Why are you reporting this user?",
                                                    style: Theme.of(dialogCtx).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                                                  ),
                                                ),
                                                Flexible(
                                                  child: ListView.separated(
                                                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                                                    shrinkWrap: true,
                                                    itemCount: cancelList.length,
                                                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                                                    itemBuilder: (ctx, i) {
                                                      final isSelected = selectedRadioTile == i;
                                                      final label = AppLocalizations.of(dialogCtx)?.translate("${cancelList[i]["title"]}") ?? "${cancelList[i]["title"]}";
                                                      return InkWell(
                                                        borderRadius: BorderRadius.circular(12),
                                                        onTap: () {
                                                          setDialogState(() {
                                                            selectedRadioTile = i;
                                                            rejectmsg = cancelList[i]["title"];
                                                          });
                                                        },
                                                        child: AnimatedContainer(
                                                          duration: const Duration(milliseconds: 150),
                                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                                          decoration: BoxDecoration(
                                                            color: isSelected
                                                                ? AppColors.appColor.withOpacity(isDark ? 0.18 : 0.08)
                                                                : (isDark ? Colors.white.withOpacity(0.03) : Colors.black.withOpacity(0.02)),
                                                            borderRadius: BorderRadius.circular(12),
                                                            border: Border.all(
                                                              color: isSelected
                                                                  ? AppColors.appColor
                                                                  : Theme.of(dialogCtx).dividerColor.withOpacity(0.35),
                                                              width: isSelected ? 1.5 : 1,
                                                            ),
                                                          ),
                                                          child: Row(
                                                            children: [
                                                              Icon(
                                                                isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                                                                color: isSelected ? AppColors.appColor : Colors.grey,
                                                                size: 20,
                                                              ),
                                                              const SizedBox(width: 10),
                                                              Expanded(
                                                                child: Text(
                                                                  label,
                                                                  style: Theme.of(dialogCtx).textTheme.bodyMedium?.copyWith(
                                                                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                                                                      ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ),
                                                Divider(height: 1, color: Theme.of(dialogCtx).dividerColor.withOpacity(0.35)),
                                                Padding(
                                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: SizedBox(
                                                          height: 46,
                                                          child: OutlinedButton(
                                                            onPressed: () => Navigator.pop(dialogCtx),
                                                            style: OutlinedButton.styleFrom(
                                                              side: BorderSide(color: AppColors.appColor),
                                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                                                            ),
                                                            child: Text(
                                                              AppLocalizations.of(dialogCtx)?.translate("Cancel") ?? "Cancel",
                                                              style: TextStyle(color: AppColors.appColor, fontWeight: FontWeight.w600),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: SizedBox(
                                                          height: 46,
                                                          child: ElevatedButton(
                                                            onPressed: () async {
                                                              if (!hasSelection) {
                                                                Fluttertoast.showToast(msg: 'Please select a reason to continue.');
                                                                return;
                                                              }
                                                              Navigator.pop(dialogCtx);
                                                              final reported = await detailProvider.profilereportApi(context: this.context, reportid: widget.resiverUserId, comment: rejectmsg, navigateHome: false);
                                                              if (!reported || !mounted) return;
                                                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                                                if (!mounted) return;
                                                                final nav = Navigator.of(this.context);
                                                                if (nav.canPop()) {
                                                                  nav.popUntil((route) => route.isFirst);
                                                                } else {
                                                                  nav.pushAndRemoveUntil(
                                                                    MaterialPageRoute(builder: (_) => const BottomBar()),
                                                                    (route) => false,
                                                                  );
                                                                }
                                                              });
                                                            },
                                                            style: ElevatedButton.styleFrom(
                                                              elevation: 0,
                                                              backgroundColor: hasSelection ? AppColors.appColor : AppColors.appColor.withOpacity(0.45),
                                                              foregroundColor: Colors.white,
                                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                                                            ),
                                                            child: Text(
                                                              AppLocalizations.of(dialogCtx)?.translate("Continue") ?? "Submit",
                                                              style: const TextStyle(fontWeight: FontWeight.w700),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      }),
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
              );
          }),
    );
  }

  Widget emjiui(){
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pickerBg = isDark ? const Color(0xFF1A1922) : const Color(0xFFFDFBFE);
    final barBg = Theme.of(context).cardColor;
    final iconColor = Theme.of(context).indicatorColor;
    return Offstage(
      offstage: !_emojiShowing,
      child: emoji.EmojiPicker(
        textEditingController: chattingProvider.controller,
        scrollController: chattingProvider.scrollController,
        config: emoji.Config(
          height: 264,
          checkPlatformCompatibility: true,
          emojiTextStyle: _textStyle.copyWith(
            fontFamilyFallback: const ['Apple Color Emoji', 'Segoe UI Emoji', 'Noto Color Emoji'],
          ),
          emojiViewConfig: emoji.EmojiViewConfig(
            backgroundColor: pickerBg,
          ),
          swapCategoryAndBottomBar: true,
          skinToneConfig: const emoji.SkinToneConfig(),
          categoryViewConfig: emoji.CategoryViewConfig(
            backgroundColor: barBg,
            dividerColor: Theme.of(context).dividerColor,
            indicatorColor: AppColors.appColor,
            iconColorSelected: AppColors.appColor,
            iconColor: iconColor.withOpacity(0.65),
            customCategoryView: (
                config,
                state,
                tabController,
                pageController,
                ) {
              return WhatsAppCategoryView(
                config,
                state,
                tabController,
                pageController,
              );
            },
            categoryIcons: const emoji.CategoryIcons(
              recentIcon: Icons.access_time_outlined,
              smileyIcon: Icons.emoji_emotions_outlined,
              animalIcon: Icons.cruelty_free_outlined,
              foodIcon: Icons.coffee_outlined,
              activityIcon: Icons.sports_soccer_outlined,
              travelIcon: Icons.directions_car_filled_outlined,
              objectIcon: Icons.lightbulb_outline,
              symbolIcon: Icons.emoji_symbols_outlined,
              flagIcon: Icons.flag_outlined,
            ),
          ),
          bottomActionBarConfig: emoji.BottomActionBarConfig(
            backgroundColor: barBg,
            buttonColor: barBg,
            buttonIconColor: iconColor,
          ),
          searchViewConfig: emoji.SearchViewConfig(
            backgroundColor: pickerBg,
            customSearchView: (
                config,
                state,
                showEmojiView,
                ) {
              return WhatsAppSearchView(
                config,
                state,
                showEmojiView,
              );
            },
          ),
        ),
      ),
    );
  }
}

final FirebaseFirestore _firebaseStorage = FirebaseFirestore.instance;

Future isvc(channel, bool isvc, {bool? accepted}) async {
  final payload = <String, dynamic>{
    "isVc": isvc,
    "updatedAt": FieldValue.serverTimestamp(),
  };
  if (accepted != null) {
    payload["accepted"] = accepted;
  } else if (isvc) {
    payload["accepted"] = false;
  }
  await _firebaseStorage
      .collection("chat_rooms")
      .doc(channel)
      .collection("isVcAvailable")
      .doc(channel)
      .set(payload, SetOptions(merge: true));
}

Future isAudio(channel, isvc) async {
  await _firebaseStorage.collection("chat_rooms").doc(channel).collection("isVcAvailable").doc(channel).set({"Audio": isvc});
}

Future<void> isUserLogOut(String? uid) async {
  final cleanUid = (uid ?? '').trim();
  if (cleanUid.isEmpty) return;
  try {
    await FirebaseFirestore.instance
        .collection('datingUser')
        .doc(cleanUid)
        .set({
      "token": "",
      "isOnline": false,
      "lastActive": FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)).timeout(const Duration(seconds: 4));
  } catch (e) {
    debugPrint('Non-fatal Firestore logout presence update error: $e');
  }
}
