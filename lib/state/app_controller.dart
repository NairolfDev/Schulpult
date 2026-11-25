import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/storage/local_cache.dart';

/// Central application state controller coordinating auth, sync, cache, and UI settings.
class AppController extends ChangeNotifier {
  AppController({
    WebUntisClient? client,
    LocalCache? cache,
  })  : _client = client ?? WebUntisClient(),
        _cache = cache ?? LocalCache(),
        _selectedWeekStart = mondayOf(DateTime.now());

  final WebUntisClient _client;
  final LocalCache _cache;

  UntisSession? _session;
  bool _isInitializing = false;
  bool _isLoading = false;
  String? _errorMessage;
  DateTime? _lastSyncedAt;
  UserSettings _settings = const UserSettings();
  MasterData _masterData = const MasterData();
  List<UntisLesson> _weekLessons = const [];
  DateTime _selectedWeekStart;
  List<UntisLesson> _todayLessons = const [];
  List<UntisLesson> _schoolDayLessons = const [];
  List<UntisAbsence> _absences = const [];
  List<UntisExam> _exams = const [];
  List<UntisHomework> _homeworks = const [];
  List<UntisClassRegEvent> _classRegEvents = const [];
  List<UntisMessage> _messages = const [];
  final Map<String, String> _permissionNotices = <String, String>{};
  String? _pendingAction;

  /// Optional callback invoked after [refreshAll] finishes syncing data.
  Future<void> Function()? onDataSynced;

  UntisSession? get session => _session;
  bool get isInitializing => _isInitializing;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  UserSettings get settings => _settings;
  MasterData get masterData => _masterData;
  List<UntisLesson> get weekLessons => _weekLessons;
  DateTime get selectedWeekStart => _selectedWeekStart;
  List<UntisLesson> get todayLessons => _todayLessons;
  List<UntisLesson> get schoolDayLessons => _schoolDayLessons;
  List<UntisAbsence> get absences => _absences;
  List<UntisExam> get exams => _exams;
  List<UntisHomework> get homeworks => _homeworks;
  List<UntisClassRegEvent> get classRegEvents => _classRegEvents;
  List<UntisMessage> get messages => _messages;
  Map<String, String> get permissionNotices =>
      Map<String, String>.unmodifiable(_permissionNotices);
  String? get pendingAction => _pendingAction;

  bool get isAuthenticated => _session != null;

  ThemeMode get themeMode {
    switch (_settings.themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
      default:
        return ThemeMode.system;
    }
  }

  String get studentDisplayName => _session?.username ?? '';

  String get classDisplayName {
    final klasseId = _session?.klasseId ?? 0;
    if (klasseId == 0) return '';
    for (final klasse in _masterData.klassen) {
      if (klasse.id == klasseId) {
        return klasse.name.isNotEmpty ? klasse.name : klasse.longName;
      }
    }
    return '';
  }

  List<UntisAbsence> get openAbsences =>
      _absences.where((a) => !a.isExcused).toList(growable: false);

  int get unreadMessageCount => _messages.where((m) => !m.isRead).length;

  /// Normalizes [date] to the Monday of its ISO week at `00:00`.
  static DateTime mondayOf(DateTime date) {
    final dayOnly = DateTime(date.year, date.month, date.day);
    return dayOnly.subtract(Duration(days: dayOnly.weekday - DateTime.monday));
  }

  /// Loads settings, cached snapshots, and saved credentials, then auto-logs in if available.
  Future<void> initialize() async {
    _isInitializing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _settings = await _cache.loadSettings();
      await _loadCachedSnapshots();

      final creds = await _cache.loadCredentials();
      if (creds == null) {
        _isInitializing = false;
        notifyListeners();
        return;
      }

      final effectiveProxy = creds.corsProxyUrl.isNotEmpty
          ? creds.corsProxyUrl
          : _settings.corsProxyUrl;

      if (_session != null) {
        _client.restoreSession(
          _session!,
          password: creds.password,
          corsProxyUrl: effectiveProxy,
        );
        _isInitializing = false;
        notifyListeners();
      }

      try {
        final loggedIn = await _client.login(
          server: creds.server,
          school: creds.school,
          username: creds.username,
          password: creds.password,
          corsProxyUrl: effectiveProxy,
        );
        _session = loggedIn;
        await _cache.saveSnapshot('session', loggedIn.toJson());
        _isInitializing = false;
        notifyListeners();
        await refreshAll();
      } on UntisAuthException catch (e) {
        _session = null;
        _errorMessage = e.message;
        _isInitializing = false;
        notifyListeners();
      } catch (e) {
        if (_session != null) {
          // Keep cached session & offline snapshot data if network is unavailable.
          _errorMessage = e.toString();
          _isInitializing = false;
          notifyListeners();
        } else {
          _errorMessage = e.toString();
          _isInitializing = false;
          notifyListeners();
        }
      }
    } catch (e) {
      _errorMessage = e.toString();
      _isInitializing = false;
      notifyListeners();
    }
  }

  /// Authenticates against WebUntis, persists credentials, and performs an initial sync.
  Future<bool> login({
    required String server,
    required String school,
    required String username,
    required String password,
    String corsProxyUrl = '',
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final trimmedServer = server.trim();
    final trimmedSchool = school.trim();
    final trimmedUsername = username.trim();
    final trimmedProxy = corsProxyUrl.trim();
    final effectiveProxy =
        trimmedProxy.isNotEmpty ? trimmedProxy : _settings.corsProxyUrl;

    try {
      if (trimmedProxy.isNotEmpty && trimmedProxy != _settings.corsProxyUrl) {
        _settings = _settings.copyWith(corsProxyUrl: trimmedProxy);
        await _cache.saveSettings(_settings);
      }

      final loggedIn = await _client.login(
        server: trimmedServer,
        school: trimmedSchool,
        username: trimmedUsername,
        password: password,
        corsProxyUrl: effectiveProxy,
      );

      _session = loggedIn;
      await _cache.saveCredentials(
        SavedCredentials(
          server: trimmedServer,
          school: trimmedSchool,
          username: trimmedUsername,
          password: password,
          corsProxyUrl: effectiveProxy,
        ),
      );
      await _cache.saveSnapshot('session', loggedIn.toJson());
      await refreshAll();
      return true;
    } on UntisAuthException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Syncs master data, timetables, absences, exams, homeworks, classreg, and messages.
  Future<void> refreshAll() async {
    final currentSession = _session;
    if (currentSession == null) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = _selectedWeekStart;
    final weekEnd = weekStart.add(const Duration(days: 6));

    final absenceStart = today.subtract(const Duration(days: 120));
    final absenceEnd = today.add(const Duration(days: 30));
    final examStart = today.subtract(const Duration(days: 14));
    final examEnd = today.add(const Duration(days: 90));
    final homeworkStart = today.subtract(const Duration(days: 14));
    final homeworkEnd = today.add(const Duration(days: 30));
    final classRegStart = today.subtract(const Duration(days: 30));
    final classRegEnd = today.add(const Duration(days: 7));

    String? firstError;

    Future<void> runModule(
      String? permissionKey,
      Future<void> Function() action, {
      bool isPrimary = false,
    }) async {
      try {
        await action();
        if (permissionKey != null) {
          _permissionNotices.remove(permissionKey);
        }
      } on UntisPermissionException catch (e) {
        if (permissionKey != null) {
          _permissionNotices[permissionKey] = e.message;
        }
      } catch (e) {
        if (isPrimary || firstError == null) {
          firstError ??= e.toString();
        }
      }
    }

    final todayInSelectedWeek =
        !today.isBefore(weekStart) && !today.isAfter(weekEnd);

    await Future.wait([
      runModule(null, () async {
        _masterData = await _client.getMasterData();
      }, isPrimary: true),
      runModule(null, () async {
        final lessons = await _client.getTimetable(
          elementId: currentSession.personId,
          elementType: currentSession.personType,
          start: weekStart,
          end: weekEnd,
        );
        _weekLessons = List<UntisLesson>.unmodifiable(lessons);
        if (todayInSelectedWeek) {
          final todayInt = formatUntisDate(today);
          _todayLessons = List<UntisLesson>.unmodifiable(
            lessons.where((l) => l.date == todayInt),
          );
        }
      }, isPrimary: true),
      if (!todayInSelectedWeek)
        runModule(null, () async {
          final lessons = await _client.getTimetable(
            elementId: currentSession.personId,
            elementType: currentSession.personType,
            start: today,
            end: today,
          );
          _todayLessons = List<UntisLesson>.unmodifiable(lessons);
        }),
      runModule('absences', () async {
        _absences = List<UntisAbsence>.unmodifiable(
          await _client.getAbsences(absenceStart, absenceEnd),
        );
      }),
      runModule('exams', () async {
        _exams = List<UntisExam>.unmodifiable(
          await _client.getExams(examStart, examEnd),
        );
      }),
      runModule('homeworks', () async {
        _homeworks = List<UntisHomework>.unmodifiable(
          await _client.getHomeworks(homeworkStart, homeworkEnd),
        );
      }),
      runModule('classreg', () async {
        _classRegEvents = List<UntisClassRegEvent>.unmodifiable(
          await _client.getClassRegEvents(classRegStart, classRegEnd),
        );
      }),
      runModule('messages', () async {
        _messages = List<UntisMessage>.unmodifiable(
          await _client.getMessages(),
        );
      }),
    ]);

    _session = _client.session ?? _session;
    _errorMessage = firstError;
    _lastSyncedAt = DateTime.now();

    await _saveSnapshots();
    if (onDataSynced != null) {
      await onDataSynced!();
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Switches the active week to the Monday of [weekMonday] and loads its timetable.
  Future<void> loadWeek(DateTime weekMonday) async {
    final normalized = mondayOf(weekMonday);
    _selectedWeekStart = normalized;

    final currentSession = _session;
    if (currentSession == null) {
      notifyListeners();
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final weekEnd = normalized.add(const Duration(days: 6));
      final lessons = await _client.getTimetable(
        elementId: currentSession.personId,
        elementType: currentSession.personType,
        start: normalized,
        end: weekEnd,
      );
      _weekLessons = List<UntisLesson>.unmodifiable(lessons);

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      if (!today.isBefore(normalized) && !today.isAfter(weekEnd)) {
        final todayInt = formatUntisDate(today);
        _todayLessons = List<UntisLesson>.unmodifiable(
          lessons.where((l) => l.date == todayInt),
        );
      }

      await _cache.saveSnapshot('week_lessons', {
        'weekStart': _selectedWeekStart.toIso8601String(),
        'items': _weekLessons.map((e) => e.toJson()).toList(growable: false),
      });
    } on UntisPermissionException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Fetches the timetable for any [entity] (class, teacher, room, subject) for [weekStart].
  Future<List<UntisLesson>> loadFilteredTimetable(
    UntisEntity entity,
    DateTime weekStart,
  ) async {
    if (_session == null) return const [];
    final monday = mondayOf(weekStart);
    final sunday = monday.add(const Duration(days: 6));

    try {
      final lessons = await _client.getTimetable(
        elementId: entity.id,
        elementType: entity.type,
        start: monday,
        end: sunday,
      );
      _permissionNotices.remove('filter');
      notifyListeners();
      return List<UntisLesson>.unmodifiable(lessons);
    } on UntisPermissionException catch (e) {
      _permissionNotices['filter'] = e.message;
      notifyListeners();
      return const [];
    }
  }

  /// Loads a school-wide day snapshot across classes or rooms with concurrency 4.
  Future<void> loadSchoolDaySnapshot(DateTime date) async {
    if (_session == null) return;

    final day = DateTime(date.year, date.month, date.day);
    final useKlassen = _masterData.klassen.isNotEmpty;
    final entities = useKlassen ? _masterData.klassen : _masterData.rooms;
    final fallbackType = useKlassen ? 1 : 4;

    if (entities.isEmpty) {
      _schoolDayLessons = const [];
      notifyListeners();
      return;
    }

    _isLoading = true;
    notifyListeners();

    final collected = <String, UntisLesson>{};
    var successCount = 0;
    String? permissionMessage;

    try {
      await _runWithConcurrency(entities, 4, (entity) async {
        final elementType = entity.type != 0 ? entity.type : fallbackType;
        try {
          final lessons = await _client.getTimetable(
            elementId: entity.id,
            elementType: elementType,
            start: day,
            end: day,
          );
          successCount++;
          for (final lesson in lessons) {
            final key =
                '${lesson.id}:${lesson.date}:${lesson.startTime}:${lesson.endTime}';
            collected[key] = lesson;
          }
        } on UntisPermissionException catch (e) {
          permissionMessage = e.message;
        }
      });

      if (successCount > 0) {
        _permissionNotices.remove('filter');
        final sorted = collected.values.toList(growable: false)
          ..sort((a, b) {
            final startCmp = a.startTime.compareTo(b.startTime);
            if (startCmp != 0) return startCmp;
            final endCmp = a.endTime.compareTo(b.endTime);
            if (endCmp != 0) return endCmp;
            return a.id.compareTo(b.id);
          });
        _schoolDayLessons = List<UntisLesson>.unmodifiable(sorted);
        await _cache.saveSnapshot('school_day_lessons', {
          'date': formatUntisDate(day),
          'items':
              _schoolDayLessons.map((e) => e.toJson()).toList(growable: false),
        });
      } else if (permissionMessage != null) {
        _permissionNotices['filter'] = permissionMessage!;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Submits a self-reported absence and refreshes the absence list on success.
  Future<void> reportAbsence({
    required DateTime start,
    required DateTime end,
    required String reason,
    String note = '',
  }) async {
    try {
      await _client.reportAbsence(
        start: start,
        end: end,
        reason: reason,
        note: note,
      );
      _permissionNotices.remove('absences');
      final today = DateTime.now();
      _absences = List<UntisAbsence>.unmodifiable(
        await _client.getAbsences(
          today.subtract(const Duration(days: 120)),
          today.add(const Duration(days: 30)),
        ),
      );
      await _cache.saveSnapshot('absences', {
        'items': _absences.map((e) => e.toJson()).toList(growable: false),
      });
      notifyListeners();
    } on UntisPermissionException catch (e) {
      _permissionNotices['absences'] = e.message;
      notifyListeners();
      rethrow;
    }
  }

  /// Persists updated [UserSettings] and notifies listeners.
  Future<void> updateSettings(UserSettings next) async {
    _settings = next;
    await _cache.saveSettings(next);
    notifyListeners();
  }

  /// Queues a deep-link action such as `'quickprint'` or `'report'`.
  void setPendingAction(String? action) {
    if (_pendingAction == action) return;
    _pendingAction = action;
    notifyListeners();
  }

  /// Returns and clears the current [pendingAction] without rebuilding listeners synchronously.
  String? consumePendingAction() {
    final action = _pendingAction;
    _pendingAction = null;
    return action;
  }

  /// Logs out of WebUntis and clears stored credentials and cached snapshots.
  Future<void> logout() async {
    await _client.logout();
    await _cache.clearCredentials();

    const cleared = <String, dynamic>{'cleared': true};
    await Future.wait([
      _cache.saveSnapshot('session', cleared),
      _cache.saveSnapshot('master_data', cleared),
      _cache.saveSnapshot('week_lessons', cleared),
      _cache.saveSnapshot('today_lessons', cleared),
      _cache.saveSnapshot('school_day_lessons', cleared),
      _cache.saveSnapshot('absences', cleared),
      _cache.saveSnapshot('exams', cleared),
      _cache.saveSnapshot('homeworks', cleared),
      _cache.saveSnapshot('classreg', cleared),
      _cache.saveSnapshot('messages', cleared),
      _cache.saveSnapshot('meta', cleared),
    ]);

    _session = null;
    _masterData = const MasterData();
    _weekLessons = const [];
    _todayLessons = const [];
    _schoolDayLessons = const [];
    _absences = const [];
    _exams = const [];
    _homeworks = const [];
    _classRegEvents = const [];
    _messages = const [];
    _permissionNotices.clear();
    _lastSyncedAt = null;
    _errorMessage = null;
    _pendingAction = null;
    notifyListeners();
  }

  Future<void> _loadCachedSnapshots() async {
    final sessionMap = await _cache.loadSnapshot('session');
    if (sessionMap != null &&
        sessionMap['cleared'] != true &&
        (sessionMap['sessionId']?.toString().isNotEmpty ?? false)) {
      _session = UntisSession.fromJson(sessionMap);
    }

    final masterMap = await _cache.loadSnapshot('master_data');
    if (masterMap != null && masterMap['cleared'] != true) {
      _masterData = MasterData.fromJson(masterMap);
    }

    final weekMap = await _cache.loadSnapshot('week_lessons');
    if (weekMap != null && weekMap['cleared'] != true) {
      final rawWeekStart = weekMap['weekStart']?.toString();
      final parsedStart =
          rawWeekStart != null ? DateTime.tryParse(rawWeekStart) : null;
      if (parsedStart != null) {
        _selectedWeekStart = mondayOf(parsedStart);
      }
      _weekLessons = _decodeSnapshotList(weekMap, UntisLesson.fromJson);
    }

    final todayMap = await _cache.loadSnapshot('today_lessons');
    if (todayMap != null && todayMap['cleared'] != true) {
      _todayLessons = _decodeSnapshotList(todayMap, UntisLesson.fromJson);
    }

    final schoolDayMap = await _cache.loadSnapshot('school_day_lessons');
    if (schoolDayMap != null && schoolDayMap['cleared'] != true) {
      _schoolDayLessons =
          _decodeSnapshotList(schoolDayMap, UntisLesson.fromJson);
    }

    final absencesMap = await _cache.loadSnapshot('absences');
    if (absencesMap != null && absencesMap['cleared'] != true) {
      _absences = _decodeSnapshotList(absencesMap, UntisAbsence.fromJson);
    }

    final examsMap = await _cache.loadSnapshot('exams');
    if (examsMap != null && examsMap['cleared'] != true) {
      _exams = _decodeSnapshotList(examsMap, UntisExam.fromJson);
    }

    final homeworksMap = await _cache.loadSnapshot('homeworks');
    if (homeworksMap != null && homeworksMap['cleared'] != true) {
      _homeworks = _decodeSnapshotList(homeworksMap, UntisHomework.fromJson);
    }

    final classRegMap = await _cache.loadSnapshot('classreg');
    if (classRegMap != null && classRegMap['cleared'] != true) {
      _classRegEvents =
          _decodeSnapshotList(classRegMap, UntisClassRegEvent.fromJson);
    }

    final messagesMap = await _cache.loadSnapshot('messages');
    if (messagesMap != null && messagesMap['cleared'] != true) {
      _messages = _decodeSnapshotList(messagesMap, UntisMessage.fromJson);
    }

    final metaMap = await _cache.loadSnapshot('meta');
    if (metaMap != null && metaMap['cleared'] != true) {
      final rawSynced = metaMap['lastSyncedAt']?.toString();
      _lastSyncedAt = rawSynced != null ? DateTime.tryParse(rawSynced) : null;
      final rawNotices = metaMap['permissionNotices'];
      if (rawNotices is Map) {
        _permissionNotices
          ..clear()
          ..addAll(
            rawNotices.map(
              (key, value) => MapEntry(key.toString(), value.toString()),
            ),
          );
      }
    }
  }

  Future<void> _saveSnapshots() async {
    await Future.wait([
      if (_session != null) _cache.saveSnapshot('session', _session!.toJson()),
      _cache.saveSnapshot('master_data', _masterData.toJson()),
      _cache.saveSnapshot('week_lessons', {
        'weekStart': _selectedWeekStart.toIso8601String(),
        'items': _weekLessons.map((e) => e.toJson()).toList(growable: false),
      }),
      _cache.saveSnapshot('today_lessons', {
        'date': formatUntisDate(DateTime.now()),
        'items': _todayLessons.map((e) => e.toJson()).toList(growable: false),
      }),
      _cache.saveSnapshot('absences', {
        'items': _absences.map((e) => e.toJson()).toList(growable: false),
      }),
      _cache.saveSnapshot('exams', {
        'items': _exams.map((e) => e.toJson()).toList(growable: false),
      }),
      _cache.saveSnapshot('homeworks', {
        'items': _homeworks.map((e) => e.toJson()).toList(growable: false),
      }),
      _cache.saveSnapshot('classreg', {
        'items': _classRegEvents.map((e) => e.toJson()).toList(growable: false),
      }),
      _cache.saveSnapshot('messages', {
        'items': _messages.map((e) => e.toJson()).toList(growable: false),
      }),
      _cache.saveSnapshot('meta', {
        'lastSyncedAt': _lastSyncedAt?.toIso8601String(),
        'permissionNotices': _permissionNotices,
      }),
    ]);
  }
}

List<T> _decodeSnapshotList<T>(
  Map<String, dynamic> map,
  T Function(Map<String, dynamic>) fromJson,
) {
  final raw = map['items'];
  if (raw is! List) return const [];
  return List<T>.unmodifiable(
    raw.whereType<Map>().map((item) => fromJson(Map<String, dynamic>.from(item))),
  );
}

Future<void> _runWithConcurrency<T>(
  List<T> items,
  int maxConcurrency,
  Future<void> Function(T item) task,
) async {
  if (items.isEmpty) return;
  final workerCount = math.min(maxConcurrency, items.length);
  var index = 0;

  Future<void> worker() async {
    while (true) {
      final currentIndex = index++;
      if (currentIndex >= items.length) break;
      await task(items[currentIndex]);
    }
  }

  await Future.wait(List.generate(workerCount, (_) => worker()));
}
