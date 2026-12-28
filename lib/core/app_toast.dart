import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';

enum AppToastTone { success, error, info, warning }

/// Consistent, dark/light-theme-aware user feedback helper with duplicate
/// suppression and optional safe Undo support for reversible actions.
class AppToast {
  static String? _lastMessage;
  static DateTime? _lastShownAt;

  static const Duration _dedupeWindow = Duration(milliseconds: 1500);

  static bool _shouldSuppressDuplicate(String message) {
    final now = DateTime.now();
    if (_lastMessage == message &&
        _lastShownAt != null &&
        now.difference(_lastShownAt!) < _dedupeWindow) {
      return true;
    }
    _lastMessage = message;
    _lastShownAt = now;
    return false;
  }

  static void resetDedupeForTest() {
    _lastMessage = null;
    _lastShownAt = null;
  }

  static void success(BuildContext? context, String message) {
    show(context, message, tone: AppToastTone.success);
  }

  static void error(BuildContext? context, String message) {
    show(context, message, tone: AppToastTone.error);
  }

  static void info(BuildContext? context, String message) {
    show(context, message, tone: AppToastTone.info);
  }

  static void warning(BuildContext? context, String message) {
    show(context, message, tone: AppToastTone.warning);
  }

  static void show(
    BuildContext? context,
    String message, {
    AppToastTone tone = AppToastTone.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    final trimmed = message.trim();
    if (trimmed.isEmpty || _shouldSuppressDuplicate(trimmed)) return;

    final messenger = _resolveMessenger(context);
    if (messenger == null) {
      try {
        Fluttertoast.showToast(msg: trimmed);
      } catch (_) {}
      return;
    }

    final theme = context != null ? Theme.of(context) : null;
    final colors = _toneColors(tone, theme?.brightness == Brightness.dark);

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: duration,
        backgroundColor: colors.background,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Row(
          children: [
            Icon(colors.icon, color: colors.foreground, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                trimmed,
                style: TextStyle(
                  color: colors.foreground,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Displays a floating confirmation bar with an Undo button.
  ///
  /// ONLY use for technically safe, reversible operations (e.g., dismissing a
  /// notification or toggling a reversible UI preference). Never use for
  /// payments, account deletion, or sent messages.
  static void withUndo(
    BuildContext context, {
    required String message,
    required VoidCallback onUndo,
    String undoLabel = 'Undo',
    Duration duration = const Duration(seconds: 4),
  }) {
    final trimmed = message.trim();
    if (trimmed.isEmpty) return;

    final messenger = _resolveMessenger(context);
    if (messenger == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF262A36) : const Color(0xFF1E222D);

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: duration,
        backgroundColor: bg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
          trimmed,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        action: SnackBarAction(
          label: undoLabel,
          textColor: const Color(0xFFFF6B81),
          onPressed: onUndo,
        ),
      ),
    );
  }

  static ScaffoldMessengerState? _resolveMessenger(BuildContext? context) {
    if (context == null || !context.mounted) return null;
    return ScaffoldMessenger.maybeOf(context);
  }

  static _TonePalette _toneColors(AppToastTone tone, bool isDark) {
    switch (tone) {
      case AppToastTone.success:
        return _TonePalette(
          background: isDark ? const Color(0xFF14532D) : const Color(0xFF15803D),
          foreground: Colors.white,
          icon: Icons.check_circle_outline_rounded,
        );
      case AppToastTone.error:
        return _TonePalette(
          background: isDark ? const Color(0xFF7F1D1D) : const Color(0xFFB91C1C),
          foreground: Colors.white,
          icon: Icons.error_outline_rounded,
        );
      case AppToastTone.warning:
        return _TonePalette(
          background: isDark ? const Color(0xFF78350F) : const Color(0xFFB45309),
          foreground: Colors.white,
          icon: Icons.warning_amber_rounded,
        );
      case AppToastTone.info:
        return _TonePalette(
          background: isDark ? const Color(0xFF262A36) : const Color(0xFF1F2937),
          foreground: Colors.white,
          icon: Icons.info_outline_rounded,
        );
    }
  }
}

class _TonePalette {
  final Color background;
  final Color foreground;
  final IconData icon;

  const _TonePalette({
    required this.background,
    required this.foreground,
    required this.icon,
  });
}
