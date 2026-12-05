import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/models/untis_models.dart';

/// Persists profiles, credentials (secure storage), JSON data snapshots per
/// profile, grade books and global settings.
class LocalCache {
  LocalCache({
    FlutterSecureStorage? secureStorage,
    Future<SharedPreferences>? prefsFuture,
  })  : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              // The data-protection keychain needs a paid signing team; the
              // classic keychain works for self-signed/unsigned builds.
              mOptions: MacOsOptions(usesDataProtectionKeychain: false),
            ),
        _prefsFuture = prefsFuture ?? SharedPreferences.getInstance();

  static const legacyCredentialsKey = 'units_saved_credentials';
  static const legacySnapshotPrefix = 'units_snapshot_';
  static const settingsKey = 'units_user_settings';
  static const profilesKey = 'units_profiles';
  static const lastProfileKey = 'units_last_profile';
  static const _credentialPrefix = 'units_cred_';

  final FlutterSecureStorage _secureStorage;
  final Future<SharedPreferences> _prefsFuture;

  static String snapshotKey(String scope, String key) => 'units_p_${scope}_$key';

  // ---------------------------------------------------------------------------
  // Settings
  // ---------------------------------------------------------------------------

  Future<void> saveSettings(UserSettings settings) async {
    final prefs = await _prefsFuture;
    await prefs.setString(settingsKey, jsonEncode(settings.toJson()));
  }

  Future<UserSettings> loadSettings() async {
    final raw = await _loadJsonMap(settingsKey);
    return raw == null ? const UserSettings() : UserSettings.fromJson(raw);
  }

  // ---------------------------------------------------------------------------
  // Profiles
  // ---------------------------------------------------------------------------

  Future<List<SchoolProfile>> loadProfiles() async {
    final prefs = await _prefsFuture;
    final raw = prefs.getString(profilesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => SchoolProfile.fromJson(Map<String, dynamic>.from(e)))
            .where((p) => p.id.isNotEmpty)
            .toList(growable: false);
      }
    } catch (_) {
      // Corrupt list -> start fresh.
    }
    return const [];
  }

  Future<void> saveProfiles(List<SchoolProfile> profiles) async {
    final prefs = await _prefsFuture;
    await prefs.setString(
      profilesKey,
      jsonEncode(profiles.map((p) => p.toJson()).toList()),
    );
  }

  Future<String?> loadLastProfileId() async {
    final prefs = await _prefsFuture;
    return prefs.getString(lastProfileKey);
  }

  Future<void> saveLastProfileId(String? id) async {
    final prefs = await _prefsFuture;
    if (id == null) {
      await prefs.remove(lastProfileKey);
    } else {
      await prefs.setString(lastProfileKey, id);
    }
  }

  // ---------------------------------------------------------------------------
  // Credentials (secure storage, per profile)
  // ---------------------------------------------------------------------------

  Future<void> saveCredentials(String profileId, SavedCredentials credentials) {
    return _secureStorage.write(
      key: '$_credentialPrefix$profileId',
      value: jsonEncode(credentials.toJson()),
    );
  }

  Future<SavedCredentials?> loadCredentials(String profileId) async {
    try {
      final raw = await _secureStorage.read(key: '$_credentialPrefix$profileId');
      return _decodeCredentials(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearCredentials(String profileId) async {
    try {
      await _secureStorage.delete(key: '$_credentialPrefix$profileId');
    } catch (_) {
      // Ignore platform storage errors on removal.
    }
  }

  SavedCredentials? _decodeCredentials(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return SavedCredentials.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Snapshots (per profile)
  // ---------------------------------------------------------------------------

  Future<void> saveSnapshot(
    String scope,
    String key,
    Map<String, dynamic> data,
  ) async {
    final prefs = await _prefsFuture;
    await prefs.setString(snapshotKey(scope, key), jsonEncode(data));
  }

  Future<Map<String, dynamic>?> loadSnapshot(String scope, String key) =>
      _loadJsonMap(snapshotKey(scope, key));

  /// Removes every snapshot and the grade book of [scope].
  Future<void> clearScope(String scope) async {
    final prefs = await _prefsFuture;
    final prefix = 'units_p_${scope}_';
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix))) {
      await prefs.remove(key);
    }
  }

  /// Removes cached timetable data but keeps the grade book.
  /// Snapshots that hold the user's own data, not a server copy.
  static const _keptOnClear = ['_grades', '_planner'];

  Future<void> clearDataSnapshots(String scope) async {
    final prefs = await _prefsFuture;
    final prefix = 'units_p_${scope}_';
    for (final key in prefs
        .getKeys()
        .where((k) => k.startsWith(prefix) && !_keptOnClear.any(k.endsWith))) {
      await prefs.remove(key);
    }
  }

  // ---------------------------------------------------------------------------
  // Grade book (per profile)
  // ---------------------------------------------------------------------------

  Future<GradeBook> loadGradeBook(String scope) async {
    final raw = await loadSnapshot(scope, 'grades');
    return raw == null ? const GradeBook() : GradeBook.fromJson(raw);
  }

  Future<void> saveGradeBook(String scope, GradeBook book) =>
      saveSnapshot(scope, 'grades', book.toJson());

  // ---------------------------------------------------------------------------
  // Migration from the single-account layout (Units 1.x)
  // ---------------------------------------------------------------------------

  /// Converts the old single credentials + `units_snapshot_*` data into a
  /// profile. Returns the created profile or `null` when nothing to migrate.
  Future<SchoolProfile?> migrateLegacyAccount() async {
    final prefs = await _prefsFuture;
    SavedCredentials? legacy;
    try {
      legacy = _decodeCredentials(
        await _secureStorage.read(key: legacyCredentialsKey),
      );
    } catch (_) {
      legacy = null;
    }
    final legacySessionRaw = prefs.getString('${legacySnapshotPrefix}session');
    UntisSession? legacySession;
    if (legacySessionRaw != null) {
      try {
        final decoded = jsonDecode(legacySessionRaw);
        if (decoded is Map && decoded['cleared'] != true) {
          legacySession =
              UntisSession.fromJson(Map<String, dynamic>.from(decoded));
          if (legacySession.sessionId.isEmpty) legacySession = null;
        }
      } catch (_) {
        legacySession = null;
      }
    }
    if (legacy == null && legacySession == null) return null;

    final rawSettings = await _loadJsonMap(settingsKey) ?? const {};
    final id = 'p${DateTime.now().microsecondsSinceEpoch}';
    final profile = SchoolProfile(
      id: id,
      server: legacy?.server ?? legacySession!.server,
      schoolLoginName: legacy?.school ?? legacySession!.school,
      username: legacy?.username ?? legacySession!.username,
      studentNameOverride: rawSettings['studentFullName']?.toString() ?? '',
      classTeacherOverride: rawSettings['classTeacherName']?.toString() ?? '',
      isSelfAuthorized: rawSettings['isSelfAuthorized'] == true,
      lastUsedAt: DateTime.now(),
    );

    if (legacy != null) {
      await saveCredentials(id, legacy);
    }
    for (final key in prefs
        .getKeys()
        .where((k) => k.startsWith(legacySnapshotPrefix))
        .toList()) {
      final value = prefs.getString(key);
      final shortKey = key.substring(legacySnapshotPrefix.length);
      if (value != null && shortKey != 'week_lessons') {
        await prefs.setString(snapshotKey(id, shortKey), value);
      }
      await prefs.remove(key);
    }
    try {
      await _secureStorage.delete(key: legacyCredentialsKey);
    } catch (_) {
      // Best effort.
    }
    await saveProfiles([profile]);
    await saveLastProfileId(id);
    return profile;
  }

  Future<Map<String, dynamic>?> _loadJsonMap(String key) async {
    final prefs = await _prefsFuture;
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
    return null;
  }
}
