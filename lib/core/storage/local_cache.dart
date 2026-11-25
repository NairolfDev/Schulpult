import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/models/untis_models.dart';

/// Persists credentials, JSON data snapshots, and user settings locally.
class LocalCache {
  LocalCache({
    FlutterSecureStorage? secureStorage,
    Future<SharedPreferences>? prefsFuture,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _prefsFuture = prefsFuture ?? SharedPreferences.getInstance();

  static const _credentialsKey = 'units_saved_credentials';
  static const _settingsKey = 'units_user_settings';
  static const _snapshotPrefix = 'units_snapshot_';

  static SavedCredentials? _webMemoryCredentials;

  final FlutterSecureStorage _secureStorage;
  final Future<SharedPreferences> _prefsFuture;

  /// Saves credentials using secure storage on native platforms and memory on Web.
  Future<void> saveCredentials(SavedCredentials credentials) async {
    if (kIsWeb) {
      _webMemoryCredentials = credentials;
      return;
    }
    await _secureStorage.write(
      key: _credentialsKey,
      value: jsonEncode(credentials.toJson()),
    );
  }

  /// Loads saved credentials, or returns `null` if none exist or JSON is invalid.
  Future<SavedCredentials?> loadCredentials() async {
    if (kIsWeb) {
      return _webMemoryCredentials;
    }
    final raw = await _secureStorage.read(key: _credentialsKey);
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

  /// Removes saved credentials.
  Future<void> clearCredentials() async {
    if (kIsWeb) {
      _webMemoryCredentials = null;
      return;
    }
    await _secureStorage.delete(key: _credentialsKey);
  }

  /// Saves a JSON snapshot under [key] in [SharedPreferences].
  Future<void> saveSnapshot(String key, Map<String, dynamic> data) async {
    final prefs = await _prefsFuture;
    await prefs.setString('$_snapshotPrefix$key', jsonEncode(data));
  }

  /// Loads a previously saved JSON snapshot for [key], or `null` if absent.
  Future<Map<String, dynamic>?> loadSnapshot(String key) async {
    final prefs = await _prefsFuture;
    final raw = prefs.getString('$_snapshotPrefix$key');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Persists [UserSettings] in [SharedPreferences].
  Future<void> saveSettings(UserSettings settings) async {
    final prefs = await _prefsFuture;
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  /// Loads [UserSettings] from [SharedPreferences], returning defaults if unset.
  Future<UserSettings> loadSettings() async {
    final prefs = await _prefsFuture;
    final raw = prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) return const UserSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return UserSettings.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return const UserSettings();
    }
    return const UserSettings();
  }
}
