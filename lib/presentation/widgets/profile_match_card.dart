import 'dart:ui';

import 'package:dating/core/config.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/language/localization/app_localization.dart';
import 'package:dating/presentation/firebase/chat_service.dart' show ChatServices;
import 'package:flutter/material.dart';

/// Responsive, overflow-safe profile card shared across Explore/Match tabs
/// (`New Match`, `Liked Me`, `Favourites`, `Passed`) and `Blocked Users`.
class ProfileMatchCard extends StatelessWidget {
  final String name;
  final dynamic age;
  final String bio;
  final String distance;
  final dynamic matchRatio;
  final List<String>? images;
  final VoidCallback? onTap;
  final Widget? trailingActions;
  final bool wideLayout;

  const ProfileMatchCard({
    super.key,
    required this.name,
    this.age,
    this.bio = '',
    this.distance = '',
    this.matchRatio,
    this.images,
    this.onTap,
    this.trailingActions,
    this.wideLayout = false,
  });

  /// Formats distance cleanly without duplicating "Away" or producing
  /// awkward labels like "Distance unavailable Away".
  static String formatDistanceLabel(String rawDistance, {String awayWord = 'Away'}) {
    final trimmed = rawDistance.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'null') {
      return '';
    }
    final lower = trimmed.toLowerCase();
    if (lower.contains('unavailable') ||
        lower.contains('unknown') ||
        lower.contains('nearby') ||
        lower.contains(awayWord.toLowerCase()) ||
        lower.contains('away')) {
      return trimmed;
    }
    return '$trimmed $awayWord';
  }

  static String formatMatchPercent(dynamic ratio) {
    if (ratio == null) return '0';
    final raw = ratio.toString().trim();
    if (raw.isEmpty || raw.toLowerCase() == 'null') return '0';
    final parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite) {
      return raw.split('.').first;
    }
    return parsed.clamp(0, 100).round().toString();
  }

  static String resolvePrimaryPhotoUrl(List<String>? images) {
    if (images == null || images.isEmpty) return '';
    for (final candidate in images) {
      final cleaned = ChatServices.firstProfileImage(candidate);
      if (cleaned.isNotEmpty) {
        return ChatServices.resolveAvatarUrl(cleaned, Config.baseUrl);
      }
    }
    return '';
  }

  String _formatTitle() {
    final cleanName = name.trim().isEmpty || name.trim().toLowerCase() == 'null'
        ? 'Member'
        : name.trim();
    final cleanAge = (age ?? '').toString().trim();
    if (cleanAge.isEmpty || cleanAge.toLowerCase() == 'null' || cleanAge == '0') {
      return cleanName;
    }
    return '$cleanName, $cleanAge';
  }

  String _formatBio() {
    final clean = bio.trim();
    if (clean.isEmpty || clean.toLowerCase() == 'null') return '';
    return clean;
  }

  @override
  Widget build(BuildContext context) {
    final photoUrl = resolvePrimaryPhotoUrl(images);
    final matchLabel = AppLocalizations.of(context)?.translate('Match') ?? 'Match';
    final awayWord = AppLocalizations.of(context)?.translate('Away') ?? 'Away';
    final distanceLabel = formatDistanceLabel(distance, awayWord: awayWord);
    final matchPercent = formatMatchPercent(matchRatio);
    final titleText = _formatTitle();
    final bioText = _formatBio();

    const borderRadius = BorderRadius.all(Radius.circular(24));

    return Material(
      color: Colors.transparent,
      borderRadius: borderRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: Container(
          decoration: const BoxDecoration(
            borderRadius: borderRadius,
            color: Color(0xFF1F1926),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: borderRadius,
            border: Border.all(
              color: AppColors.appColor,
              width: 3,
            ),
          ),
          child: ClipRRect(
            borderRadius: borderRadius,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Background photo with dark-rose fallback placeholder
                _buildPhotoOrPlaceholder(photoUrl),

                // 2. Full-width bottom gradient scrim for legible white text
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.42, 0.72, 1.0],
                        colors: [
                          Colors.black.withOpacity(0.12),
                          Colors.transparent,
                          AppColors.appColor.withOpacity(0.55),
                          const Color(0xE6C2185B),
                        ],
                      ),
                    ),
                  ),
                ),

                // 3. Top match percentage pill (auto-sized, never cramped)
                Align(
                  alignment: wideLayout ? Alignment.topRight : Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.only(right: wideLayout ? 24 : 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.appColor,
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(14),
                        ),
                      ),
                      child: Text(
                        '$matchPercent% $matchLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ),
                ),

                // 4. Bottom content bounded cleanly to card edges (zero overflow)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: wideLayout
                      ? _buildWideBottom(
                          context: context,
                          titleText: titleText,
                          bioText: bioText,
                          distanceLabel: distanceLabel,
                        )
                      : _buildGridBottom(
                          context: context,
                          titleText: titleText,
                          bioText: bioText,
                          distanceLabel: distanceLabel,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoOrPlaceholder(String photoUrl) {
    final fallback = Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF2D2235),
            Color(0xFF1A1423),
          ],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 42),
          child: Icon(
            Icons.person_rounded,
            size: 64,
            color: Colors.white.withOpacity(0.22),
          ),
        ),
      ),
    );

    if (photoUrl.isEmpty) {
      return fallback;
    }

    return Image.network(
      photoUrl,
      fit: BoxFit.cover,
      cacheWidth: wideLayout ? 720 : 480,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => fallback,
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0.0 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          child: child,
        );
      },
      loadingBuilder: (context, child, loadingProgress) {
        if (loadingProgress == null) return child;
        return fallback;
      },
    );
  }

  Widget _buildDistancePill(BuildContext context, String distanceLabel) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.32),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white.withOpacity(0.28),
              width: 0.8,
            ),
          ),
          child: Text(
            distanceLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ),
    );
  }

  Widget _buildGridBottom({
    required BuildContext context,
    required String titleText,
    required String bioText,
    required String distanceLabel,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (distanceLabel.isNotEmpty) ...[
          _buildDistancePill(context, distanceLabel),
          const SizedBox(height: 8),
        ],
        Text(
          titleText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
                shadows: const [
                  Shadow(color: Colors.black45, blurRadius: 4, offset: Offset(0, 1)),
                ],
              ),
        ),
        if (bioText.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            bioText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.white.withOpacity(0.92),
                  fontSize: 11.5,
                  height: 1.25,
                ),
          ),
        ],
      ],
    );
  }

  Widget _buildWideBottom({
    required BuildContext context,
    required String titleText,
    required String bioText,
    required String distanceLabel,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (distanceLabel.isNotEmpty) ...[
                _buildDistancePill(context, distanceLabel),
                const SizedBox(height: 6),
              ],
              Text(
                titleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      shadows: const [
                        Shadow(color: Colors.black45, blurRadius: 4, offset: Offset(0, 1)),
                      ],
                    ),
              ),
              if (bioText.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  bioText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Colors.white.withOpacity(0.92),
                        fontSize: 12,
                      ),
                ),
              ],
            ],
          ),
        ),
        if (trailingActions != null) ...[
          const SizedBox(width: 12),
          trailingActions!,
        ],
      ],
    );
  }
}
