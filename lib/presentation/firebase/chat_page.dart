// ignore_for_file: avoid_print, prefer_typing_uninitialized_variables

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/language/localization/app_localization.dart';
import 'package:dating/presentation/firebase/chat_service.dart';
import 'package:dating/presentation/firebase/chatting_provider.dart';
import 'package:dating/presentation/firebase/videocall_screen.dart';
import 'package:dating/presentation/screens/AudioCall/audio_callingscreen.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/other/premium/premium.dart';
import 'package:dating/core/web_call_helper.dart';
import 'package:dio/dio.dart';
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
import '../../core/ui.dart';
import '../../data/localdatabase.dart';
import '../../data/models/usermodel.dart';
import '../screens/BottomNavBar/bottombar.dart';
import '../screens/BottomNavBar/home_screen.dart';
import '../screens/other/premium/premium_provider.dart';
import '../screens/other/profileAbout/detailprovider.dart';
import '../screens/other/profileAbout/detailscreen.dart';
import 'package:flutter/foundation.dart' as foundation;
import '../../core/app_download_helper.dart';

import '../widgets/main_button.dart';
import '../widgets/other_widget.dart';

class ChattingPage extends StatefulWidget {
  static String? activeChatUserId;
  final String resiverUserId;
  final String resiverUseremail;
  final String proPic;
  Map<String, dynamic>? userData;
   ChattingPage({super.key, required this.resiverUserId, required this.resiverUseremail, required this.proPic, this.userData,});

  @override
  State<ChattingPage> createState() => _ChattingPageState();
}

class _ChattingPageState extends State<ChattingPage> {
  late ChattingProvider chattingProvider;
  late PremiumProvider premiumProvider;
  late DetailProvider detailProvider;
  late HomeProvider homeProvider;

  @override
  void initState() {
    super.initState();
    ChattingPage.activeChatUserId = widget.resiverUserId.toString();
    print("+++++++++++++RRRRRRR++++++++++++++++++++++${widget.resiverUserId}");
    print("-------------SSSSSSS-----------------------------${Provider.of<HomeProvider>(context, listen: false).uid}");
    chattingProvider = Provider.of<ChattingProvider>(context, listen: false);
    detailProvider = Provider.of<DetailProvider>(context, listen: false);

    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    String myUid = (homeProv.uid ?? "").toString();
    if (myUid.isEmpty && homeProv.userlocalData.userLogin?.id != null) {
      myUid = homeProv.userlocalData.userLogin!.id.toString();
    }

    if (myUid.isNotEmpty) {
      Provider.of<ChatServices>(context, listen: false).getMessageNew(
        userId: myUid,
        otherUserId: widget.resiverUserId.toString(),
      );
      chattingProvider.updateUid(myUid);

      // Ensure users and room exist, and mark incoming messages as read/delivered
      try {
        List<String> ids = [myUid, widget.resiverUserId.toString()];
        ids.sort();
        String chatRoomId = ids.join("_");
        final myPic = homeProv.userlocalData.userLogin?.otherPic ?? (homeProv.userlocalData.userLogin?.profilePic?.toString() ?? "");

        FirebaseFirestore.instance.collection("chat_rooms").doc(chatRoomId).set({
          "participants": ids,
          "users": {
            myUid: {
              "name": homeProv.userlocalData.userLogin?.name ?? "User",
              "pic": myPic,
            },
            widget.resiverUserId.toString(): {
              "name": widget.resiverUseremail,
              "pic": widget.proPic,
            }
          }
        }, SetOptions(merge: true));

        FirebaseFirestore.instance
            .collection("chat_rooms")
            .doc(chatRoomId)
            .collection("message")
            .where("reciverId", isEqualTo: myUid)
            .where("isRead", isEqualTo: false)
            .get()
            .then((snap) {
          for (var d in snap.docs) {
            d.reference.update({"isRead": true, "isDelivered": true}).catchError((_) {});
          }
        }).catchError((_) {});

        FirebaseFirestore.instance.collection("chat_rooms").doc(chatRoomId).get().then((rDoc) {
          if (rDoc.exists && rDoc.data()?["lastSender"] != myUid) {
            rDoc.reference.update({"isRead": true, "isDelivered": true}).catchError((_) {});
          }
        }).catchError((_) {});

        FirebaseFirestore.instance.collection("datingUser").doc(myUid).set({
          "uid": myUid,
          "name": homeProv.userlocalData.userLogin?.name ?? "User",
          "pro_pic": myPic,
          "isOnline": true,
        }, SetOptions(merge: true));

        FirebaseFirestore.instance.collection("datingUser").doc(widget.resiverUserId.toString()).set({
          "uid": widget.resiverUserId.toString(),
          "name": widget.resiverUseremail,
          "pro_pic": widget.proPic,
          "isOnline": true,
        }, SetOptions(merge: true));
      } catch (_) {}
    } else {
      Preferences.fetchUserDetails().then((raw) {
        if (raw.isNotEmpty) {
          try {
            final userModel = userModelFromJson(raw);
            final fetchedId = (userModel.userLogin?.id ?? "").toString();
            if (fetchedId.isNotEmpty) {
              homeProv.uid = fetchedId;
              Provider.of<ChatServices>(context, listen: false).getMessageNew(
                userId: fetchedId,
                otherUserId: widget.resiverUserId.toString(),
              );
              chattingProvider.updateUid(fetchedId);

              FirebaseFirestore.instance.collection("datingUser").doc(fetchedId).set({
                "uid": fetchedId,
                "name": userModel.userLogin?.name ?? "User",
                "pro_pic": userModel.userLogin?.otherPic ?? (userModel.userLogin?.profilePic?.toString() ?? ""),
                "isOnline": true,
              }, SetOptions(merge: true));

              FirebaseFirestore.instance.collection("datingUser").doc(widget.resiverUserId.toString()).set({
                "uid": widget.resiverUserId.toString(),
                "name": widget.resiverUseremail,
                "pro_pic": widget.proPic,
                "isOnline": true,
              }, SetOptions(merge: true));
            }
          } catch (_) {}
        }
      });
    }

    chattingProvider.isMeassageAvalable(widget.resiverUserId.toString());
    Provider.of<PremiumProvider>(context, listen: false).planDataApi(context, widget.resiverUserId.toString());



    _focusNode = FocusNode();
    final fontSize = 24 * (isApple ? 1.2 : 1.0);
    _textStyle = emoji.DefaultEmojiTextStyle.copyWith(
      fontSize: fontSize,
    );

    chattingProvider.controller = emoji.EmojiTextEditingController(emojiTextStyle: _textStyle);
    chattingProvider.controllerscrollere = ScrollController();

  }

  @override
  void dispose() {
    if (ChattingPage.activeChatUserId == widget.resiverUserId.toString()) {
      ChattingPage.activeChatUserId = null;
    }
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


  final _utils = emoji.EmojiPickerUtils();
  late final emoji.EmojiTextEditingController _controller;
  late final FocusNode _focusNode;
  late final TextStyle _textStyle;
  final bool isApple = [TargetPlatform.iOS, TargetPlatform.macOS].contains(foundation.defaultTargetPlatform);
  bool _emojiShowing = false;

 int sum1 = 0;
  final ScrollController _scrollController = ScrollController();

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
            if(state is HomeCompleteState){
              return Stack(
                alignment: Alignment.center,
                children: [
                  Column(
                    children: [
                      Expanded(
                        child: chattingProvider.buildMessageList(context: context, resiverUserId: widget.resiverUserId.toString()),
                      ),
                      chattingProvider.buildMessageInpurt(
                        resiverUserId: widget.resiverUserId,
                        receiverName: widget.resiverUseremail,
                        receiverPic: widget.proPic,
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
              );
            }else{
              return const SizedBox();
            }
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
    chattingProvider.updateIsLoading(true);
    try {
      // 1. Check receiver's live presence
      bool isReceiverOnline = false;
      try {
        final presenceSnap = await FirebaseFirestore.instance.collection("datingUser").doc(targetUid).get();
        if (presenceSnap.exists && presenceSnap.data() != null) {
          final data = presenceSnap.data()!;
          final isOnline = data["isOnline"] == true;
          final lastActive = data["lastActive"];
          if (isOnline) {
            if (lastActive is Timestamp) {
              final diff = DateTime.now().difference(lastActive.toDate()).inSeconds;
              isReceiverOnline = diff < 60;
            } else {
              isReceiverOnline = true;
            }
          }
        }
      } catch (e) {
        print("Presence check error: $e");
      }

      List<String> ids = [myUid, targetUid];
      ids.sort();
      final String channelId = ids.join("_");

      // 2. If receiver is online, proceed to direct Agora call
      if (isReceiverOnline) {
        // Send call signaling
        await FirebaseFirestore.instance.collection("user_calls").doc(targetUid).set({
          "channel": channelId,
          "callerId": myUid,
          "callerName": myName,
          "callerPic": myPic,
          "callType": callType,
          "status": "ringing",
          "timestamp": FieldValue.serverTimestamp(),
        });

        if (callType == "video") {
          await isvc(channelId, true);
          if (!mounted) return;
          Navigator.push(context, MaterialPageRoute(builder: (c) => VideoCall(channel: channelId)));
        } else {
          await isAudio(channelId, null);
          if (!mounted) return;
          final callUserData = {
            "id": targetUid,
            "receiverId": targetUid,
            "name": targetName,
            "senderName": targetName,
            "pro_pic": widget.proPic,
            "propic": widget.proPic,
          };
          Navigator.push(context, MaterialPageRoute(builder: (c) => AudioCallingScreen(userData: callUserData, channel: channelId)));
        }
        return;
      }

      // 3. If receiver is offline / away, prepare WhatsApp alert
      chattingProvider.updateIsLoading(false);
      String whatsappLink = "";
      try {
        final res = await Dio().post(
          "${Config.baseUrl}notify_call_whatsapp.php",
          data: {
            "target_uid": targetUid,
            "caller_name": myName,
            "call_type": callType,
            "channel_id": channelId,
          },
        );
        if (res.data != null && res.data["whatsapp_link"] != null) {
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
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "$targetName is currently offline or their screen is locked.",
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
                child: const Row(
                  children: [
                    Icon(Icons.mark_chat_unread_rounded, color: Color(0xFF00A884), size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        "Send an instant WhatsApp message with the call link so they can join right now!",
                        style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w500),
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
                    onPressed: () {
                      Navigator.pop(dialogCtx);
                      WebCallHelper.openUrl(whatsappLink);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00A884),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                      elevation: 2,
                    ),
                    icon: const Icon(Icons.chat_bubble_rounded, size: 18),
                    label: const Text(
                      "Alert on WhatsApp",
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
                      await FirebaseFirestore.instance.collection("user_calls").doc(targetUid).set({
                        "channel": channelId,
                        "callerId": myUid,
                        "callerName": myName,
                        "callerPic": myPic,
                        "callType": callType,
                        "status": "ringing",
                        "timestamp": FieldValue.serverTimestamp(),
                      });
                      if (callType == "video") {
                        await isvc(channelId, true);
                        if (!mounted) return;
                        Navigator.push(context, MaterialPageRoute(builder: (c) => VideoCall(channel: channelId)));
                      } else {
                        await isAudio(channelId, null);
                        if (!mounted) return;
                        final callUserData = {
                          "id": targetUid,
                          "receiverId": targetUid,
                          "name": targetName,
                          "senderName": targetName,
                          "pro_pic": widget.proPic,
                          "propic": widget.proPic,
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

  PreferredSizeWidget appbar({required String resiverUserId,required String resiverUseremail,required String proPic,required context}) {
    return AppBar(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: BackButtons(),
      title: BlocBuilder<HomePageCubit, HomePageStates>(
          builder: (context1, state) {
            if (state is HomeCompleteState) {
              return Row(
                children: [
                  proPic == "null"
                      ? const CircleAvatar(
                      backgroundColor: Colors.transparent,
                      radius: 20,
                      backgroundImage: AssetImage(
                        "assets/Image/05.png",
                      ))
                      : CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.transparent,
                      backgroundImage: NetworkImage("${Config.baseUrl}$proPic")
                  ),
                  const SizedBox(width: 10,),
                  Expanded(
                    flex: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        Text(
                          resiverUseremail,
                          style: Theme.of(context).textTheme.bodyLarge!,
                        ),

                        const SizedBox(
                          height: 3,
                        ),

                        StreamBuilder<DocumentSnapshot>(
                          stream: FirebaseFirestore.instance.collection("datingUser").doc(resiverUserId).snapshots(),
                          builder: (ctx, snap) {
                            if (!snap.hasData || snap.data?.data() == null) {
                              return const SizedBox.shrink();
                            }
                            final uData = snap.data!.data() as Map<String, dynamic>;
                            final isOnline = uData["isOnline"] == true;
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
                                  isOnline ? "Online" : "Away",
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isOnline ? const Color(0xFF00A884) : Colors.grey,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),

                      ],
                    ),
                  ),
                  const Spacer(flex: 2),
                  InkWell(
                      onTap: () async {
                        if (state.homeData.audioVideo == "0") {
                          Navigator.pushNamed(context, PremiumScreen.premiumScreenRoute);
                        } else {
                          final homeProv = Provider.of<HomeProvider>(context, listen: false);
                          String myUid = (homeProv.uid ?? "").toString();
                          if (myUid.isEmpty && homeProv.userlocalData.userLogin?.id != null) {
                            myUid = homeProv.userlocalData.userLogin!.id.toString();
                          }
                          final myName = homeProv.userlocalData.userLogin?.name ?? 'User';
                          final myPic = homeProv.userlocalData.userLogin?.otherPic ?? (homeProv.userlocalData.userLogin?.profilePic?.toString() ?? '');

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
                        colorFilter: ColorFilter.mode(state.homeData.audioVideo == "0" ? Theme.of(context).indicatorColor.withOpacity(0.2)  : Theme.of(context).indicatorColor, BlendMode.srcIn),
                      )),
                  const Spacer(),
                  InkWell(
                      onTap: () async {
                        if (state.homeData.audioVideo == "0") {
                          Navigator.pushNamed(context, PremiumScreen.premiumScreenRoute);
                        } else {
                          final homeProv = Provider.of<HomeProvider>(context, listen: false);
                          String myUid = (homeProv.uid ?? "").toString();
                          if (myUid.isEmpty && homeProv.userlocalData.userLogin?.id != null) {
                            myUid = homeProv.userlocalData.userLogin!.id.toString();
                          }
                          final myName = homeProv.userlocalData.userLogin?.name ?? 'User';
                          final myPic = homeProv.userlocalData.userLogin?.otherPic ?? (homeProv.userlocalData.userLogin?.profilePic?.toString() ?? '');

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
                        colorFilter: ColorFilter.mode(state.homeData.audioVideo == "0" ? Theme.of(context).indicatorColor.withOpacity(0.2) : Theme.of(context).indicatorColor, BlendMode.srcIn),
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
                                    showDialog<String>(
                                      barrierDismissible: false,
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
                                            SizedBox(
                                              height: 200,
                                              width: 200,
                                              child: Lottie.asset('assets/lottie/block.json',fit: BoxFit.cover),
                                            ),
                                            Row(
                                              children: [
                                                Text(AppLocalizations.of(context)?.translate("Blocking") ?? "Blocking",style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 22),),
                                                Text(' ${widget.resiverUseremail}',style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 22),),
                                              ],
                                            ),
                                            const SizedBox(height: 12,),
                                            Text('Please tell us why you are blocking ${widget.resiverUseremail}. Don`t worry we won`t tell them.',style: Theme.of(context).textTheme.bodySmall!,textAlign: TextAlign.center,),
                                            const SizedBox(height: 10,),
                                            Divider(color: Colors.grey.withOpacity(0.2)),
                                            const SizedBox(height: 10,),
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.start,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Icon(Icons.add_box_sharp,color: AppColors.appColor),
                                                const SizedBox(width: 10,),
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
                                                    style: ButtonStyle(side: MaterialStatePropertyAll(BorderSide(color: AppColors.appColor)),shape: MaterialStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),backgroundColor: const MaterialStatePropertyAll(Colors.white)),
                                                    child:  Text(AppLocalizations.of(context)?.translate("Cancel") ?? "Cancel",style: TextStyle(color: AppColors.appColor)),
                                                  ),
                                                ),
                                                const SizedBox(width: 5,),
                                                Expanded(
                                                  child: ElevatedButton(
                                                    onPressed: () {
                                                      // Navigator.pop(context);
                                                      detailProvider.profileblockApi(context: context, profileblock: widget.resiverUserId).then((value) {
                                                        print("donedonedonedonedone");
                                                        Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (context) => const BottomBar()), (route) => false);
                                                      },);
                                                    },
                                                    style: ButtonStyle(elevation: const MaterialStatePropertyAll(0),shape: MaterialStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),backgroundColor: MaterialStatePropertyAll(AppColors.appColor)),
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
                                    showDialog<String>(
                                      barrierDismissible: false,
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
                                                    Center(child: Text(AppLocalizations.of(context)?.translate("Reporting") ?? "Reporting",style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 22))),
                                                    Center(child: Text(' ${widget.resiverUseremail}',style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 22))),
                                                  ],
                                                ),
                                                const SizedBox(height: 12,),
                                                Text('Please tell us why you are reporting ${widget.resiverUseremail}. Don`t worry we won`t tell them.',style: Theme.of(context).textTheme.bodySmall!,textAlign: TextAlign.center,),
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
                                                      child: ElevatedButton(
                                                        onPressed: () {
                                                          Navigator.pop(context);
                                                          detailProvider.profilereportApi(context: context, reportid: widget.resiverUserId, comment: rejectmsg);
                                                          print(" + + + + + + + + + :----  $rejectmsg");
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
              );
            } else {
              return const SizedBox();
            }
          }),
    );
  }

  Widget emjiui(){
    return Offstage(
      offstage: !_emojiShowing,
      child: emoji.EmojiPicker(
        textEditingController: chattingProvider.controller,
        scrollController: chattingProvider.scrollController,
        config: emoji.Config(
          height: 256,
          checkPlatformCompatibility: true,
          emojiTextStyle: _textStyle,
          emojiViewConfig: const emoji.EmojiViewConfig(
            backgroundColor: Colors.white,
          ),
          swapCategoryAndBottomBar: true,
          skinToneConfig: const emoji.SkinToneConfig(),
          categoryViewConfig: emoji.CategoryViewConfig(
            backgroundColor: Colors.white,
            dividerColor: Colors.white,
            indicatorColor: Colors.red,
            iconColorSelected: Colors.black,
            iconColor: Colors.black,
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
          bottomActionBarConfig: const emoji.BottomActionBarConfig(
            backgroundColor: Colors.white,
            buttonColor: Colors.white,
            buttonIconColor: secondaryColor,
          ),
          searchViewConfig: emoji.SearchViewConfig(
            backgroundColor: Colors.white,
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

Future isvc(channel, bool isvc) async {
  await _firebaseStorage.collection("chat_rooms").doc(channel).collection("isVcAvailable").doc(channel).set({"isVc": isvc});
}

Future isAudio(channel, isvc) async {
  await _firebaseStorage.collection("chat_rooms").doc(channel).collection("isVcAvailable").doc(channel).set({"Audio": isvc});
}

Future<dynamic> isUserLogOut(String uid) async {
  CollectionReference collectionReference =
  FirebaseFirestore.instance.collection('datingUser');
  collectionReference.doc(uid).update({"token": ""});
}
