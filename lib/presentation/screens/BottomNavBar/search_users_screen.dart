import 'dart:async';
import 'package:dating/core/api.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/other/profileAbout/detailprovider.dart';
import 'package:dating/presentation/screens/other/profileAbout/detailscreen.dart';
import 'package:dating/presentation/screens/splash_bording/onBordingProvider/onbording_provider.dart';
import 'package:dating/presentation/widgets/other_widget.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Direct global user search screen (accessible from Home AppBar).
class SearchUsersScreen extends StatefulWidget {
  static const String searchUsersRoute = '/searchUsers';
  const SearchUsersScreen({super.key});

  @override
  State<SearchUsersScreen> createState() => _SearchUsersScreenState();
}

class _SearchUsersScreenState extends State<SearchUsersScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Api _api = Api();
  Timer? _debounce;
  bool _isLoading = false;
  bool _isOpeningProfile = false;
  String? _errorMsg;
  List<Map<String, dynamic>> _results = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _runSearch('');
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _runSearch(value.trim());
    });
    setState(() {});
  }

  Future<void> _runSearch(String query) async {
    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    final uid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? '').toString();
    if (uid.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      final response = await _api.sendRequest.post(
        '${Config.baseUrlApi}${Config.searchUsersApi}',
        data: {
          'uid': uid,
          'query': query,
          'lats': homeProv.lat?.toString() ?? '',
          'longs': homeProv.long?.toString() ?? '',
        },
      );
      if (!mounted) return;
      final data = response.data is Map ? Map<String, dynamic>.from(response.data as Map) : {};
      final rawList = data['profilelist'];
      final list = rawList is List
          ? rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _results = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMsg = 'Unable to search users right now. Please try again.';
      });
    }
  }

  Future<void> _openProfile(Map<String, dynamic> user) async {
    if (_isOpeningProfile) return;
    final profileId = (user['profile_id'] ?? '').toString().trim();
    if (profileId.isEmpty) return;
    final homeProv = Provider.of<HomeProvider>(context, listen: false);
    final uid = (homeProv.uid ?? homeProv.userlocalDataOrNull?.userLogin?.id ?? '').toString();
    if (uid.isEmpty) return;

    setState(() => _isOpeningProfile = true);
    try {
      final lat = Provider.of<OnBordingProvider>(context, listen: false).lat ?? homeProv.lat;
      final long = Provider.of<OnBordingProvider>(context, listen: false).long ?? homeProv.long;
      final detailProv = Provider.of<DetailProvider>(context, listen: false);
      detailProv.updateIsMatch(false);
      detailProv.status = '1';
      await detailProv.detailsApi(
        uid: uid,
        lat: (lat ?? '').toString(),
        long: (long ?? '').toString(),
        profileId: profileId,
      );
      if (!mounted) return;
      await Navigator.pushNamed(context, DetailScreen.detailScreenRoute);
    } finally {
      if (mounted) {
        setState(() => _isOpeningProfile = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: const BackButtons(),
        title: Text(
          'Search Users',
          style: theme.textTheme.headlineSmall?.copyWith(fontSize: 20),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: _onQueryChanged,
                textInputAction: TextInputAction.search,
                onSubmitted: (v) => _runSearch(v.trim()),
                style: theme.textTheme.bodyMedium,
                decoration: InputDecoration(
                  hintText: 'Search people by name or bio...',
                  hintStyle: theme.textTheme.bodySmall,
                  prefixIcon: Icon(Icons.search_rounded, color: AppColors.appColor),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.close_rounded, color: theme.hintColor),
                          onPressed: () {
                            _searchController.clear();
                            _runSearch('');
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: theme.cardColor,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: theme.dividerTheme.color ?? theme.dividerColor,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(
                      color: theme.dividerTheme.color ?? theme.dividerColor,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: AppColors.appColor, width: 1.5),
                  ),
                ),
              ),
            ),
            if (_isOpeningProfile)
              LinearProgressIndicator(color: AppColors.appColor, minHeight: 2),
            Expanded(
              child: _isLoading
                  ? Center(child: CircularProgressIndicator(color: AppColors.appColor))
                  : _errorMsg != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.error_outline_rounded, size: 42, color: AppColors.appColor),
                                const SizedBox(height: 12),
                                Text(_errorMsg!, textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                                const SizedBox(height: 12),
                                TextButton(
                                  onPressed: () => _runSearch(_searchController.text.trim()),
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _results.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.person_search_rounded, size: 52, color: theme.hintColor),
                                    const SizedBox(height: 12),
                                    Text(
                                      _searchController.text.trim().isEmpty
                                          ? 'No users available right now.'
                                          : 'No users found for "${_searchController.text.trim()}"',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              cacheExtent: 250,
                              itemCount: _results.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final user = _results[index];
                                final name = (user['profile_name'] ?? 'Member').toString().trim();
                                final age = (user['profile_age'] ?? '').toString().trim();
                                final bio = (user['profile_bio'] ?? '').toString().trim();
                                final dist = (user['profile_distance'] ?? '').toString().trim();
                                final isVerified = (user['is_verify'] ?? '0').toString() == '2';
                                final imgs = user['profile_images'] is List ? user['profile_images'] as List : const [];
                                final rawImg = imgs.isNotEmpty ? imgs.first.toString() : '';
                                final avatarUrl = rawImg.isNotEmpty
                                    ? ChatServices.resolveAvatarUrl(rawImg, Config.baseUrl)
                                    : '';

                                return InkWell(
                                  onTap: () => _openProfile(user),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: theme.cardColor,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: theme.dividerTheme.color ?? theme.dividerColor,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 28,
                                          backgroundColor: AppColors.appColor.withOpacity(0.12),
                                          backgroundImage: avatarUrl.isNotEmpty
                                              ? ResizeImage(NetworkImage(avatarUrl), width: 140)
                                              : null,
                                          onBackgroundImageError: avatarUrl.isNotEmpty ? (_, __) {} : null,
                                          child: avatarUrl.isEmpty
                                              ? Icon(Icons.person_rounded, color: AppColors.appColor)
                                              : null,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      age.isNotEmpty && age != 'null' ? '$name, $age' : name,
                                                      style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  if (isVerified) ...[
                                                    const SizedBox(width: 5),
                                                    const Icon(Icons.verified_rounded, color: Color(0xFF3897F0), size: 17),
                                                  ],
                                                ],
                                              ),
                                              if (dist.isNotEmpty && !dist.toLowerCase().contains('unavailable')) ...[
                                                const SizedBox(height: 2),
                                                Text(
                                                  dist,
                                                  style: theme.textTheme.bodySmall?.copyWith(
                                                    color: AppColors.appColor,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                              if (bio.isNotEmpty) ...[
                                                const SizedBox(height: 3),
                                                Text(
                                                  bio,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: theme.textTheme.bodySmall,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        Icon(Icons.chevron_right_rounded, color: theme.hintColor),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
