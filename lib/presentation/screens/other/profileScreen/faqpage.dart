import 'package:dating/core/ui.dart';
import 'package:dating/presentation/screens/other/profileScreen/profile_provider.dart';
import 'package:dating/presentation/widgets/other_widget.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../language/localization/app_localization.dart';

class FaqPage extends StatefulWidget {
  static const String faqRoute = "/faqPage";
  const FaqPage({super.key});

  @override
  State<FaqPage> createState() => _FaqPageState();
}

class _FaqPageState extends State<FaqPage> {
  late ProfileProvider profileProvider;

  @override
  void initState() {
    super.initState();
    profileProvider = Provider.of<ProfileProvider>(context, listen: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          profileProvider.faqItems.isEmpty &&
          !profileProvider.isFaqLoading &&
          profileProvider.faqError == null) {
        profileProvider.faqApi(context);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    profileProvider = Provider.of<ProfileProvider>(context);
    final items = profileProvider.faqItems;

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        elevation: 0,
        leading: const BackButtons(),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        title: Text(
          AppLocalizations.of(context)?.translate("Help Center") ??
              AppLocalizations.of(context)?.translate("Faq") ??
              "Help Center",
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: profileProvider.isFaqLoading && items.isEmpty
            ? Center(child: CircularProgressIndicator(color: AppColors.appColor))
            : profileProvider.faqError != null && items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.help_outline_rounded, size: 48, color: Colors.grey),
                          const SizedBox(height: 12),
                          Text(
                            profileProvider.faqError!,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            key: const Key('faq-retry'),
                            onPressed: () => profileProvider.faqApi(context),
                            child: Text(
                              AppLocalizations.of(context)?.translate("Retry") ?? "Retry",
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : items.isEmpty
                    ? RefreshIndicator(
                        color: AppColors.appColor,
                        onRefresh: () => profileProvider.faqApi(context),
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 120),
                            const Icon(Icons.help_outline_rounded, size: 52, color: Colors.grey),
                            const SizedBox(height: 12),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Text(
                                AppLocalizations.of(context)?.translate("No FAQs available yet.") ??
                                    "No FAQs available yet.",
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        color: AppColors.appColor,
                        onRefresh: () => profileProvider.faqApi(context),
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final question = (item.question ?? '').trim();
                            final answer = (item.answer ?? '').trim();
                            return Card(
                              color: Theme.of(context).cardColor,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: Theme.of(context).dividerTheme.color ??
                                      Theme.of(context).dividerColor,
                                ),
                              ),
                              child: ExpansionTile(
                                shape: const Border(),
                                collapsedShape: const Border(),
                                title: Text(
                                  question.isEmpty ? 'Question ${index + 1}' : question,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        answer.isEmpty ? 'No answer provided.' : answer,
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              height: 1.45,
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
      ),
    );
  }
}
