import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:units/core/models/grades.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/sync/sync_merge.dart';
import 'package:units/state/app_controller.dart';

/// Public client config of the Firebase project (meant to ship in apps; the
/// Firestore rules guard the data).
abstract final class FirebaseConfig {
  static const projectId = 'tradinggame-austria-prod';
  static const apiKey = 'AIzaSyDyLJRt_s14KXhpGhBcDU9i035BXJTorrU';
}

/// Firebase error code (`EMAIL_EXISTS`, `INVALID_LOGIN_CREDENTIALS`, …) or
/// `network`.
class SyncException implements Exception {
  const SyncException(this.code);

  final String code;

  @override
  String toString() => 'SyncException($code)';
}

/// Keeps settings, grades, planner and homework ticks the same on all devices
/// of one Firebase account (e-mail + password), over the Auth and Firestore
/// REST APIs: no native plugins, so Windows and Linux work like the rest.
/// Pulls on start, on resume, every 2 minutes and shortly after each change.
///
/// Firestore: `users/{uid}/schulpult/settings` and one `p_<hash>` document
/// per school account (the local profile ids differ between devices).
class DeviceSync extends ChangeNotifier {
  DeviceSync({required this._controller, required this._cache, http.Client? client, DateTime Function()? clock})
      : _http = client ?? http.Client(),
        _clock = clock ?? DateTime.now;

  final AppController _controller;
  final LocalCache _cache;
  http.Client _http;

  @visibleForTesting
  set httpForTest(http.Client client) => _http = client;
  final DateTime Function() _clock;

  Map<String, dynamic>? _account; // {email, uid, refreshToken}
  String? _idToken;
  DateTime? _idTokenExpiry;
  bool _started = false;
  Timer? _debounce;
  Timer? _periodic;
  Future<void>? _running;
  bool _again = false;

  String? get email => _account?['email'] as String?;
  bool get signedIn => _account != null;
  bool get isSyncing => _running != null;
  DateTime? lastSyncedAt;

  /// Code of the last failure ([SyncException.code]), cleared by a good sync.
  String? error;

  /// Loads the login and starts syncing when there is one.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _account = await _cache.loadSyncAccount();
    _controller.addListener(_onLocalChange);
    _periodic = Timer.periodic(const Duration(minutes: 2), (_) => unawaited(syncNow()));
    notifyListeners();
    unawaited(syncNow());
  }

  void _onLocalChange() {
    if (!signedIn) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), () => unawaited(syncNow(onlyIfChanged: true)));
  }

  // -- Account -----------------------------------------------------------------

  Future<void> signIn(String email, String password, {bool create = false}) async {
    final json = await _post(
      'https://identitytoolkit.googleapis.com/v1/accounts:${create ? 'signUp' : 'signInWithPassword'}?key=${FirebaseConfig.apiKey}',
      {'email': email.trim(), 'password': password, 'returnSecureToken': true},
    );
    _idToken = json['idToken'] as String?;
    _idTokenExpiry = _clock().add(Duration(seconds: int.tryParse('${json['expiresIn']}') ?? 3600) - const Duration(minutes: 5));
    final account = {'email': json['email'] ?? email.trim(), 'uid': json['localId'], 'refreshToken': json['refreshToken']};
    await _cache.saveSyncAccount(account);
    _account = account;
    await _cache.clearSyncStates(); // a new account starts from the cloud
    error = null;
    notifyListeners();
    await syncNow();
  }

  Future<void> sendPasswordReset(String email) => _post(
        'https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=${FirebaseConfig.apiKey}',
        {'requestType': 'PASSWORD_RESET', 'email': email.trim()},
      );

  /// Stops syncing on this device; the data stays here and in the cloud.
  Future<void> signOut() async {
    await _cache.saveSyncAccount(null);
    await _cache.clearSyncStates();
    _account = null;
    _idToken = null;
    error = null;
    lastSyncedAt = null;
    notifyListeners();
  }

  // -- Sync ----------------------------------------------------------------------

  /// Stamps local changes and merges with the cloud. With [onlyIfChanged]
  /// the cloud is only asked when something changed here.
  Future<void> syncNow({bool onlyIfChanged = false}) async {
    if (!signedIn) return;
    if (_running != null) {
      _again = true;
      return _running;
    }
    final run = _run(onlyIfChanged);
    _running = run;
    notifyListeners();
    try {
      await run;
    } finally {
      _running = null;
      notifyListeners();
    }
    if (_again) {
      _again = false;
      await syncNow();
    }
  }

  Future<void> _run(bool onlyIfChanged) async {
    final docs = _docs();
    var changed = false;
    for (final d in docs) {
      changed = await _stamp(d) || changed;
    }
    if (onlyIfChanged && !changed) return;
    try {
      for (final d in docs) {
        await _syncDoc(d);
      }
      error = null;
      lastSyncedAt = _clock();
    } on SyncException catch (e) {
      error = e.code;
      if (e.code == 'TOKEN_EXPIRED' || e.code == 'USER_NOT_FOUND' || e.code == 'INVALID_REFRESH_TOKEN') {
        await signOut();
        error = e.code;
      }
    } catch (_) {
      error = 'network';
    }
  }

  List<_Doc> _docs() {
    final profile = _controller.activeProfile;
    return [
      _Doc(
        'settings',
        local: () => SyncShape.settings(_controller.settings.toJson()),
        apply: (values) => _controller.updateSettings(UserSettings.fromJson(SyncShape.applySettings(_controller.settings.toJson(), values))),
      ),
      if (profile != null && !profile.isDemo)
        _Doc(
          profileDocId(profile),
          local: () => SyncShape.profile(_controller.gradeBook.toJson(), _controller.planner.data.toJson()),
          isAuto: SyncShape.isAuto,
          apply: (values) async {
            if (_controller.activeProfile?.id != profile.id) return; // switched meanwhile
            final next = SyncShape.applyProfile(values, _controller.gradeBook.toJson());
            final book = GradeBook.fromJson(next.gradeBook);
            final planner = PlannerData.fromJson(next.planner);
            if (jsonEncode(book.toJson()) != jsonEncode(_controller.gradeBook.toJson())) await _controller.updateGradeBook(book);
            if (jsonEncode(planner.toJson()) != jsonEncode(_controller.planner.data.toJson())) await _controller.planner.replace(planner);
          },
        ),
    ];
  }

  /// Same school account on every device: hash of server, school and user.
  static String profileDocId(SchoolProfile p) =>
      'p_${sha1.convert(utf8.encode('${p.server}|${p.schoolLoginName}|${p.username}'.toLowerCase())).toString().substring(0, 20)}';

  Future<Map<String, SyncEntry>?> _shadow(String id) async {
    final raw = await _cache.loadSyncState(id);
    return raw == null ? null : SyncEntry.decodeMap(raw);
  }

  /// Records local edits with their time, also offline. True if any.
  Future<bool> _stamp(_Doc d) async {
    final shadow = await _shadow(d.id);
    final stamped = SyncMerge.stamp(local: d.local(), shadow: shadow, now: _clock().millisecondsSinceEpoch, isAuto: d.isAuto);
    if (shadow != null && mapEquals(stamped, shadow)) return false;
    await _cache.saveSyncState(d.id, SyncEntry.encodeMap(stamped));
    return true;
  }

  Future<void> _syncDoc(_Doc d) async {
    for (var attempt = 0;; attempt++) {
      final mine = await _shadow(d.id) ?? const {};
      final remote = await _get(d.id);
      final merged = SyncMerge.merge(mine, remote.fields);
      final push = SyncMerge.changes(merged, remote.fields);
      if (push.isNotEmpty) {
        try {
          await _commit(d.id, push, remote.updateTime);
        } on SyncException catch (e) {
          // Another device wrote in between: read again.
          if (attempt < 3 && (e.code == 'FAILED_PRECONDITION' || e.code == 'ALREADY_EXISTS' || e.code == 'ABORTED')) continue;
          rethrow;
        }
      }
      await _cache.saveSyncState(d.id, SyncEntry.encodeMap(merged));
      final values = SyncMerge.values(merged);
      if (!mapEquals(values, d.local())) await d.apply(values);
      return;
    }
  }

  // -- REST ----------------------------------------------------------------------

  String get _docsBase => 'projects/${FirebaseConfig.projectId}/databases/(default)/documents';

  String _docName(String id) => '$_docsBase/users/${_account!['uid']}/schulpult/$id';

  Future<({Map<String, SyncEntry> fields, String? updateTime})> _get(String id) async {
    final res = await _send(() async => http.Request('GET', Uri.parse('https://firestore.googleapis.com/v1/${_docName(id)}'))
      ..headers['Authorization'] = 'Bearer ${await _token()}');
    if (res.statusCode == 404) return (fields: const <String, SyncEntry>{}, updateTime: null);
    final json = _decode(res);
    final fields = <String, SyncEntry>{};
    for (final e in ((json['fields'] as Map?) ?? const {}).entries) {
      final f = ((e.value as Map)['mapValue']?['fields'] as Map?) ?? const {};
      fields['${e.key}'] = SyncEntry(int.tryParse('${f['t']?['integerValue']}') ?? 0, f['v']?['stringValue'] as String?);
    }
    return (fields: fields, updateTime: json['updateTime'] as String?);
  }

  Future<void> _commit(String id, Map<String, SyncEntry> push, String? updateTime) async {
    final body = jsonEncode({
      'writes': [
        {
          'update': {
            'name': _docName(id),
            'fields': {
              for (final e in push.entries)
                e.key: {
                  'mapValue': {
                    'fields': {
                      't': {'integerValue': '${e.value.t}'},
                      'v': e.value.v == null ? {'nullValue': null} : {'stringValue': e.value.v},
                    },
                  },
                },
            },
          },
          'updateMask': {'fieldPaths': [for (final k in push.keys) fieldPath(k)]},
          'currentDocument': updateTime == null ? {'exists': false} : {'updateTime': updateTime},
        },
      ],
    });
    final res = await _send(() async => http.Request('POST', Uri.parse('https://firestore.googleapis.com/v1/$_docsBase:commit'))
      ..headers['Authorization'] = 'Bearer ${await _token()}'
      ..headers['Content-Type'] = 'application/json'
      ..body = body);
    _decode(res);
  }

  /// Firestore field path for any key: backticks, `\` and `` ` `` escaped.
  static String fieldPath(String key) => '`${key.replaceAll(r'\', r'\\').replaceAll('`', r'\`')}`';

  Future<String> _token() async {
    final expiry = _idTokenExpiry;
    if (_idToken != null && expiry != null && _clock().isBefore(expiry)) return _idToken!;
    final res = await _send(() async => http.Request('POST', Uri.parse('https://securetoken.googleapis.com/v1/token?key=${FirebaseConfig.apiKey}'))
      ..bodyFields = {'grant_type': 'refresh_token', 'refresh_token': '${_account?['refreshToken']}'});
    final json = _decode(res);
    _idToken = json['id_token'] as String?;
    _idTokenExpiry = _clock().add(Duration(seconds: int.tryParse('${json['expires_in']}') ?? 3600) - const Duration(minutes: 5));
    final refresh = json['refresh_token'] as String?;
    if (refresh != null && refresh != _account?['refreshToken']) {
      _account = {...?_account, 'refreshToken': refresh};
      await _cache.saveSyncAccount(_account);
    }
    return _idToken!;
  }

  Future<Map<String, dynamic>> _post(String url, Map<String, dynamic> body) async {
    final res = await _send(() async => http.Request('POST', Uri.parse(url))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body));
    return _decode(res);
  }

  Future<http.Response> _send(Future<http.Request> Function() build) async {
    try {
      return await http.Response.fromStream(await _http.send(await build()).timeout(const Duration(seconds: 20)));
    } on SyncException {
      rethrow;
    } catch (_) {
      throw const SyncException('network');
    }
  }

  static Map<String, dynamic> _decode(http.Response res) {
    Object? json;
    try {
      json = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      json = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300 && json is Map) return Map<String, dynamic>.from(json);
    final err = json is Map ? json['error'] : null;
    // Auth: {"error": {"message": "EMAIL_EXISTS"}} (sometimes "CODE : detail");
    // Firestore: {"error": {"status": "FAILED_PRECONDITION"}}.
    final authCode = err is Map ? RegExp(r'^[A-Z_]{3,}(?![A-Za-z])').firstMatch('${err['message']}')?.group(0) : null;
    throw SyncException(authCode ?? (err is Map ? '${err['status']}' : '${res.statusCode}'));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _periodic?.cancel();
    if (_started) _controller.removeListener(_onLocalChange);
    _http.close();
    super.dispose();
  }
}

class _Doc {
  _Doc(this.id, {required this.local, required this.apply, this.isAuto});

  final String id;
  final Map<String, String> Function() local;
  final Future<void> Function(Map<String, String> values) apply;
  final bool Function(String key, String value)? isAuto;
}
