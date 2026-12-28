import 'package:dating/core/app_toast.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/widgets/other_widget.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/ui.dart';
import '../../../language/localization/app_localization.dart';

class NotificationPage extends StatefulWidget {
  static const String notificationRoute = "/notificationPage";
  const NotificationPage({super.key});

  @override
  State<NotificationPage> createState() => _NotificationPageState();
}

class _NotificationPageState extends State<NotificationPage> {
  late HomeProvider homeProvider;
  final Set<String> _dismissedKeys = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Provider.of<HomeProvider>(context, listen: false).notificationApi();
    });
  }

  @override
  void dispose() {
    homeProvider.isNotification = true;
    super.dispose();
  }

  String _itemKey(dynamic item, int index) {
    final id = item.id?.toString() ?? '';
    if (id.isNotEmpty) return 'notif_$id';
    return 'notif_${index}_${item.title ?? ''}_${item.datetime ?? ''}';
  }

  void _dismissWithUndo(String key, String title) {
    setState(() {
      _dismissedKeys.add(key);
    });
    AppToast.withUndo(
      context,
      message: title.isNotEmpty ? 'Dismissed "$title"' : 'Notification dismissed',
      onUndo: () {
        if (!mounted) return;
        setState(() {
          _dismissedKeys.remove(key);
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    homeProvider = Provider.of<HomeProvider>(context);
    final rawItems = homeProvider.isNotification
        ? const []
        : (homeProvider.notificationModel.notificationData ?? const []);
    final visibleEntries = <MapEntry<String, dynamic>>[];
    for (int i = 0; i < rawItems.length; i++) {
      final key = _itemKey(rawItems[i], i);
      if (!_dismissedKeys.contains(key)) {
        visibleEntries.add(MapEntry(key, rawItems[i]));
      }
    }
    final borderColor =
        Theme.of(context).dividerTheme.color ?? Theme.of(context).dividerColor;

    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        leading: const BackButtons(),
        title: Text(
          AppLocalizations.of(context)?.translate("Notifications") ??
              "Notifications",
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: homeProvider.isNotification
          ? Center(
              child: CircularProgressIndicator(color: AppColors.appColor),
            )
          : visibleEntries.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.notifications_none_rounded,
                          size: 56,
                          color: AppColors.appColor.withOpacity(0.7),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          "No new notifications",
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          "Looks like you haven't received any notifications yet.",
                          style: Theme.of(context).textTheme.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: AppColors.appColor,
                  onRefresh: () async {
                    setState(() => _dismissedKeys.clear());
                    await homeProvider.notificationApi();
                  },
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: visibleEntries.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final entry = visibleEntries[index];
                      final itemKey = entry.key;
                      final item = entry.value;
                      final title = (item.title ?? '').toString();
                      final dateStr =
                          (item.datetime ?? '').toString().split(" ").first;
                      return Dismissible(
                        key: ValueKey<String>(itemKey),
                        direction: DismissDirection.endToStart,
                        onDismissed: (_) => _dismissWithUndo(itemKey, title),
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: AppColors.appColor.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.archive_outlined,
                            color: AppColors.appColor,
                          ),
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Theme.of(context).cardColor,
                            border: Border.all(color: borderColor),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge
                                          ?.copyWith(fontWeight: FontWeight.w600),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      (item.description ?? '').toString(),
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (dateStr.isNotEmpty)
                                    Text(
                                      dateStr,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  const SizedBox(height: 2),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () =>
                                        _dismissWithUndo(itemKey, title),
                                    child: Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: Icon(
                                        Icons.close_rounded,
                                        size: 16,
                                        color: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.color,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
