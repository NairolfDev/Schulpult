import 'dart:async';
import 'dart:io';

import 'package:android_file_picker/android_file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/models/course_materials.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/services/eduvidual_documents.dart';
import 'package:units/core/services/files_bridge.dart';
import 'package:units/core/services/material_files.dart';
import 'package:units/core/storage/local_cache.dart';

/// Eduvidual (Moodle) linked to the active school profile: account, courses,
/// assignments with submission/grade, timeline deadlines and the local
/// "done" ticks. Offline first: everything is cached per profile and shown
/// before the next sync. Only reads from Eduvidual.
class EduvidualStore extends ChangeNotifier {
  EduvidualStore({
    required this._cache,
    EduvidualClient Function()? clientFactory,
    DateTime Function()? clock,
    Iterable<String> Function()? profileIds,
  })  : _clientFactory = clientFactory ?? EduvidualClient.new,
        _clock = clock ?? DateTime.now,
        _profileIds = profileIds ?? (() => const []);

  /// Data snapshot (dropped by "clear cache").
  static const snapshotKey = 'eduvidual';

  /// Manual done ticks; ends in `_planner`, so "clear cache" keeps it.
  static const doneKey = 'eduvidual_planner';

  /// Lean course contents for offline use (dropped by "clear cache").
  static const contentsKey = 'eduvidual_contents';

  final LocalCache _cache;
  final EduvidualClient Function() _clientFactory;
  final DateTime Function() _clock;

  /// All saved profiles (the active one included).
  final Iterable<String> Function() _profileIds;

  String? _scope;
  bool _persist = true;
  bool _hasToken = false;
  EduvidualClient? _client;
  Future<void>? _syncFuture;

  EduvidualAccount? _account;
  List<EduvidualCourse> _courses = const [];
  List<EduvidualAssignment> _assignments = const [];
  List<EduvidualEvent> _events = const [];
  Set<String> _manualDone = {};
  DateTime? _lastSyncedAt;
  EduvidualException? _error;
  String? _docsFolder;
  bool _docsSyncing = false;
  DateTime? _docsSyncedAt;
  // "New" marks: when a subject's materials were last opened; before that,
  // the first fetch of the contents (so nothing is new at first).
  Map<String, DateTime> _materialsSeen = {};
  DateTime? _materialsBaseline;
  DocumentSyncResult? _docsResult;

  // What the documents folder holds (desktop), read after a sync or a folder
  // change: showing a material never waits for a (network) drive.
  Map<String, ({int size, DateTime? modified})> _docsFiles = const {};
  Object? _docsError;

  // Course contents: what this session fetched stays in memory in full; the
  // cache keeps it lean (HTML summaries and descriptions with base64 images
  // would put MBs into the preferences).
  final Map<int, List<EduvidualSection>> _fullContents = {};
  Map<int, List<EduvidualSection>> _cachedContents = {};
  DateTime? _contentsSyncedAt;
  bool _contentsCleared = false;
  Future<void>? _contentsFuture;
  Directory? _filesBase;
  Future<Directory?>? _filesBaseFuture;

  /// Documents sync into a local folder: desktop only. Tests pretend
  /// otherwise.
  static bool documentsSupported = !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  /// The documents folder syncs here: desktops, and Android on a
  /// Chromebook/Googlebook or an external monitor (a folder picked through
  /// the system).
  static bool get canSyncDocs => documentsSupported || FilesBridge.desktop.value;
  String? get docsFolder => _docsFolder;

  /// Size limit per file in the documents folder in MB (0: none).
  int get docsLimitMb => _docsLimitMb;
  int _docsLimitMb = defaultDocsLimitMb;
  static const defaultDocsLimitMb = 200;
  bool get docsSyncing => _docsSyncing;
  DateTime? get docsSyncedAt => _docsSyncedAt;

  /// The home card offered the documents folder (answered, or a folder set).
  bool get docsOffered => _docsOffered;
  bool _docsOffered = false;

  /// Windows and Linux set the folder up without asking:
  /// `<Documents>/Schulpult` (the macOS sandbox and Android need a pick).
  static bool get hasDefaultDocsFolder => documentsSupported && !kIsWeb && (Platform.isWindows || Platform.isLinux);

  /// Tests point it at a temporary folder.
  static Future<Directory> Function() documentsDir = getApplicationDocumentsDirectory;
  DocumentSyncResult? get docsResult => _docsResult;
  Object? get docsError => _docsError;

  /// A token is stored for this profile.
  bool get isConnected => _hasToken;

  /// Connected before, but the token was rejected: sign in again.
  bool get needsReconnect => _error?.kind == EduvidualErrorKind.auth;
  bool get isSyncing => _syncFuture != null;
  EduvidualAccount? get account => _account;
  List<EduvidualCourse> get courses => _courses;
  List<EduvidualAssignment> get assignments => _assignments;
  List<EduvidualEvent> get events => _events;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  EduvidualException? get error => _error;
  String get siteUrl => _account?.siteUrl.isNotEmpty == true ? _account!.siteUrl : EduvidualClient.defaultBaseUrl;

  /// Handed in on Eduvidual, or ticked off here.
  bool isDone(EduvidualAssignment a) => a.submission?.isSubmitted == true || _manualDone.contains(a.key);

  /// Open assignments with a deadline, soonest first; overdue ones are kept
  /// while they can still be handed in (cut-off not passed, max. 14 days).
  List<EduvidualAssignment> get open {
    final now = _clock();
    final list = _assignments.where((a) {
      if (isDone(a) || a.due == null) return false;
      if (a.due!.isAfter(now)) return true;
      final cutoff = a.cutoff;
      if (cutoff != null && cutoff.isBefore(now)) return false;
      return now.difference(a.due!).inDays <= 14;
    }).toList()
      ..sort((a, b) => a.due!.compareTo(b.due!));
    return list;
  }

  /// Open assignments due within [days] from now (incl. overdue).
  List<EduvidualAssignment> dueWithin(int days) {
    final limit = _clock().add(Duration(days: days));
    return open.where((a) => a.due!.isBefore(limit)).toList();
  }

  /// Courses of this school year plus those without an "SJ yy/yy" name
  /// (cross-year courses). Moodle keeps old courses "in progress" forever.
  List<EduvidualCourse> get currentCourses {
    final now = _clock();
    return [for (final c in _courses) if (!isPastSchoolYear(c.fullName, now)) c];
  }

  /// Upcoming quizzes (tests), one entry per quiz: the earliest date, i.e.
  /// when it opens if Moodle reports that, else when it closes.
  List<EduvidualEvent> get quizzes {
    final now = _clock();
    final byQuiz = <Object, EduvidualEvent>{};
    for (final e in _events) {
      if (e.module != 'quiz' || !e.actionable || !e.at.isAfter(now)) continue;
      final key = e.instance ?? e.url ?? e.id;
      final seen = byQuiz[key];
      if (seen == null || e.at.isBefore(seen.at)) byQuiz[key] = e;
    }
    return byQuiz.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  }

  /// Timeline deadlines that are neither assignments (listed with their
  /// submission state) nor quizzes (listed with the exams): forums, …
  List<EduvidualEvent> get otherDeadlines {
    final now = _clock();
    return _events
        .where((e) => e.module != 'assign' && e.module != 'quiz' && e.actionable && e.at.isAfter(now))
        .toList()
      ..sort((a, b) => a.at.compareTo(b.at));
  }

  EduvidualCourse? courseById(int id) {
    for (final c in _courses) {
      if (c.id == id) return c;
    }
    return null;
  }

  // ------------------------------------------------------------------ profile

  Future<void> load(String scope, {bool persist = true}) async {
    reset(notify: false);
    _scope = scope;
    _persist = persist;
    if (persist) {
      _hasToken = await _cache.loadEduvidualToken(scope) != null;
      _readSnapshot(await _cache.loadSnapshot(scope, snapshotKey));
      final done = await _cache.loadSnapshot(scope, doneKey);
      _manualDone = {for (final k in (done?['done'] as List? ?? const [])) '$k'};
      _docsFolder = done?['docsFolder'] as String?;
      _docsSyncedAt = DateTime.tryParse('${done?['docsSyncedAt']}');
      _docsLimitMb = (done?['docsLimitMb'] as num?)?.toInt() ?? defaultDocsLimitMb;
      _docsOffered = done?['docsOffered'] == true;
      unawaited(_readDocsFolder());
      _materialsBaseline = DateTime.tryParse('${done?['materialsBaseline']}');
      _materialsSeen = {
        for (final e in ((done?['materialsSeen'] as Map?) ?? const {}).entries)
          '${e.key}': ?DateTime.tryParse('${e.value}'),
      };
      _readContents(await _cache.loadSnapshot(scope, contentsKey));
    }
    notifyListeners();
  }

  /// The downloads folder, looked up on first use (never blocks [load]);
  /// listeners hear once it is known.
  Future<Directory?> _resolveFilesBase() => _filesBaseFuture ??= () async {
        try {
          _filesBase = await MaterialFiles.base();
          notifyListeners();
        } catch (_) {
          // No file system (web): nothing is kept.
        }
        return _filesBase;
      }();

  void reset({bool notify = true}) {
    _scope = null;
    _hasToken = false;
    _client?.close();
    _client = null;
    _account = null;
    _courses = const [];
    _assignments = const [];
    _events = const [];
    _manualDone = {};
    _lastSyncedAt = null;
    _error = null;
    _docsFolder = null;
    _docsSyncedAt = null;
    _docsLimitMb = defaultDocsLimitMb;
    _docsOffered = false;
    _materialsSeen = {};
    _materialsBaseline = null;
    _docsResult = null;
    _docsError = null;
    _docsFiles = const {};
    _fullContents.clear();
    _cachedContents = {};
    _contentsSyncedAt = null;
    _contentsCleared = false;
    if (notify) notifyListeners();
  }

  // ------------------------------------------------------------------ connect

  /// Signs in with username/password. Only the resulting token is stored.
  Future<void> connect({required String username, required String password}) async {
    final client = _clientFactory();
    final account = await client.login(username: username, password: password);
    await _connected(client, account);
  }

  /// Signs in with the token from the browser login.
  Future<void> connectWithToken(String token) async {
    final client = _clientFactory();
    final account = await client.loginWithToken(token);
    await _connected(client, account);
  }

  Future<void> _connected(EduvidualClient client, EduvidualAccount account) async {
    final scope = _scope;
    if (scope == null) throw StateError('No active profile');
    if (_persist) await _cache.saveEduvidualToken(scope, client.token!);
    _client?.close();
    _client = client;
    _hasToken = true;
    _account = account;
    _error = null;
    notifyListeners();
    await refresh();
    unawaited(foregroundExtras());
  }

  /// Forgets the token and the cached Eduvidual data (ticks are kept).
  Future<void> disconnect() async {
    final scope = _scope;
    if (scope != null && _persist) {
      await _cache.clearEduvidualToken(scope);
      await _cache.saveSnapshot(scope, snapshotKey, const {});
      await _cache.saveSnapshot(scope, contentsKey, const {});
      await MaterialFiles.deleteAll(scope);
    }
    _client?.close();
    _client = null;
    _hasToken = false;
    _account = null;
    _courses = const [];
    _assignments = const [];
    _events = const [];
    _lastSyncedAt = null;
    _error = null;
    _fullContents.clear();
    _cachedContents = {};
    _contentsSyncedAt = null;
    notifyListeners();
  }

  // ------------------------------------------------------------------ sync

  /// Fetches everything; errors land in [error], cached data stays.
  Future<void> refresh() {
    if (!_hasToken) return Future.value();
    return _syncFuture ??= _refresh().whenComplete(() {
      _syncFuture = null;
      notifyListeners();
    });
  }

  Future<void> _refresh() async {
    final scope = _scope;
    notifyListeners();
    try {
      final client = await _ensureClient();
      if (client == null) return;
      final account = _account == null || _account!.functions.isEmpty ? await client.siteInfo() : _account!;
      final courses = await client.courses();
      final now = _clock();
      final past = {for (final c in courses) if (isPastSchoolYear(c.fullName, now)) c.id};
      final known = {for (final a in _assignments) a.cmid: a};
      var assignments = await client.assignments(courses.where((c) => !past.contains(c.id)));
      assignments = await _withSubmissions(client, account, assignments, known);
      final events = [
        for (final e in account.allows(EduvidualClient.fnActionEvents)
            ? await _optional(() => client.upcomingEvents(from: now.subtract(const Duration(days: 1))), const <EduvidualEvent>[],
                failOffline: false)
            : const <EduvidualEvent>[])
          if (!past.contains(e.courseId)) e,
      ];
      final grades = account.allows(EduvidualClient.fnCourseGrades)
          ? await _optional(client.courseGrades, const <int, String>{}, failOffline: false)
          : const <int, String>{};
      if (scope != _scope) return; // profile switched meanwhile
      _account = account;
      _courses = [for (final c in courses) c.withGrade(grades[c.id])];
      _assignments = assignments;
      _events = events;
      _lastSyncedAt = _clock();
      _error = null;
      if (_persist && scope != null) await _cache.saveSnapshot(scope, snapshotKey, _snapshot());
    } on EduvidualException catch (e) {
      if (scope == _scope) _error = e;
    }
  }

  Future<EduvidualClient?> _ensureClient() async {
    if (_client != null) return _client;
    final scope = _scope;
    final token = scope == null || !_persist ? null : await _cache.loadEduvidualToken(scope);
    if (token == null) {
      _hasToken = false;
      return null;
    }
    return _client = _clientFactory()..restore(token);
  }

  /// Submission state for assignments that matter (deadline in the last 60 or
  /// next 180 days, or none). Others keep their cached state. 4 at a time.
  Future<List<EduvidualAssignment>> _withSubmissions(
    EduvidualClient client,
    EduvidualAccount account,
    List<EduvidualAssignment> fresh,
    Map<int, EduvidualAssignment> known,
  ) async {
    final now = _clock();
    final out = [for (final a in fresh) a.withSubmission(known[a.cmid]?.submission)];
    if (!account.allows(EduvidualClient.fnSubmission)) return out;
    final todo = <int>[
      for (var i = 0; i < out.length; i++)
        if (out[i].assignId != null &&
            (out[i].due == null ||
                (out[i].due!.isAfter(now.subtract(const Duration(days: 60))) &&
                    out[i].due!.isBefore(now.add(const Duration(days: 180))))))
          i,
    ];
    for (var start = 0; start < todo.length; start += 4) {
      final batch = todo.skip(start).take(4).toList();
      final results = await Future.wait([for (final i in batch) client.submissionStatus(out[i].assignId!)]);
      for (var j = 0; j < batch.length; j++) {
        if (results[j] != null) out[batch[j]] = out[batch[j]].withSubmission(results[j]);
      }
    }
    return out;
  }

  /// [fallback] unless the login is dead or (with [failOffline]) the network
  /// is. Sync extras pass `failOffline: false`: real offline already failed at
  /// the course list, and a 500 there (Eduvidual's grade overview does that)
  /// must not hide courses and assignments.
  Future<T> _optional<T>(Future<T> Function() load, T fallback, {bool failOffline = true}) async {
    try {
      return await load();
    } on EduvidualException catch (e) {
      if (e.kind == EduvidualErrorKind.auth || (failOffline && e.kind == EduvidualErrorKind.network)) rethrow;
      return fallback;
    }
  }

  /// Course sections with activities and files: this session's copy, else
  /// the network, else (offline) the lean cache without texts.
  Future<List<EduvidualSection>> courseContents(int courseId) async {
    try {
      return await _full(courseId);
    } on EduvidualException {
      final cached = _cachedContents[courseId];
      if (cached != null) return cached;
      rethrow;
    }
  }

  /// All known course contents: this session's, else the offline cache.
  Map<int, List<EduvidualSection>> get contents => {..._cachedContents, ..._fullContents};

  /// Materials modified after this are "new" for [key] (a subject code or
  /// `course:<id>`); null: nothing is new yet.
  DateTime? materialsSeen(String key) => _materialsSeen[key] ?? _materialsBaseline;

  /// The materials of [key] were opened: what the last contents fetch knew
  /// is seen (a file uploaded since then is still new after the next one).
  Future<void> markMaterialsSeen(String key) async {
    _materialsSeen = {..._materialsSeen, key: _contentsSyncedAt ?? _clock()};
    notifyListeners();
    await _savePrefs();
  }

  /// Changes whenever downloads are added or removed (settings re-measure).
  int get downloadsVersion => _downloadsVersion;
  int _downloadsVersion = 0;

  /// Bytes of this profile's downloaded course files.
  Future<int> downloadsSize() async {
    final scope = _scope;
    return scope == null || !_persist ? 0 : MaterialFiles.sizeOf(scope);
  }

  /// Deletes this profile's downloaded course files; they load again when
  /// opened.
  Future<void> deleteDownloads() async {
    final scope = _scope;
    if (scope == null || !_persist) return;
    await MaterialFiles.deleteAll(scope);
    _downloadsVersion++;
    notifyListeners();
  }

  /// The downloaded copy of [m]'s file (desktop: also the one in the
  /// documents folder), or null.
  File? localFile(CourseMaterial m) {
    final scope = _scope;
    if (scope == null || !_persist || m.file == null) return null;
    final synced = _syncedCopy(m);
    if (synced != null) return synced;
    final base = _filesBase;
    if (base == null) {
      unawaited(_resolveFilesBase());
      return null;
    }
    final file = MaterialFiles.fileFor(base, scope, m);
    return file.existsSync() ? file : null;
  }

  /// [m]'s file in the documents folder when it is complete there.
  // ponytail: course folders from this year's courses; if the sync had to
  // tell two courses apart differently, the file just loads into the cache.
  File? _syncedCopy(CourseMaterial m) {
    final folder = _docsFolder, f = m.file!;
    final sections = contents[m.courseId];
    final dir = EduvidualDocuments.courseDirs(_courses)[m.courseId];
    if (folder == null || _docsFiles.isEmpty || sections == null || dir == null) return null;
    for (var i = 0; i < sections.length; i++) {
      for (final mod in sections[i].modules) {
        if (mod.id != m.moduleId || !mod.files.any((x) => x.url == f.url)) continue;
        final rel = EduvidualDocuments.pathFor(dir, i, sections[i], mod, f);
        // Complete and not older than the teacher's version (as in the sync).
        final have = _docsFiles[rel];
        if (have == null || have.size != f.size) return null;
        if (have.modified != null && f.modified != null && have.modified!.isBefore(f.modified!)) return null;
        return File([folder, ...rel.split('/')].join(Platform.pathSeparator));
      }
    }
    return null;
  }

  /// Lists the documents folder for [_syncedCopy]. Never throws.
  Future<void> _readDocsFolder() async {
    final folder = _docsFolder, scope = _scope;
    var files = const <String, ({int size, DateTime? modified})>{};
    if (folder != null && documentsSupported && !folder.startsWith('content://')) {
      try {
        files = await IoDocsTarget(Directory(folder)).list();
      } catch (_) {
        // Not reachable: materials load into the cache.
      }
    }
    if (folder != _docsFolder || scope != _scope) return;
    _docsFiles = files;
    notifyListeners();
  }

  /// Downloads [m]'s file once and keeps it; a newer version replaces it.
  Future<File> download(
    CourseMaterial m, {
    void Function(int received, int total)? onProgress,
    bool Function()? cancelled,
  }) async {
    var kept = localFile(m);
    if (kept != null && !await kept.exists()) {
      // Deleted from the documents folder meanwhile: read it again.
      _docsFiles = const {};
      unawaited(_readDocsFolder());
      kept = localFile(m);
    }
    if (kept != null) return kept;
    final scope = _scope;
    final base = _filesBase ?? await _resolveFilesBase();
    final client = await _ensureClient();
    if (scope == null || base == null || client == null || !_persist) {
      throw const EduvidualException(EduvidualErrorKind.auth, 'Nicht mit Eduvidual verbunden.');
    }
    final target = MaterialFiles.fileFor(base, scope, m);
    await client.downloadTo(m.file!.url, target, onProgress: onProgress, cancelled: cancelled);
    MaterialFiles.markFromInternet(target);
    MaterialFiles.dropOlder(base, scope, m);
    _downloadsVersion++;
    notifyListeners();
    return target;
  }

  /// Full contents (with texts): this session's copy or the network.
  Future<List<EduvidualSection>> _full(int courseId) async => _fullContents[courseId] ?? await _fetchContents(courseId);

  Future<List<EduvidualSection>> _fetchContents(int courseId) async {
    final scope = _scope;
    final client = await _ensureClient();
    if (client == null) throw const EduvidualException(EduvidualErrorKind.auth, 'Nicht mit Eduvidual verbunden.');
    final sections = await client.courseContents(courseId);
    if (scope == _scope) _fullContents[courseId] = sections;
    return sections;
  }

  /// After a sync while the app is open, never in the background job:
  /// course contents (every 6 h) and the documents folder (every 3 h).
  Future<void> foregroundExtras() async {
    final last = _docsSyncedAt;
    final docsDue = canSyncDocs && _docsFolder != null && (last == null || _clock().difference(last) >= const Duration(hours: 3));
    // The folder sync loads the contents itself, fresh: then the prefetch has
    // nothing left to do; after a failed sync it still runs every 6 h.
    if (docsDue) await syncDocuments();
    await prefetchContents();
  }

  /// The offline contents went with "clear cache": the extras of the sync
  /// that follows save them again (offline: of the next one), not only 6 h
  /// after the last fetch. A folder sync already running may be past its
  /// contents: then they are fetched now. What "neu" counts from stays that
  /// fetch.
  void forgetContentsSync() {
    _contentsCleared = true;
    if (_docsFuture != null) unawaited(prefetchContents());
  }

  /// Keeps the contents of this year's courses for offline use: 4 at a time,
  /// at most every 6 h ([force]: now, pull to refresh). Offline or signed
  /// out: the cache stays as it is. Concurrent calls share one run.
  Future<void> prefetchContents({bool force = false}) =>
      _contentsFuture ??= _prefetchContents(force).whenComplete(() => _contentsFuture = null);

  Future<void> _prefetchContents(bool force) async {
    final scope = _scope;
    final last = _contentsSyncedAt;
    if (!_hasToken || scope == null) return;
    if (!force && !_contentsCleared && last != null && _clock().difference(last) < const Duration(hours: 6)) return;
    final ids = [for (final c in currentCourses) c.id];
    try {
      for (var i = 0; i < ids.length; i += 4) {
        await Future.wait([
          for (final id in ids.skip(i).take(4)) _optional(() => _fetchContents(id), const <EduvidualSection>[]),
        ]);
      }
    } on EduvidualException {
      return;
    }
    if (scope != _scope) return;
    _contentsSyncedAt = _clock();
    _contentsCleared = false;
    if (_materialsBaseline == null) {
      _materialsBaseline = _contentsSyncedAt;
      unawaited(_savePrefs());
    }
    _cachedContents = {
      for (final id in ids) id: ?(_fullContents[id] ?? _cachedContents[id]),
    };
    notifyListeners();
    if (_persist) {
      await _cache.saveSnapshot(scope, contentsKey, {
        'syncedAt': _contentsSyncedAt!.toIso8601String(),
        'courses': {
          for (final e in _cachedContents.entries)
            '${e.key}': [
              for (final s in e.value)
                {
                  'name': s.name,
                  'modules': [for (final m in s.modules) m.toJson()..remove('description')],
                },
            ],
        },
      });
    }
  }

  void _readContents(Map<String, dynamic>? j) {
    try {
      _contentsSyncedAt = DateTime.tryParse('${j?['syncedAt']}');
      final courses = j?['courses'];
      _cachedContents = {
        if (courses is Map)
          for (final e in courses.entries)
            if ((int.tryParse('${e.key}'), e.value) case (final int id, final List sections))
              id: [for (final s in sections) if (s is Map) EduvidualSection.fromJson(s.cast<String, dynamic>())],
      };
    } catch (_) {
      _contentsSyncedAt = null; // broken cache: the next sync rebuilds it
      _cachedContents = {};
    }
  }

  /// Download link of a course file (with token) for the browser.
  Future<Uri?> fileUri(String url) async => (await _ensureClient())?.fileUri(url);

  // ------------------------------------------------------------------ ticks

  Future<void> setDone(EduvidualAssignment a, bool done) async {
    final next = {..._manualDone};
    done ? next.add(a.key) : next.remove(a.key);
    _manualDone = next;
    notifyListeners();
    await _savePrefs();
  }

  Future<void> _savePrefs() async {
    final scope = _scope;
    if (_persist && scope != null) {
      await _cache.saveSnapshot(scope, doneKey, {
        'done': _manualDone.toList()..sort(),
        'docsFolder': ?_docsFolder,
        'docsSyncedAt': ?_docsSyncedAt?.toIso8601String(),
        'docsLimitMb': _docsLimitMb,
        'docsOffered': _docsOffered,
        'materialsBaseline': ?_materialsBaseline?.toIso8601String(),
        'materialsSeen': {for (final e in _materialsSeen.entries) e.key: e.value.toIso8601String()},
      });
    }
  }

  // ------------------------------------------------------------------ documents

  /// Folder for the course material (null turns the sync off).
  Future<void> setDocsFolder(String? path) async {
    if (path != _docsFolder) _docsSyncedAt = null; // a new folder was never synced
    _docsFolder = path;
    _docsOffered = true; // decided: no offer on the home screen any more
    _docsResult = null;
    _docsError = null;
    _docsFiles = const {};
    notifyListeners();
    await _savePrefs();
    await _readDocsFolder();
  }

  /// Sets [folder] once Schulpult can write there (a folder picked through
  /// Android is checked first); else returns why. Without a folder so far
  /// that is also [docsError]; a folder in use keeps working, error-free.
  Future<Object?> chooseDocsFolder(String folder) async {
    if (folder.startsWith('content://')) {
      try {
        await SafDocsTarget(folder).check();
      } catch (e) {
        if (_docsFolder == null) {
          _docsError = e;
          notifyListeners();
        }
        return e;
      }
    }
    await setDocsFolder(folder);
    return null;
  }

  /// "Nicht jetzt" on the home card: not offered again.
  Future<void> dismissDocsOffer() async {
    _docsOffered = true;
    notifyListeners();
    await _savePrefs();
  }

  /// "Einrichten" on Windows and Linux: `<Documents>/Schulpult`, synced.
  // ponytail: one folder for every profile on this PC; two schools that both
  // tap "Einrichten" share it (courses keep their own folders inside).
  // A subfolder per profile when families with two schools ask for it.
  Future<void> useDefaultDocsFolder() async {
    final String folder;
    try {
      final dir = Directory([(await documentsDir()).path, 'Schulpult'].join(Platform.pathSeparator));
      await dir.create(recursive: true);
      folder = dir.path;
    } catch (e) {
      _docsError = e;
      notifyListeners();
      return;
    }
    await setDocsFolder(folder);
    await syncDocuments();
  }

  /// A higher limit loads the skipped files with the next sync.
  Future<void> setDocsLimitMb(int mb) async {
    _docsLimitMb = mb;
    notifyListeners();
    await _savePrefs();
  }

  /// Downloads all course files into [docsFolder] (see [EduvidualDocuments]).
  // ponytail: no security-scoped bookmark, so the macOS sandbox forgets the
  // folder after a restart (shown as an error, pick it again). Add a bookmark
  // plugin if that bothers people.
  /// A sync already running for this profile, folder and size limit is
  /// joined; otherwise (changed meanwhile) the new one runs after it.
  Future<void> syncDocuments() {
    final running = _docsFuture;
    final key = '$_scope|$_docsFolder|$_docsLimitMb';
    if (running != null && _docsRunKey == key) return running;
    _docsRunKey = key;
    late final Future<void> run;
    run = (running ?? Future<void>.value()).then((_) => _syncDocuments()).whenComplete(() {
      if (identical(_docsFuture, run)) _docsFuture = null;
    });
    return _docsFuture = run;
  }

  Future<void>? _docsFuture;
  String? _docsRunKey;

  Future<void> _syncDocuments() async {
    final folder = _docsFolder;
    final scope = _scope;
    if (folder == null || !_hasToken || !canSyncDocs) return;
    _docsSyncing = true;
    _docsError = null;
    notifyListeners();
    try {
      final client = await _ensureClient();
      if (client == null) return;
      // This year's contents fresh, once the folder could be read: also the
      // offline copy, and what "neu" counts from once a subject is opened.
      // A course that run did not refresh is asked for on its own, so its
      // failure is listed. ponytail: one a prefetch already running stored
      // before this sync joined it is fetched again; per-course fetch times
      // if that ever costs.
      final before = <int, List<EduvidualSection>>{};
      Future<void>? fresh;
      Future<void> refreshContents() {
        before.addAll(_fullContents);
        return prefetchContents(force: true);
      }

      final result = await EduvidualDocuments(
        target: folder.startsWith('content://') ? SafDocsTarget(folder) : IoDocsTarget(Directory(folder)),
        // With texts for the notes, never the lean cache; old years are not
        // kept in memory.
        contents: (id) async {
          if (!currentCourses.any((c) => c.id == id)) return client.courseContents(id);
          await (fresh ??= refreshContents());
          final sections = _fullContents[id];
          return sections != null && !identical(sections, before[id]) ? sections : _fetchContents(id);
        },
        download: client.downloadFile,
        fetch: (url, target) => client.downloadTo(url, target),
        maxBytes: _docsLimitMb * 1024 * 1024,
      ).sync(await client.courses(classification: 'all')); // old years too
      if (scope != _scope || folder != _docsFolder) return; // switched meanwhile
      _docsResult = result;
      _docsSyncedAt = _clock();
      await _savePrefs();
      await _readDocsFolder();
    } catch (e) {
      if (scope == _scope && folder == _docsFolder) _docsError = e;
    } finally {
      _docsSyncing = false;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------------ cache

  Map<String, dynamic> _snapshot() => {
        'account': _account?.toJson(),
        'courses': [for (final c in _courses) c.toJson()],
        'assignments': [for (final a in _assignments) a.toJson()],
        'events': [for (final e in _events) e.toJson()],
        'lastSyncedAt': _lastSyncedAt?.toIso8601String(),
      };

  void _readSnapshot(Map<String, dynamic>? j) {
    if (j == null) return;
    try {
      final account = j['account'];
      _account = account is Map ? EduvidualAccount.fromJson(account.cast<String, dynamic>()) : null;
      _courses = [
        for (final c in (j['courses'] as List? ?? const []))
          if (c is Map) EduvidualCourse.fromJson(c.cast<String, dynamic>()),
      ];
      _assignments = [
        for (final a in (j['assignments'] as List? ?? const []))
          if (a is Map) EduvidualAssignment.fromJson(a.cast<String, dynamic>()),
      ];
      _events = [
        for (final e in (j['events'] as List? ?? const []))
          if (e is Map) EduvidualEvent.fromJson(e.cast<String, dynamic>()),
      ];
      _lastSyncedAt = DateTime.tryParse('${j['lastSyncedAt']}');
    } catch (_) {
      // A broken cache is not fatal: the next sync rebuilds it.
      _courses = const [];
      _assignments = const [];
      _events = const [];
    }
  }

  /// Gives back Android's lasting permission for [folder], unless a profile
  /// still syncs into it (the permission belongs to the whole app).
  Future<void> releaseDocsFolder(String? folder) async {
    if (folder == null || !folder.startsWith('content://')) return;
    for (final id in _profileIds()) {
      final used = id == _scope ? _docsFolder : (await _cache.loadSnapshot(id, doneKey))?['docsFolder'];
      if (used == folder) return;
    }
    await releaseGrant(folder);
  }

  /// Releases an Android folder permission (tests replace it).
  @visibleForTesting
  static Future<void> Function(String folder) releaseGrant = (folder) async {
    try {
      await AndroidSAFHandle(accessMode: AndroidSAFAccessMode.readWrite, uri: Uri.parse(folder)).releaseGrant();
    } catch (_) {
      // Already gone.
    }
  };

  /// Reads the cached data of [scope] without a store (background job).
  static Future<({List<EduvidualAssignment> open, Set<String> done})> cached(LocalCache cache, String scope, DateTime now) async {
    final store = EduvidualStore(cache: cache, clock: () => now);
    store._readSnapshot(await cache.loadSnapshot(scope, snapshotKey));
    final done = await cache.loadSnapshot(scope, doneKey);
    store._manualDone = {for (final k in (done?['done'] as List? ?? const [])) '$k'};
    return (open: store.open, done: store._manualDone);
  }

  bool _disposed = false;

  // A sync may still finish after dispose (app closed, background job done).
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _client?.close();
    super.dispose();
  }
}
