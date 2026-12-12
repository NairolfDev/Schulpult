import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, Process;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/models/untis_models.dart';

/// Thrown when there is no system keychain to keep the login in (Linux
/// without a Secret Service such as gnome-keyring or KWallet).
class SecretStoreUnavailableException implements Exception {
  const SecretStoreUnavailableException();

  @override
  String toString() => 'No Secret Service (keyring) available';
}

/// Persists profiles, credentials (secure storage), JSON data snapshots per
/// profile, grade books and global settings.
class LocalCache {
  LocalCache({
    FlutterSecureStorage? secureStorage,
    Future<SharedPreferences>? prefsFuture,
    Future<bool> Function()? secretServiceCheck,
  })  : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              // The data-protection keychain needs a paid signing team; the
              // classic keychain works for self-signed/unsigned builds.
              mOptions: MacOsOptions(usesDataProtectionKeychain: false),
            ),
        _prefsFuture = prefsFuture ?? SharedPreferences.getInstance(),
        _secretServiceCheck = secretServiceCheck ?? linuxSecretServiceAvailable;

  static const legacyCredentialsKey = 'units_saved_credentials';
  static const legacySnapshotPrefix = 'units_snapshot_';
  static const settingsKey = 'units_user_settings';
  static const profilesKey = 'units_profiles';
  static const lastProfileKey = 'units_last_profile';
  static const _credentialPrefix = 'units_cred_';
  static const _eduvidualTokenPrefix = 'units_edu_';
  static const _eduvidualLoginPrefix = 'units_edulogin_';

  final FlutterSecureStorage _secureStorage;
  final Future<SharedPreferences> _prefsFuture;
  final Future<bool> Function() _secretServiceCheck;
  Future<bool>? _secretStoreAvailable;

  /// Whether the system keychain can be used. On Linux the secure storage
  /// plugin aborts the whole app when no Secret Service runs, so it is only
  /// touched after this check.
  Future<bool> secretStoreAvailable() => _secretStoreAvailable ??= _secretServiceCheck();

  /// Asks D-Bus whether `org.freedesktop.secrets` runs or can be started.
  /// True everywhere else, and when it cannot tell (no `gdbus`).
  static Future<bool> linuxSecretServiceAvailable() async {
    if (kIsWeb || !Platform.isLinux || Platform.environment.containsKey('FLUTTER_TEST')) {
      return true;
    }
    Future<String?> call(String method, [List<String> args = const []]) async {
      final result = await Process.run('gdbus', [
        'call',
        '--session',
        '--dest',
        'org.freedesktop.DBus',
        '--object-path',
        '/org/freedesktop/DBus',
        '--method',
        'org.freedesktop.DBus.$method',
        ...args,
      ]).timeout(const Duration(seconds: 3));
      return result.exitCode == 0 ? result.stdout.toString() : null;
    }

    try {
      final owner = await call('NameHasOwner', ['org.freedesktop.secrets']);
      if (owner == null) return true;
      if (owner.contains('true')) return true;
      final activatable = await call('ListActivatableNames');
      return activatable == null || activatable.contains("'org.freedesktop.secrets'");
    } catch (_) {
      return true;
    }
  }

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
  // Device sync (Firebase): login in secure storage, sync state in prefs
  // ---------------------------------------------------------------------------

  static const _syncAccountKey = 'units_firebase_sync';

  Future<Map<String, dynamic>?> loadSyncAccount() async {
    if (!await secretStoreAvailable()) return null;
    try {
      final raw = await _secureStorage.read(key: _syncAccountKey);
      final decoded = raw == null ? null : jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSyncAccount(Map<String, dynamic>? account) async {
    if (!await secretStoreAvailable()) throw const SecretStoreUnavailableException();
    account == null
        ? await _secureStorage.delete(key: _syncAccountKey)
        : await _secureStorage.write(key: _syncAccountKey, value: jsonEncode(account));
  }

  /// Sync state (last merged documents) under `units_sync_<key>`.
  Future<Map<String, dynamic>?> loadSyncState(String key) => _loadJsonMap('units_sync_$key');

  Future<void> saveSyncState(String key, Map<String, dynamic>? data) async {
    final prefs = await _prefsFuture;
    data == null ? await prefs.remove('units_sync_$key') : await prefs.setString('units_sync_$key', jsonEncode(data));
  }

  Future<void> clearSyncStates() async {
    final prefs = await _prefsFuture;
    for (final key in prefs.getKeys().where((k) => k.startsWith('units_sync_')).toList()) {
      await prefs.remove(key);
    }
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

  Future<void> saveCredentials(String profileId, SavedCredentials credentials) async {
    if (!await secretStoreAvailable()) throw const SecretStoreUnavailableException();
    return _secureStorage.write(
      key: '$_credentialPrefix$profileId',
      value: jsonEncode(credentials.toJson()),
    );
  }

  Future<SavedCredentials?> loadCredentials(String profileId) async {
    if (!await secretStoreAvailable()) return null;
    try {
      final raw = await _secureStorage.read(key: '$_credentialPrefix$profileId');
      return _decodeCredentials(raw);
    } catch (_) {
      return null;
    }
  }

  /// Removes the WebUntis credentials and the Eduvidual token of a profile.
  Future<void> clearCredentials(String profileId) async {
    if (!await secretStoreAvailable()) return;
    try {
      await _secureStorage.delete(key: '$_credentialPrefix$profileId');
      await _secureStorage.delete(key: '$_eduvidualTokenPrefix$profileId');
      await _secureStorage.delete(key: '$_eduvidualLoginPrefix$profileId');
    } catch (_) {
      // Ignore platform storage errors on removal.
    }
  }

  /// Eduvidual (Moodle) web service token of a profile, in secure storage.
  Future<void> saveEduvidualToken(String profileId, String token) async {
    if (!await secretStoreAvailable()) throw const SecretStoreUnavailableException();
    await _secureStorage.write(key: '$_eduvidualTokenPrefix$profileId', value: token);
  }

  Future<String?> loadEduvidualToken(String profileId) async {
    if (!await secretStoreAvailable()) return null;
    try {
      final token = await _secureStorage.read(key: '$_eduvidualTokenPrefix$profileId');
      return token == null || token.isEmpty ? null : token;
    } catch (_) {
      return null;
    }
  }

  /// Eduvidual login for the silent renewal of an expired token, in secure
  /// storage only (keychain; on the web encrypted by the browser).
  Future<void> saveEduvidualLogin(String profileId, String username, String password) async {
    if (!await secretStoreAvailable()) return;
    await _secureStorage.write(
      key: '$_eduvidualLoginPrefix$profileId',
      value: jsonEncode({'u': username, 'p': password}),
    );
  }

  Future<({String username, String password})?> loadEduvidualLogin(String profileId) async {
    if (!await secretStoreAvailable()) return null;
    try {
      final raw = await _secureStorage.read(key: '$_eduvidualLoginPrefix$profileId');
      final j = raw == null ? null : jsonDecode(raw);
      if (j is! Map || j['u'] is! String || j['p'] is! String || (j['p'] as String).isEmpty) return null;
      return (username: j['u'] as String, password: j['p'] as String);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearEduvidualLogin(String profileId) async {
    if (!await secretStoreAvailable()) return;
    try {
      await _secureStorage.delete(key: '$_eduvidualLoginPrefix$profileId');
    } catch (_) {
      // Ignore platform storage errors on removal.
    }
  }

  Future<void> clearEduvidualToken(String profileId) async {
    if (!await secretStoreAvailable()) return;
    try {
      await _secureStorage.delete(key: '$_eduvidualLoginPrefix$profileId');
      await _secureStorage.delete(key: '$_eduvidualTokenPrefix$profileId');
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
    final secrets = await secretStoreAvailable();
    SavedCredentials? legacy;
    try {
      legacy = secrets
          ? _decodeCredentials(await _secureStorage.read(key: legacyCredentialsKey))
          : null;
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
      if (secrets) await _secureStorage.delete(key: legacyCredentialsKey);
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
