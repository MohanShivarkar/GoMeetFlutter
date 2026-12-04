import 'package:dating/core/ui.dart';
import 'package:dating/presentation/screens/other/profileScreen/blocklist_page.dart';
import 'package:dating/presentation/screens/other/profileScreen/pagelist.dart';
import 'package:dating/presentation/screens/other/profileScreen/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:provider/provider.dart';
import '../../../../language/localization/app_localization.dart';
import '../../../widgets/other_widget.dart';

class profile_privacyy extends StatefulWidget {
  const profile_privacyy({super.key});

  @override
  State<profile_privacyy> createState() => _profile_privacyyState();
}

class _profile_privacyyState extends State<profile_privacyy> {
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
    final legalPages = profileProvider.legalPages;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        elevation: 0,
        leading: const BackButtons(),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        title: Text(
          AppLocalizations.of(context)?.translate("Profile & Privacy") ?? "Profile & Privacy",
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontSize: 20),
        ),
      ),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: profileProvider.isBlockListLoading && profileProvider.blockedProfiles.isEmpty
            ? Center(child: CircularProgressIndicator(color: AppColors.appColor))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (profileProvider.blockListError != null &&
                        profileProvider.blockedProfiles.isEmpty)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.red.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.red.withOpacity(0.25)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                profileProvider.blockListError!,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                            TextButton(
                              onPressed: () => profileProvider.blocklistaApi(context),
                              child: Text(
                                AppLocalizations.of(context)?.translate("Retry") ?? "Retry",
                              ),
                            ),
                          ],
                        ),
                      ),
                    ListTile(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const Block_List()),
                        ).then((_) {
                          if (mounted) {
                            profileProvider.blocklistaApi(context);
                          }
                        });
                      },
                      contentPadding: EdgeInsets.zero,
                      title: Padding(
                        padding: const EdgeInsets.only(bottom: 4.0),
                        child: Text(
                          'Blocked Users (${profileProvider.blockedProfiles.length})',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ),
                      subtitle: Text(
                        AppLocalizations.of(context)
                                ?.translate("The people you blocked are displayed here.") ??
                            "The people you blocked are displayed here.",
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: Colors.grey, fontSize: 14),
                      ),
                      trailing: SvgPicture.asset(
                        "assets/icons/Arrow - Right 2.svg",
                        colorFilter: ColorFilter.mode(
                          Theme.of(context).indicatorColor,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                    if (legalPages.isNotEmpty) ...[
                      const Divider(),
                      ...legalPages.map(
                        (page) => ListTile(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => Loream(
                                  title: (page.title ?? '').toString(),
                                  discription: (page.description ?? '').toString(),
                                ),
                              ),
                            );
                          },
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            (page.title ?? 'Policy').toString(),
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          trailing: SvgPicture.asset(
                            "assets/icons/Arrow - Right 2.svg",
                            colorFilter: ColorFilter.mode(
                              Theme.of(context).indicatorColor,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
