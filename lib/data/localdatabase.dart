import 'dart:convert';
import 'dart:developer';

import 'package:shared_preferences/shared_preferences.dart';

/// Manages application-level persistent storage with schema versioning
/// and seamless backward-compatibility migrations across app upgrades.
class Preferences {
  static const int currentSchemaVersion = 2;
  static const String schemaVersionKey = "storage_schema_version";
  static const String _userLoginKey = "UserLogin";
  static const String _legacyUserLoginKey = "UserLogn";
  static const String _authTokenKey = "AuthToken";
  static const String _tokenExpiresAtKey = "AuthTokenExpiresAt";
  static const String _isLoginKey = "isLogin";
  static const String _onboardingKey = "Onbording";

  static String? _cachedAuthToken;

  /// Validates that a normalized session payload contains a real user ID.
  static bool hasValidUserId(Map<String, dynamic> normalized) {
    final userLogin = normalized["UserLogin"];
    if (userLogin is! Map) return false;
    final id = (userLogin["id"] ?? "").toString().trim();
    return id.isNotEmpty && id.toLowerCase() != "null" && id != "0";
  }

  /// Persists the opaque Bearer session token returned by login/signup.
  static Future<void> saveAuthToken(String token, {String? expiresAt}) async {
    final clean = token.trim();
    if (clean.isEmpty) return;
    _cachedAuthToken = clean;
    final instance = await SharedPreferences.getInstance();
    await instance.setString(_authTokenKey, clean);
    if (expiresAt != null && expiresAt.trim().isNotEmpty) {
      await instance.setString(_tokenExpiresAtKey, expiresAt.trim());
    }
  }

  /// Returns the currently persisted Bearer session token, or `null`.
  static Future<String?> getAuthToken() async {
    if (_cachedAuthToken != null && _cachedAuthToken!.isNotEmpty) {
      return _cachedAuthToken;
    }
    final instance = await SharedPreferences.getInstance();
    final stored = instance.getString(_authTokenKey)?.trim();
    if (stored == null || stored.isEmpty || stored == "null") {
      _cachedAuthToken = null;
      return null;
    }
    _cachedAuthToken = stored;
    return stored;
  }

  /// Returns ISO-8601 UTC expiry timestamp of the stored Bearer token, if any.
  static Future<String?> getTokenExpiresAt() async {
    final instance = await SharedPreferences.getInstance();
    final raw = instance.getString(_tokenExpiresAtKey)?.trim();
    return (raw == null || raw.isEmpty) ? null : raw;
  }

  /// Saves user session details with guaranteed normalization.
  /// Accepts either a JSON String or a Map.
  /// Persists `auth_token` when present while preserving any previously stored
  /// token on profile-refresh payloads (`edit_profile.php`, `pro_image.php`).
  static Future<void> saveUserDetails(dynamic userData) async {
    if (userData == null) return;
    Map<String, dynamic> normalizedMap = _normalizeUserData(userData);
    if (!hasValidUserId(normalizedMap)) {
      log("[Preferences] Refused to save session without a valid UserLogin.id.");
      return;
    }
    SharedPreferences instance = await SharedPreferences.getInstance();
    String serialized = jsonEncode(normalizedMap);

    await instance.setString(_userLoginKey, serialized);
    await instance.setBool(_isLoginKey, true);
    await instance.setBool(_onboardingKey, false);
    await instance.setInt(schemaVersionKey, currentSchemaVersion);
    await instance.remove(_legacyUserLoginKey);

    final extractedToken = _extractTopLevelField(userData, 'auth_token');
    final extractedExpiry = _extractTopLevelField(userData, 'token_expires_at');
    if (extractedToken != null && extractedToken.isNotEmpty) {
      await saveAuthToken(extractedToken, expiresAt: extractedExpiry);
    }

    log("[Preferences] Normalized user session saved (Schema v$currentSchemaVersion).");
  }

  static String? _extractTopLevelField(dynamic input, String key) {
    Map<String, dynamic>? source;
    if (input is Map) {
      source = Map<String, dynamic>.from(input);
    } else if (input is String) {
      try {
        dynamic parsed = jsonDecode(input);
        if (parsed is String) parsed = jsonDecode(parsed);
        if (parsed is Map) source = Map<String, dynamic>.from(parsed);
      } catch (_) {}
    }
    final raw = source?[key]?.toString().trim();
    return (raw == null || raw.isEmpty || raw == 'null') ? null : raw;
  }

  /// Fetches the user session as a normalized JSON String.
  /// Guaranteed compatible with existing consumers:
  /// - `userModelFromJson(value)`
  /// - `jsonDecode(value)["UserLogin"]["id"]`
  /// Returns empty string `""` (and clears corrupt storage) if no valid session exists.
  static Future<String> fetchUserDetails() async {
    SharedPreferences instance = await SharedPreferences.getInstance();

    String? raw = instance.getString(_userLoginKey) ??
        instance.getString(_legacyUserLoginKey);

    if (raw == null || raw.trim().isEmpty || raw == "null") {
      return "";
    }

    try {
      dynamic decoded = jsonDecode(raw);

      // Handle accidental double-encoding
      if (decoded is String) {
        decoded = jsonDecode(decoded);
      }

      if (decoded is Map) {
        Map<String, dynamic> normalized = _normalizeUserData(decoded);
        if (hasValidUserId(normalized)) {
          return jsonEncode(normalized);
        }
      }
    } catch (e) {
      log("[Preferences] Clearing corrupt session details: $e");
    }

    await clear();
    return "";
  }

  /// Direct helper: returns true if a valid user session is stored.
  static Future<bool> isLoggedIn() async {
    String session = await fetchUserDetails();
    return session.isNotEmpty;
  }

  /// Alias for [isLoggedIn] used by startup and session guards.
  static Future<bool> hasValidSession() => isLoggedIn();

  /// Direct helper: returns current logged-in User ID, or null.
  static Future<String?> getUserId() async {
    String session = await fetchUserDetails();
    if (session.isEmpty) return null;
    try {
      Map decoded = jsonDecode(session);
      return decoded["UserLogin"]?["id"]?.toString();
    } catch (_) {
      return null;
    }
  }

  /// Direct helper: returns the inner UserLogin Map directly.
  static Future<Map<String, dynamic>?> getUserLoginMap() async {
    String session = await fetchUserDetails();
    if (session.isEmpty) return null;
    try {
      Map decoded = jsonDecode(session);
      if (decoded["UserLogin"] is Map) {
        return Map<String, dynamic>.from(decoded["UserLogin"]);
      }
    } catch (_) {}
    return null;
  }

  static Future getDataFromLocal({required var key}) async {
    SharedPreferences instance = await SharedPreferences.getInstance();
    return instance.getString(key);
  }

  static Future setDatawithKeyFromLocal(
      {required var key, required var data}) async {
    SharedPreferences instance = await SharedPreferences.getInstance();
    await instance.setString(key, jsonEncode(data));
  }

  /// Logs out user by clearing session credentials and Bearer token.
  /// Preserves critical app settings (theme, language, onboarding completed flag, schema version).
  static Future<void> clear() async {
    _cachedAuthToken = null;
    SharedPreferences instance = await SharedPreferences.getInstance();
    await instance.remove(_userLoginKey);
    await instance.remove(_legacyUserLoginKey);
    await instance.remove(_authTokenKey);
    await instance.remove(_tokenExpiresAtKey);
    await instance.setBool(_isLoginKey, false);
    // Explicitly keep Onbording: false so returning user goes straight to AuthScreen
    await instance.setBool(_onboardingKey, false);
    log("[Preferences] User session cleared. App preferences preserved.");
  }

  /// Hard factory wipe (only use if resetting the entire app).
  static Future<void> hardReset() async {
    _cachedAuthToken = null;
    SharedPreferences instance = await SharedPreferences.getInstance();
    await instance.clear();
    log("[Preferences] Storage hard reset complete.");
  }

  /// Normalizes incoming user payload into standard shape.
  static Map<String, dynamic> _normalizeUserData(dynamic input) {
    Map<String, dynamic> source = {};

    if (input is String) {
      try {
        dynamic parsed = jsonDecode(input);
        if (parsed is String) parsed = jsonDecode(parsed);
        if (parsed is Map) source = Map<String, dynamic>.from(parsed);
      } catch (_) {
        return {};
      }
    } else if (input is Map) {
      source = Map<String, dynamic>.from(input);
    }

    Map<String, dynamic>? userLoginData;
    if (source["UserLogin"] is Map) {
      userLoginData = Map<String, dynamic>.from(source["UserLogin"]);
    } else if (source["UserLogn"] is Map) {
      userLoginData = Map<String, dynamic>.from(source["UserLogn"]);
    } else if (source["user_login"] is Map) {
      userLoginData = Map<String, dynamic>.from(source["user_login"]);
    } else if (source.containsKey("id") || source.containsKey("mobile")) {
      userLoginData = Map<String, dynamic>.from(source);
    }

    // Defense-in-depth: never persist plaintext/hashed user passwords in local storage.
    userLoginData?.remove("password");

    return {
      "UserLogin": userLoginData ?? {},
      "Result": source["Result"] ?? "true",
      "ResponseCode": source["ResponseCode"] ?? "200",
      "ResponseMsg": source["ResponseMsg"] ?? "Login successfully",
    };
  }
}

/// Runs at app bootstrap to migrate legacy storage versions to the current schema.
class StorageMigrationService {
  static Future<void> runMigrations() async {
    try {
      SharedPreferences prefs = await SharedPreferences.getInstance();
      int existingVersion = prefs.getInt(Preferences.schemaVersionKey) ?? 1;

      if (existingVersion < Preferences.currentSchemaVersion) {
        log("[StorageMigration] Upgrading storage schema from v$existingVersion to v${Preferences.currentSchemaVersion}...");

        // Migration step: v1 -> v2 (Legacy UserLogn / payload normalization)
        String? legacyUser = prefs.getString("UserLogn");
        String? currentUser = prefs.getString("UserLogin");

        if ((currentUser == null || currentUser.isEmpty) && legacyUser != null && legacyUser.isNotEmpty) {
          log("[StorageMigration] Migrating legacy UserLogn key to UserLogin...");
          await Preferences.saveUserDetails(legacyUser);
        } else if (currentUser != null && currentUser.isNotEmpty) {
          // Normalize existing session format
          await Preferences.saveUserDetails(currentUser);
        }

        await prefs.remove("UserLogn");
        await prefs.setInt(Preferences.schemaVersionKey, Preferences.currentSchemaVersion);
        log("[StorageMigration] Migration to schema v${Preferences.currentSchemaVersion} completed successfully.");
      }
    } catch (e) {
      log("[StorageMigration] Migration warning: $e");
    }
  }
}
