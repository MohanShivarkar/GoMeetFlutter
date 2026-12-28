import 'dart:convert';

import 'package:dating/core/api.dart';
import 'package:dating/core/config.dart';
import 'package:dating/core/error_tracker.dart';
import 'package:flutter/foundation.dart';

/// Server-controlled feature flags with safe defaults and in-memory TTL cache.
///
/// Flags allow disabling problematic features (e.g., video calling, voice notes,
/// web push, Razorpay checkout) from the backend without deploying a new PWA
/// bundle. Flags NEVER grant authorization or bypass server-side checks.
class FeatureFlagService extends ChangeNotifier {
  FeatureFlagService._();

  static final FeatureFlagService instance = FeatureFlagService._();

  static const Duration defaultCacheTtl = Duration(minutes: 5);

  /// Safe defaults — all existing features remain enabled if the flag endpoint
  /// is unreachable or not yet migrated on the server.
  static const Map<String, bool> safeDefaults = {
    'discovery_v2': true,
    'web_push_notifications': true,
    'voice_notes': true,
    'video_calling': true,
    'premium_plans': true,
    'razorpay_checkout': true,
    'totp_mfa': true,
    'experimental_ui': false,
  };

  final Map<String, bool> _flags = Map<String, bool>.from(safeDefaults);
  DateTime? _lastFetchedAt;
  bool _isRefreshing = false;

  Map<String, bool> get allFlags => Map<String, bool>.unmodifiable(_flags);
  DateTime? get lastFetchedAt => _lastFetchedAt;

  bool isEnabled(String flagKey, {bool? fallback}) {
    if (_flags.containsKey(flagKey)) {
      return _flags[flagKey]!;
    }
    if (safeDefaults.containsKey(flagKey)) {
      return safeDefaults[flagKey]!;
    }
    return fallback ?? false;
  }

  bool get isCacheFresh {
    final ts = _lastFetchedAt;
    if (ts == null) return false;
    return DateTime.now().difference(ts) < defaultCacheTtl;
  }

  /// Applies a parsed server payload `{ "flags": { ... } }` safely.
  void applyServerPayload(dynamic rawData) {
    dynamic data = rawData;
    if (data is String) {
      try {
        data = jsonDecode(data);
      } catch (_) {
        return;
      }
    }
    if (data is! Map) return;
    final dynamic rawFlags = data['flags'];
    if (rawFlags is! Map) return;

    bool changed = false;
    rawFlags.forEach((key, val) {
      final k = key.toString();
      final parsed = _parseBool(val);
      if (parsed != null && _flags[k] != parsed) {
        _flags[k] = parsed;
        changed = true;
      }
    });
    _lastFetchedAt = DateTime.now();
    if (changed) {
      notifyListeners();
    }
  }

  static bool? _parseBool(dynamic val) {
    if (val is bool) return val;
    if (val is num) return val != 0;
    if (val is String) {
      final lower = val.trim().toLowerCase();
      if (lower == 'true' || lower == '1' || lower == 'yes') return true;
      if (lower == 'false' || lower == '0' || lower == 'no') return false;
    }
    return null;
  }

  /// Resets flags back to [safeDefaults] (useful in tests or logout).
  void resetToDefaults() {
    _flags
      ..clear()
      ..addAll(safeDefaults);
    _lastFetchedAt = null;
    notifyListeners();
  }

  /// Non-blocking refresh from `/api/feature_flags.php`. Never throws.
  Future<void> refresh({bool force = false}) async {
    if (_isRefreshing) return;
    if (!force && isCacheFresh) return;
    _isRefreshing = true;
    try {
      final api = Api();
      final response = await api.sendRequest
          .get('${Config.baseUrlApi}${Config.featureFlagsApi}')
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        applyServerPayload(response.data);
      }
    } catch (e, st) {
      // Graceful degradation: retain existing/default flags without blocking UX.
      ErrorTracker.instance.captureError(
        e,
        st,
        source: 'feature_flags',
      );
    } finally {
      _isRefreshing = false;
    }
  }
}
