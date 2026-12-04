import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:dating/core/api.dart';
import 'package:dating/core/api_result.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/data/models/faqmodel.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:flutter/material.dart';
// import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:fluttertoast/fluttertoast.dart';
// import 'package:google_sign_in/google_sign_in.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import '../../../../data/localdatabase.dart';
import '../../../../data/models/blocklistmodel.dart';
import '../../../../data/models/identi_verify_model.dart';
import '../../../../data/models/pageslist.dart';
import '../../../../data/models/profileimag.dart';
import '../../../../data/models/unblockapimodel.dart';
import '../../../../language/localization/app_localization.dart';
import '../../../firebase/chat_page.dart';
import '../../../firebase/chatting_provider.dart';
import '../../Splash_Bording/auth_screen.dart';

class ProfileProvider extends ChangeNotifier {
  List menuList = [
    {
      "title": "Settings",
      "icon": "assets/icons/Setting.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {
      "title": "Wallet",
      "icon": "assets/icons/wallet.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {
      "title": "Buy Coin",
      "icon": "assets/icons/coinsvvg.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {
      "title": "My Gift",
      "icon": "assets/icons/gift.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {
      "title": "Refer and earn",
      "icon": "assets/icons/referearnsecoun.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },

    {"title": "Dark Mode", "icon": "assets/icons/Show.svg", "iconShow": "2"},

    {"title": "Pages", "icon": "assets/icons/Show.svg", "iconShow": "2"},

    {
      "title": "Help Center",
      "icon": "assets/icons/Info Square.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {
      "title": "Account & Security",
      "icon": "assets/icons/security.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },

    {
      "title": "Language",
      "icon": "assets/icons/globe-earth.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },

    {
      "title": "Invite Friends",
      "icon": "assets/icons/3 User.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {"title": "Delete Account", "icon": "assets/icons/trash-fill.svg", "iconShow": "0"},
    {"title": "Logout", "icon": "assets/icons/Logout.svg", "iconShow": "0"},
  ];




  List menuListcondition = [
    {
      "title": "Settings",
      "icon": "assets/icons/Setting.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {
      "title": "Wallet",
      "icon": "assets/icons/wallet.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {
      "title": "Refer and earn",
      "icon": "assets/icons/referearnsecoun.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },

    {"title": "Pages", "icon": "assets/icons/Show.svg", "iconShow": "2"},
    {"title": "Dark Mode", "icon": "assets/icons/Show.svg", "iconShow": "2"},


    {
      "title": "Help Center",
      "icon": "assets/icons/Info Square.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {
      "title": "Account & Security",
      "icon": "assets/icons/security.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },

    {
      "title": "Language",
      "icon": "assets/icons/globe-earth.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },

    {
      "title": "Invite Friends",
      "icon": "assets/icons/3 User.svg",
      "iconShow": "1",
      "traling": "assets/icons/Arrow - Right 2.svg"
    },
    {"title": "Delete Account", "icon": "assets/icons/trash-fill.svg", "iconShow": "0"},
    {"title": "Logout", "icon": "assets/icons/Logout.svg", "iconShow": "0"},
  ];

  PackageInfo? packageInfo;
  String? appName;
  String? packageName;

  void getPackage() async {

    packageInfo = await PackageInfo.fromPlatform();

    appName = packageInfo!.appName;


    packageName = packageInfo!.packageName;

    notifyListeners();
  }

  bool isDartMode = false;

  changeMode() {
    isDartMode = !isDartMode;
    notifyListeners();
  }

  final Api _api = Api();
  FaqModel faqModel = FaqModel(faqData: []);
  bool isFaqLoading = false;
  String? faqError;

  List<FaqDatum> get faqItems => faqModel.faqData ?? const [];

  PrivacyPolicy privacyPolicy = PrivacyPolicy(pagelist: []);
  bool isPagesLoading = false;
  String? pagesError;

  List<Pagelist> get legalPages => privacyPolicy.pagelist ?? const [];

  /// Backward-compatible alias indicating legal pages have loaded.
  bool get isLoading => legalPages.isNotEmpty;

  Future<bool> faqApi(BuildContext context) async {
    final home = Provider.of<HomeProvider>(context, listen: false);
    final uid = (home.uid ?? home.userlocalDataOrNull?.userLogin?.id ?? '0').toString();
    isFaqLoading = true;
    faqError = null;
    notifyListeners();
    try {
      final response = await _api.sendRequest.post(
        "${Config.baseUrlApi}${Config.faq}",
        data: {"uid": uid},
      );
      final result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to load FAQs right now. Please try again.',
      );
      if (result.success) {
        faqModel = FaqModel.fromJson(result.data);
      } else {
        faqError = result.message;
      }
    } catch (e) {
      faqError = ApiActionResult.fromError(
        e,
        fallback: 'Unable to load FAQs right now. Please try again.',
      ).message;
    } finally {
      isFaqLoading = false;
      notifyListeners();
    }
    return faqError == null;
  }

  Future<bool> pageListApi(BuildContext context) async {
    isPagesLoading = true;
    pagesError = null;
    notifyListeners();
    try {
      final response = await _api.sendRequest.get(
        "${Config.baseUrlApi}${Config.pageList}",
      );
      final result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to load legal pages right now.',
      );
      if (result.data.containsKey('pagelist')) {
        privacyPolicy = PrivacyPolicy.fromJson(result.data);
      } else if (!result.success) {
        pagesError = result.message;
      }
    } catch (e) {
      pagesError = ApiActionResult.fromError(
        e,
        fallback: 'Unable to load legal pages right now.',
      ).message;
    } finally {
      isPagesLoading = false;
      notifyListeners();
    }
    return pagesError == null;
  }

  bool isDeletingAccount = false;

  /// Deletes the signed-in account after the server verifies [password].
  /// Local session and Firebase directory entry are cleared only after the
  /// server confirms deletion, so a failed request never logs the user out.
  Future<ApiActionResult> deleteAccountApi(
    BuildContext context, {
    String password = '',
    String confirmPhrase = '',
    String confirmIdentifier = '',
  }) async {
    final homeProvider = Provider.of<HomeProvider>(context,listen: false);
    final uid = (homeProvider.uid ?? '').toString();
    if (uid.isEmpty) {
      return const ApiActionResult(success: false, message: 'Your session has expired. Please sign in again.');
    }
    final isPasswordless = confirmPhrase.trim().isNotEmpty;
    if (!isPasswordless && password.isEmpty) {
      return const ApiActionResult(success: false, message: 'Please enter your password to delete your account.');
    }
    if (isPasswordless && confirmPhrase.trim().toUpperCase() != 'DELETE') {
      return const ApiActionResult(success: false, message: 'Type DELETE to confirm permanent account deletion.');
    }
    if (isDeletingAccount) {
      return const ApiActionResult(success: false, message: 'Account deletion is already in progress.');
    }
    isDeletingAccount = true;
    notifyListeners();
    ApiActionResult result;
    try{
      final payload = <String, dynamic>{
        "uid": uid,
        if (password.isNotEmpty) "password": password,
        if (confirmPhrase.trim().isNotEmpty) "confirm_phrase": confirmPhrase.trim(),
        if (confirmIdentifier.trim().isNotEmpty) "confirm_identifier": confirmIdentifier.trim(),
      };
      final response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.accDelete}",
          data: payload);
      result = ApiActionResult.fromResponseData(response.data,
          fallback: 'Unable to delete your account. Please try again.');
    }catch(e){
      result = ApiActionResult.fromError(e, fallback: 'Unable to delete your account. Please try again.');
    } finally {
      isDeletingAccount = false;
      notifyListeners();
    }
    if (!result.success) return result;

    try {
      // The account no longer exists server-side; remove its chat directory
      // entry (name/photo/FCM token) so it cannot be found or notified.
      await FirebaseFirestore.instance.collection('datingUser').doc(uid).delete()
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('Firestore directory cleanup after account deletion failed: $e');
      try { await isUserLogOut(uid); } catch (_) {}
    }
    await Preferences.clear();
    clearSession();
    homeProvider.clearSession();
    if (context.mounted) {
      Provider.of<ChattingProvider>(context, listen: false).clearSession();
      Navigator.pushNamedAndRemoveUntil(context, AuthScreen.authScreenRoute,(route) => false,);
    }
    Fluttertoast.showToast(msg: result.message);
    return result;
  }

  Future deleteButtomSheet(BuildContext context){
   final homeProvider = Provider.of<HomeProvider>(context, listen: false);
   final userLogin = homeProvider.userlocalDataOrNull?.userLogin;
   bool passwordlessMode = userLogin?.hasPassword == false;
   final passwordController = TextEditingController();
   final confirmPhraseController = TextEditingController();
   final confirmIdentifierController = TextEditingController(
     text: (userLogin?.email?.trim().isNotEmpty == true)
         ? userLogin!.email!.trim()
         : (userLogin?.mobile?.trim() ?? ''),
   );
   String? errorText;
   bool obscure = true;
   return showModalBottomSheet(
     context: context,
     isScrollControlled: true,
     builder: (sheetContext) {
     return StatefulBuilder(builder: (sheetContext, setSheetState) {
     final deleting = Provider.of<ProfileProvider>(sheetContext).isDeletingAccount;
     final dividerColor = Theme.of(context).dividerTheme.color ?? Theme.of(context).dividerColor;
     return Padding(
       padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
       child: Container(
       width: MediaQuery.of(context).size.width,
       decoration:  BoxDecoration(
         color: Theme.of(context).scaffoldBackgroundColor,
         borderRadius: const BorderRadius.only(
           topLeft: Radius.circular(20),
           topRight: Radius.circular(20),
         ),
       ),
       child: Column(
         mainAxisSize: MainAxisSize.min,
         children: [
           const SizedBox(
             height: 20,
           ),
           Text(
               AppLocalizations.of(context)?.translate("Delete Account") ?? "Delete Account",
               style: Theme.of(context).textTheme.headlineSmall
           ),
           const SizedBox(
             height: 20,
           ),
           Padding(
             padding: const EdgeInsets.symmetric(
               horizontal: 20,
             ),
             child: Divider(
               color: dividerColor,
             ),
           ),
           const SizedBox(
             height: 10,
           ),
           Padding(
             padding: const EdgeInsets.symmetric(horizontal: 20),
             child: Text(
                 passwordlessMode
                     ? (AppLocalizations.of(context)?.translate("This permanently removes your profile, photos, likes and matches. Type DELETE and confirm your registered email or mobile to continue.") ?? "This permanently removes your profile, photos, likes and matches. Type DELETE and confirm your registered email or mobile to continue.")
                     : (AppLocalizations.of(context)?.translate("This permanently removes your profile, photos, likes and matches. Enter your password to confirm.") ?? "This permanently removes your profile, photos, likes and matches. Enter your password to confirm."),
                 textAlign: TextAlign.center,
                 style: Theme.of(context).textTheme.bodyMedium
             ),
           ),
           const SizedBox(
             height: 12,
           ),
           if (!passwordlessMode)
             Padding(
               padding: const EdgeInsets.symmetric(horizontal: 20),
               child: TextField(
                 key: const Key('delete-account-password'),
                 controller: passwordController,
                 obscureText: obscure,
                 enabled: !deleting,
                 autofillHints: const [AutofillHints.password],
                 decoration: InputDecoration(
                   labelText: AppLocalizations.of(context)?.translate("Password") ?? "Password",
                   errorText: errorText,
                   border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
                   suffixIcon: IconButton(
                     icon: Icon(obscure ? Icons.visibility_off : Icons.visibility),
                     onPressed: () => setSheetState(() => obscure = !obscure),
                   ),
                 ),
               ),
             )
           else ...[
             Padding(
               padding: const EdgeInsets.symmetric(horizontal: 20),
               child: TextField(
                 key: const Key('delete-account-identifier'),
                 controller: confirmIdentifierController,
                 enabled: !deleting,
                 decoration: InputDecoration(
                   labelText: AppLocalizations.of(context)?.translate("Registered Email or Mobile") ?? "Registered Email or Mobile",
                   border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
                 ),
               ),
             ),
             const SizedBox(height: 10),
             Padding(
               padding: const EdgeInsets.symmetric(horizontal: 20),
               child: TextField(
                 key: const Key('delete-account-confirm-phrase'),
                 controller: confirmPhraseController,
                 enabled: !deleting,
                 textCapitalization: TextCapitalization.characters,
                 decoration: InputDecoration(
                   labelText: AppLocalizations.of(context)?.translate("Type DELETE to confirm") ?? "Type DELETE to confirm",
                   errorText: errorText,
                   border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
                 ),
               ),
             ),
           ],
           Row(
             children: [
               Expanded(
                 child: InkWell(
                   onTap: deleting ? null : () {
                     Navigator.pop(sheetContext);
                   },
                   child: Container(
                     height: 60,
                     margin: const EdgeInsets.all(15),
                     alignment: Alignment.center,
                     decoration: BoxDecoration(
                       border: Border.all(color:  Colors.grey),
                       borderRadius: BorderRadius.circular(45),
                     ),
                     child: Text(
                         AppLocalizations.of(context)?.translate("Cancel") ?? "Cancel",
                         style: Theme.of(context).textTheme.bodyMedium
                     ),
                   ),
                 ),
               ),
               Expanded(
                   child: InkWell(
                     onTap: deleting ? null : () async {
                       final result = passwordlessMode
                           ? await deleteAccountApi(
                               context,
                               confirmPhrase: confirmPhraseController.text,
                               confirmIdentifier: confirmIdentifierController.text,
                             )
                           : await deleteAccountApi(
                               context,
                               password: passwordController.text,
                             );
                       if (!result.success && sheetContext.mounted) {
                         final responseCode = (result.data['code'] ?? '').toString();
                         setSheetState(() {
                           if (responseCode == 'CONFIRM_DELETE_REQUIRED') {
                             passwordlessMode = true;
                           }
                           errorText = result.message;
                         });
                       }
                     },
                     child: Container(
                       height: 60,
                       margin: const EdgeInsets.all(15),
                       alignment: Alignment.center,
                       decoration: BoxDecoration(
                         color: AppColors.appColor,

                         borderRadius: BorderRadius.circular(45),
                       ),
                       child: deleting
                           ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                           : Text(
                           AppLocalizations.of(context)?.translate("Yes, Remove") ?? "Yes, Remove",
                           style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: AppColors.white)
                       ),
                     ),
                   )
               )
             ],
           )
         ],
       ),
     ),
     );
   });
   },);
}




  // BlockList api

  BlocklistApi blocklistApi = BlocklistApi(blocklist: []);
  bool isBlockListLoading = false;
  String? blockListError;

  List<Blocklist> get blockedProfiles => blocklistApi.blocklist ?? const [];

  /// Loads the profiles blocked by the signed-in user. Never leaves the list
  /// uninitialised: failures keep the previous list and expose [blockListError].
  Future<bool> blocklistaApi(BuildContext context) async {
    final home = Provider.of<HomeProvider>(context,listen: false);
    final uid = (home.uid ?? '').toString();
    if (uid.isEmpty) {
      blockListError = 'Your session has expired. Please sign in again.';
      notifyListeners();
      return false;
    }
    isBlockListLoading = true;
    blockListError = null;
    notifyListeners();
    try{
      final response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.blocklist}", data: {
        "uid" : uid,
        "lats": home.lat?.toString() ?? '',
        "longs": home.long?.toString() ?? '',
      });
      final result = ApiActionResult.fromResponseData(response.data);
      if (result.success) {
        blocklistApi = BlocklistApi.fromJson(result.data);
      } else {
        blockListError = result.message;
      }
    }catch(e){
      blockListError = ApiActionResult.fromError(e, fallback: 'Unable to load blocked profiles. Please try again.').message;
    } finally {
      isBlockListLoading = false;
      notifyListeners();
    }
    return blockListError == null;
  }



// profile pic api


  Profilepickimage? profilepickimage;

  /// Uploads a base64 profile picture. Returns `true` only when the server
  /// persists the upload; refreshes local session and Firestore avatar.
  Future<bool> profilepicApi({required BuildContext context, required String img}) async {
    final homeProvider = Provider.of<HomeProvider>(context, listen: false);
    final uid = (homeProvider.uid ?? homeProvider.userlocalDataOrNull?.userLogin?.id ?? '').toString();
    if (uid.isEmpty || img.trim().isEmpty) {
      Fluttertoast.showToast(msg: 'Please sign in again and select a photo.');
      return false;
    }

    ApiActionResult result;
    try {
      final response = await _api.sendRequest.post(
        "${Config.baseUrlApi}${Config.pro_pic}",
        data: {"uid": uid, "img": img},
      );
      result = ApiActionResult.fromResponseData(
        response.data,
        fallback: 'Unable to upload profile photo. Please try again.',
      );
      if (result.success) {
        profilepickimage = Profilepickimage.fromJson(result.data);
        await Preferences.saveUserDetails(result.data);
        if (context.mounted) {
          await homeProvider.localData(context);
        }
        final uploadedPic = result.data["UserLogin"] is Map
            ? (result.data["UserLogin"]["profile_pic"] ?? '').toString()
            : '';
        if (uploadedPic.isNotEmpty) {
          try {
            await FirebaseFirestore.instance
                .collection('datingUser')
                .doc(uid)
                .set({"pro_pic": uploadedPic}, SetOptions(merge: true))
                .timeout(const Duration(seconds: 4));
          } catch (e) {
            debugPrint('Non-fatal Firestore avatar sync error: $e');
          }
        }
        notifyListeners();
      }
    } catch (e) {
      result = ApiActionResult.fromError(
        e,
        fallback: 'Unable to upload profile photo. Please try again.',
      );
    }

    Fluttertoast.showToast(msg: result.message);
    return result.success;
  }



  // identidoc pic api


  late IdentiDoc identiDoc;

  Future identiverifyApi({required context,required String img}) async{

    Map data = {
      "uid" : Provider.of<HomeProvider>(context,listen: false).uid,
      "img": img
    };

    try{
      var response = await _api.sendRequest.post("${Config.baseUrlApi}${Config.identifyapi}",data: data);
      print(" + + + + + + + + : ---------  ${response.data}");
      if(response.statusCode == 200){
        IdentiDoc.fromJson(response.data);
        if(response.data["Result"] == "true"){
          Preferences.saveUserDetails(response.data);
          Provider.of<HomeProvider>(context,listen: false).localData(context);
          notifyListeners();
          Fluttertoast.showToast(msg: response.data["ResponseMsg"]);
        }else{
          Fluttertoast.showToast(msg: response.data["ResponseMsg"]);
        }
      }else{
        Fluttertoast.showToast(msg: AppLocalizations.of(context)?.translate("Something went Wrong....!!!") ?? "Something went Wrong....!!!");
      }
    }catch(e){
      Fluttertoast.showToast(msg: e.toString());
    }

  }


  // Unblock api

  UnBlockApi? unBlockApi;
  final Set<String> unblockingIds = {};

  /// Unblocks [profileblock]; on success removes it from [blockedProfiles]
  /// immediately and refreshes chat block state. Returns true only when the
  /// server confirmed the unblock.
  Future<bool> unblockApi({required BuildContext context, required String profileblock}) async {
    final home = Provider.of<HomeProvider>(context, listen: false);
    final uid = (home.uid ?? home.userlocalDataOrNull?.userLogin?.id ?? '').toString();
    final targetId = profileblock.trim();
    if (uid.isEmpty || targetId.isEmpty || unblockingIds.contains(targetId)) return false;
    unblockingIds.add(targetId);
    notifyListeners();
    ApiActionResult result;
    try {
      final response = await _api.sendRequest.post(
        "${Config.baseUrlApi}${Config.unblockapikey}",
        data: {"uid": uid, "profile_id": targetId},
      );
      result = ApiActionResult.fromResponseData(response.data);
      if (result.success) {
        unBlockApi = UnBlockApi.fromJson(result.data);
        final remaining = (blocklistApi.blocklist ?? const <Blocklist>[])
            .where((p) => (p.profileId ?? '').toString().trim() != targetId)
            .toList();
        blocklistApi = BlocklistApi(
          responseCode: blocklistApi.responseCode,
          result: blocklistApi.result,
          responseMsg: blocklistApi.responseMsg,
          blocklist: remaining,
        );
        if (context.mounted) {
          Provider.of<ChattingProvider>(context, listen: false).getblockklisttApi(context);
        }
      }
    } catch (e) {
      result = ApiActionResult.fromError(e, fallback: 'Unable to unblock this profile. Please try again.');
    } finally {
      unblockingIds.remove(targetId);
      notifyListeners();
    }
    Fluttertoast.showToast(msg: result.message);
    return result.success;
  }

  /// Resets user-scoped profile/block-list state on logout or account deletion.
  void clearSession() {
    blocklistApi = BlocklistApi(blocklist: []);
    blockListError = null;
    isBlockListLoading = false;
    unblockingIds.clear();
    profilepickimage = null;
    unBlockApi = null;
    notifyListeners();
  }

}
