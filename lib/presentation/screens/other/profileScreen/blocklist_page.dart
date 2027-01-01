// ignore_for_file: avoid_print, camel_case_types

import 'package:dating/presentation/screens/other/profileScreen/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:provider/provider.dart';
import '../../../../core/ui.dart';
import '../../../../language/localization/app_localization.dart';
import '../../../widgets/main_button.dart';
import '../../../widgets/other_widget.dart';
import '../../../widgets/profile_match_card.dart';

class Block_List extends StatefulWidget {
  const Block_List({Key? key}) : super(key: key);

  @override
  State<Block_List> createState() => _Block_ListState();
}

class _Block_ListState extends State<Block_List> {

  late ProfileProvider profileProvider;

  @override
  void initState() {
    super.initState();
    profileProvider = Provider.of<ProfileProvider>(context, listen: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        profileProvider.blocklistaApi(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    profileProvider = Provider.of<ProfileProvider>(context);
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        elevation: 0,
        leading: const BackButtons(),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        title: Text(
          "Blocked Users (${profileProvider.blockedProfiles.length})",
          style: Theme.of(context).textTheme.headlineSmall!.copyWith(fontSize: 20),
        ),
      ),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body:
      profileProvider.isBlockListLoading && profileProvider.blockedProfiles.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : profileProvider.blockListError != null && profileProvider.blockedProfiles.isEmpty
          ? errorPage(profileProvider.blockListError!)
          : profileProvider.blockedProfiles.isEmpty ? notFoundPage() : RefreshIndicator(
        onRefresh: () => profileProvider.blocklistaApi(context),
        child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemCount: profileProvider.blockedProfiles.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: 250
                ),
                itemBuilder: (context, index) {
                  final blockedProfile = profileProvider.blockedProfiles[index];
                  return ProfileMatchCard(
                    name: blockedProfile.profileName ?? '',
                    age: blockedProfile.profileAge,
                    bio: blockedProfile.profileBio ?? '',
                    distance: blockedProfile.profileDistance ?? '',
                    matchRatio: blockedProfile.matchRatio,
                    images: blockedProfile.profileImages,
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.only(topRight: Radius.circular(15),topLeft: Radius.circular(15))),
                        builder: (sheetContext) {
                          return Stack(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(15),
                                child: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(AppLocalizations.of(sheetContext)?.translate("Unblock ${blockedProfile.profileName}?") ?? "Unblock ${blockedProfile.profileName}?", style: Theme.of(sheetContext).textTheme.headlineSmall?.copyWith(fontSize: 20)),
                                      const SizedBox(height: 15),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: OutlinedButton(
                                              style: ButtonStyle(side: MaterialStatePropertyAll(BorderSide(color: AppColors.appColor)),elevation: const MaterialStatePropertyAll(0),shape: MaterialStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),backgroundColor: MaterialStatePropertyAll(Theme.of(sheetContext).cardColor)),
                                              onPressed: () {
                                                Navigator.pop(sheetContext);
                                              },
                                              child: Text(AppLocalizations.of(sheetContext)?.translate("Cancel") ?? "Cancel",style: TextStyle(color: AppColors.appColor)),
                                            ),
                                          ),
                                          const SizedBox(width: 8,),
                                          Expanded(
                                            child: MainButton(
                                                bgColor: AppColors.appColor,titleColor: Colors.white,
                                                title: AppLocalizations.of(sheetContext)?.translate("Unblock") ?? "Unblock",
                                                onTap: () async {
                                                  final profileId = (blockedProfile.profileId ?? "").toString().trim();
                                                  final unblocked = await profileProvider.unblockApi(context: sheetContext, profileblock: profileId);
                                                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                                                  if (unblocked && mounted) {
                                                    setState(() {});
                                                    await profileProvider.blocklistaApi(this.context);
                                                  }
                                                }
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 15),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      );
                    },
                  );
                },
              )
            ],
          ),
        ),
      ),
      )
    );
  }

  Widget notFoundPage() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Center(child: Lottie.asset("assets/Image/empty-match.json")),
        Text(AppLocalizations.of(context)?.translate("You haven't blocked anyone.") ?? "You haven't blocked anyone.",
            style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }

  Widget errorPage(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 16),
            ElevatedButton(
              key: const Key("blocklist-retry"),
              onPressed: () => profileProvider.blocklistaApi(context),
              style: ButtonStyle(backgroundColor: MaterialStatePropertyAll(AppColors.appColor)),
              child: Text(AppLocalizations.of(context)?.translate("Retry") ?? "Retry", style: const TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }


}
