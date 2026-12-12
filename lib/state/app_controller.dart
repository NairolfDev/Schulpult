import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/services/grade_calculator.dart';
import 'package:units/core/services/material_files.dart';
import 'package:units/core/services/profile_enricher.dart';
import 'package:units/core/services/schedule_utils.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/sync/device_sync.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/services/planner_logic.dart';
import 'package:units/state/planner_store.dart';
import 'package:units/state/eduvidual_store.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/course_materials.dart';

/// Which screen family the router should show.
enum AppPhase {
  /// Settings and profiles are being loaded.
  starting,

  /// No profile yet: welcome → school search → login.
  onboarding,

  /// More than one profile: the user picks one.
  choosingProfile,

  /// A profile is selected but has no usable credentials.
  needsLogin,

  /// Logged in (or offline with cached data).
  ready,
}

/// Why an optional data module could not be loaded.
enum ModuleIssueKind { forbidden, unavailable, offline, failed }

class ModuleIssue {
  const ModuleIssue(this.kind, this.detail);

  final ModuleIssueKind kind;
  final String detail;
}

/// Errors that affect the whole app (login or timetable failed).
enum AppErrorKind {
  auth,
  network,
  server,

  /// No system keychain to keep the login in (Linux without Secret Service).
  keychain,
}

class AppError {
  const AppError(this.kind, this.detail);

  final AppErrorKind kind;
  final String detail;

  @override
  String toString() => detail;
}

/// Data module keys used for [AppController.moduleIssues].
abstract final class AppModules {
  static const timetable = 'timetable';
  static const masterData = 'masterData';
  static const absences = 'absences';
  static const exams = 'exams';
  static const homeworks = 'homeworks';
  static const classreg = 'classreg';
  static const messages = 'messages';
  static const grades = 'grades';
  static const filter = 'filter';
  static const holidays = 'holidays';
  static const news = 'news';
}

/// Central application state: profiles, login, sync, caches, grade book.
class AppController extends ChangeNotifier {
  AppController({
    WebUntisClient? client,
    LocalCache? cache,
    DateTime Function()? clock,
    WebUntisClient Function()? clientFactory,
    EduvidualClient Function()? eduvidualClientFactory,
  })  : _cache = cache ?? LocalCache(),
        _clock = clock ?? DateTime.now,
        _clientFactory = clientFactory ??
            (client != null ? (() => client) : WebUntisClient.new) {
    _client = client ?? _clientFactory();
    _selectedWeekStart = currentSchoolWeek(_clock());
    planner = PlannerStore(cache: _cache, clock: _clock)..addListener(notifyListeners);
    eduvidual = EduvidualStore(
      cache: _cache,
      clientFactory: eduvidualClientFactory,
      clock: _clock,
      profileIds: () => _profiles.where((p) => !p.isDemo).map((p) => p.id),
    )..addListener(notifyListeners);
  }

  /// Eduvidual (Moodle) linked to the active profile.
  late final EduvidualStore eduvidual;
  Future<void>? _eduvidualSync;

  /// Personal to-dos, homework ticks and notes of the active profile.
  late final PlannerStore planner;

  /// Same settings and own data on all devices (Firebase), once signed in.
  late final DeviceSync sync = DeviceSync(controller: this, cache: _cache);
  bool _syncStarted = false;

  /// Starts [sync] (the app does, tests leave it off).
  Future<void> startDeviceSync() {
    _syncStarted = true;
    return sync.start();
  }

  static const _maxCachedWeeks = 12;
  static const _persistedWeeks = 8;
  static const _weekFreshness = Duration(minutes: 5);
  static const demoProfileId = 'demo';

  final LocalCache _cache;
  final DateTime Function() _clock;
  final WebUntisClient Function() _clientFactory;
  late WebUntisClient _client;

  AppPhase _phase = AppPhase.starting;
  UserSettings _settings = const UserSettings();
  List<SchoolProfile> _profiles = const [];
  SchoolProfile? _activeProfile;
  bool _isAddingProfile = false;
  SchoolSearchResult? _draftSchool;

  UntisSession? _session;
  int _busy = 0;
  Future<void>? _syncFuture;
  AppError? _error;
  final Map<String, ModuleIssue> _moduleIssues = <String, ModuleIssue>{};
  DateTime? _lastSyncedAt;

  MasterData _masterData = const MasterData();
  // ignore: prefer_collection_literals
  final LinkedHashMap<int, List<UntisLesson>> _weekCache =
      LinkedHashMap<int, List<UntisLesson>>();
  final Map<int, DateTime> _weekFetchedAt = <int, DateTime>{};
  final Set<int> _loadingWeeks = <int>{};
  late DateTime _selectedWeekStart;
  List<UntisLesson> _todayLessons = const [];
  int _todayLessonsDate = 0;
  List<UntisLesson> _schoolDayLessons = const [];
  int _schoolDayDate = 0;
  List<UntisAbsence> _absences = const [];
  List<UntisExam> _exams = const [];
  List<UntisHomework> _homeworks = const [];
  List<UntisClassRegEvent> _classRegEvents = const [];
  List<UntisMessage> _messages = const [];
  List<UntisGrade> _untisGrades = const [];
  SchoolYear? _schoolYear;
  GradeBook _gradeBook = const GradeBook();
  List<UntisHoliday> _holidays = const [];
  List<UntisNewsItem> _news = const [];
  int _newsDate = 0;
  final Map<String, LessonExtraInfo?> _lessonInfo = <String, LessonExtraInfo?>{};
  bool _profileEnrichedThisSession = false;
  bool _holidaysLoadedThisSession = false;
  bool _gradePromptsShown = false;
  String? _pendingAction;

  /// Invoked after every successful sync (home widgets, notifications).
  Future<void> Function()? onDataSynced;

  /// Invoked after settings changed (background sync, notifications).
  Future<void> Function(UserSettings previous, UserSettings next)?
      onSettingsChanged;

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  DateTime get now => _clock();
  AppPhase get phase => _phase;
  UserSettings get settings => _settings;
  List<SchoolProfile> get profiles => _profiles;
  SchoolProfile? get activeProfile => _activeProfile;
  bool get isDemo => _activeProfile?.isDemo ?? false;
  bool get isAddingProfile => _isAddingProfile;
  SchoolSearchResult? get draftSchool => _draftSchool;
  WebUntisClient get client => _client;

  UntisSession? get session => _session;
  bool get isAuthenticated => _session != null;
  bool get isInitializing => _phase == AppPhase.starting;
  bool get isLoading => _busy > 0;
  bool get isSyncing => _syncFuture != null;
  AppError? get error => _error;

  /// The last sync could not reach WebUntis; saved data is shown.
  bool get isOffline => _error?.kind == AppErrorKind.network;
  String? get errorMessage => _error?.detail;
  Map<String, ModuleIssue> get moduleIssues =>
      Map<String, ModuleIssue>.unmodifiable(_moduleIssues);
  ModuleIssue? issueFor(String module) => _moduleIssues[module];
  DateTime? get lastSyncedAt => _lastSyncedAt;

  /// Legacy view of [moduleIssues] for permission problems.
  Map<String, String> get permissionNotices => {
        for (final e in _moduleIssues.entries)
          if (e.value.kind == ModuleIssueKind.forbidden) e.key: e.value.detail,
      };

  MasterData get masterData => _masterData;
  DateTime get selectedWeekStart => _selectedWeekStart;
  List<UntisLesson> get weekLessons => lessonsForWeek(_selectedWeekStart);
  List<UntisLesson> get schoolDayLessons => _schoolDayLessons;

  /// Whether [schoolDayLessons] belongs to [day] (free rooms, teacher finder).
  bool hasSchoolDayFor(DateTime day) =>
      _schoolDayDate != 0 && _schoolDayDate == formatUntisDate(_dayOf(day));
  List<UntisAbsence> get absences => _absences;
  List<UntisExam> get exams => _exams;
  List<UntisHomework> get homeworks => _homeworks;
  List<UntisClassRegEvent> get classRegEvents => _classRegEvents;
  List<UntisMessage> get messages => _messages;

  /// False once WebUntis says this school or account has no messages: the
  /// tab then disappears.
  bool get hasMessages => switch (_moduleIssues[AppModules.messages]?.kind) {
        ModuleIssueKind.forbidden || ModuleIssueKind.unavailable => false,
        _ => true,
      };
  List<UntisGrade> get untisGrades => _untisGrades;
  GradeBook get gradeBook => _gradeBook;

  /// School holidays (cached per profile).
  List<UntisHoliday> get holidays => _holidays;

  /// The holiday containing [day], if any.
  UntisHoliday? holidayOn(DateTime day) => PlannerLogic.holidayOn(day, _holidays);

  /// Current or next holiday.
  UntisHoliday? get nextHoliday => PlannerLogic.currentOrNextHoliday(now, _holidays);

  /// School news of today (empty when the school publishes none).
  List<UntisNewsItem> get todayNews =>
      _newsDate == formatUntisDate(now) ? _news : const [];

  /// Homework not yet ticked off (WebUntis or locally), soonest first.
  List<UntisHomework> get openHomeworks {
    final today = formatUntisDate(now);
    return _homeworks
        .where((h) => !planner.isHomeworkDone(h) && h.dueDate >= today)
        .toList(growable: false)
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
  }
  String? get pendingAction => _pendingAction;

  SchoolYear get schoolYear => _schoolYear ?? SchoolYear.fallbackFor(now);

  /// Lessons of today (raw, not merged).
  List<UntisLesson> get todayLessons {
    final today = formatUntisDate(now);
    final week = _weekCache[formatUntisDate(mondayOf(now))];
    if (week != null) {
      return List<UntisLesson>.unmodifiable(week.where((l) => l.date == today));
    }
    return _todayLessonsDate == today ? _todayLessons : const [];
  }

  /// The next day (today or later) that has lessons in the cached weeks.
  (DateTime, List<UntisLesson>)? get nextSchoolDay =>
      ScheduleUtils.nextSchoolDay(_weekCache.values.expand((w) => w), now);

  bool isWeekLoading(DateTime monday) =>
      _loadingWeeks.contains(formatUntisDate(mondayOf(monday)));

  bool isWeekCached(DateTime monday) =>
      _weekCache.containsKey(formatUntisDate(mondayOf(monday)));

  List<UntisLesson> lessonsForWeek(DateTime monday) =>
      _weekCache[formatUntisDate(mondayOf(monday))] ?? const [];

  /// Applies the "merge double lessons" setting.
  List<UntisLesson> displayLessons(List<UntisLesson> lessons) =>
      _settings.mergeDoubleLessons
          ? TimetableAnalyzer.mergeConsecutiveLessons(lessons)
          : (List<UntisLesson>.of(lessons)
            ..sort((a, b) {
              final d = a.date.compareTo(b.date);
              return d != 0 ? d : a.startTime.compareTo(b.startTime);
            }));

  ThemeMode get themeMode => switch (_settings.themeMode) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  /// `null` follows the system language.
  Locale? get locale => switch (_settings.languageCode) {
        'de' => const Locale('de'),
        'en' => const Locale('en'),
        _ => null,
      };

  String get studentDisplayName => _activeProfile?.effectiveStudentName ?? '';

  String get classDisplayName {
    final fromProfile = _activeProfile?.className ?? '';
    if (fromProfile.isNotEmpty) return fromProfile;
    final klasseId = _session?.klasseId ?? 0;
    if (klasseId == 0) return '';
    for (final klasse in _masterData.klassen) {
      if (klasse.id == klasseId) return klasse.displayName;
    }
    return '';
  }

  List<UntisAbsence> get openAbsences =>
      _absences.where((a) => !a.isExcused).toList(growable: false);

  int get unreadMessageCount => _messages.where((m) => !m.isRead).length;

  AbsenceSummary get absenceSummary => AbsenceStats.summarize(
        absences: _absences,
        timegrid: _masterData.timegrid,
        schoolYear: schoolYear,
        threshold: _settings.absenceThresholdHours,
        holidays: _holidays,
      );

  /// Exams from now on, soonest first.
  List<UntisExam> get upcomingExams {
    final current = now;
    final list = _exams.where((e) {
      final day = parseUntisDate(e.date);
      final end = DateTime(
        day.year,
        day.month,
        day.day,
        e.endTime ~/ 100,
        e.endTime % 100,
      );
      return e.endTime == 0 ? !day.isBefore(_dayOf(current)) : end.isAfter(current);
    }).toList()
      ..sort((a, b) {
        final d = a.date.compareTo(b.date);
        return d != 0 ? d : a.startTime.compareTo(b.startTime);
      });
    return list;
  }

  UntisExam? get nextExam {
    final upcoming = upcomingExams;
    return upcoming.isEmpty ? null : upcoming.first;
  }

  /// Exams that take place during [lesson] (same day, overlapping time or
  /// same subject).
  List<UntisExam> examsForLesson(UntisLesson lesson) {
    final subject = lesson.subjectKey;
    return _exams.where((exam) {
      if (exam.date != lesson.date) return false;
      final overlaps = exam.startTime < lesson.endTime &&
          exam.endTime > lesson.startTime;
      final sameSubject =
          subject.isNotEmpty && exam.subject.trim().toUpperCase() == subject;
      if (exam.startTime == 0 && exam.endTime == 0) return sameSubject;
      return overlaps && (sameSubject || exam.subject.trim().isEmpty);
    }).toList(growable: false);
  }

  /// Homework due in [lesson] (same day and subject).
  List<UntisHomework> homeworksForLesson(UntisLesson lesson) {
    final subject = lesson.subjectKey;
    if (subject.isEmpty) return const [];
    return _homeworks
        .where((hw) =>
            hw.dueDate == lesson.date &&
            hw.subject.trim().toUpperCase() == subject)
        .toList(growable: false);
  }

  /// Teachers for the filter: the master data, else (students often may not
  /// list teachers) everyone in the school-wide day of all classes and in the
  /// own cached timetable.
  List<UntisEntity> get teachers {
    if (_masterData.teachers.isNotEmpty) return _masterData.teachers;
    final byId = <int, UntisEntity>{};
    for (final l in [..._schoolDayLessons, ...knownLessons]) {
      for (final t in l.teachers) {
        if (t.id > 0 && t.name.isNotEmpty) byId.putIfAbsent(t.id, () => t);
      }
    }
    return byId.values.toList(growable: false);
  }

  /// All lessons known locally (cached weeks + today), used for prompts.
  List<UntisLesson> get knownLessons {
    final seen = <String>{};
    final result = <UntisLesson>[];
    void add(UntisLesson l) {
      if (seen.add('${l.id}:${l.date}:${l.startTime}')) result.add(l);
    }

    for (final week in _weekCache.values) {
      week.forEach(add);
    }
    _todayLessons.forEach(add);
    return result;
  }

  /// Grade questions to ask at app start.
  List<GradePrompt> get gradePrompts => _settings.gradePromptsEnabled
      ? GradeCalculator.pendingPrompts(_gradeBook, knownLessons, now)
      : const [];

  bool get shouldShowGradePrompts =>
      !_gradePromptsShown && gradePrompts.isNotEmpty;

  void markGradePromptsShown() {
    _gradePromptsShown = true;
  }

  /// WebUntis subject colors, only when the user picked them in settings.
  Map<String, String>? get webUntisSubjectColors {
    if (_settings.subjectColorSource != 'webuntis') return null;
    return {
      for (final s in _masterData.subjects)
        if (s.name.isNotEmpty && s.backColor.isNotEmpty)
          s.name.toUpperCase(): s.backColor,
    };
  }

  /// Full subject name for a short code (e.g. "M" → "Mathematik"), or ''.
  String subjectLongName(String code) => subjectLongNames[code.toUpperCase()] ?? '';

  /// Best display name of a lesson's subject: long name, else the short label.
  String subjectName(UntisLesson lesson) {
    final own = lesson.subjects.isNotEmpty ? lesson.subjects.first.longName : '';
    if (own.isNotEmpty) return own;
    final long = subjectLongName(lesson.subjectKey);
    return long.isNotEmpty ? long : lesson.subjectLabel;
  }

  Map<String, String> get subjectLongNames => {
        for (final s in _masterData.subjects)
          if (s.name.isNotEmpty) s.name.toUpperCase(): s.longName,
      };

  /// WebUntis subject code of an Eduvidual course ("SJ 26/27 5B DBI" → DBI).
  String? eduvidualSubject(String courseName) => subjectCodeFor(courseName, subjectLongNames);

  /// Short label of an Eduvidual course for lists: "Datenbanken (DBI)" when
  /// it maps to a subject, else the course name without "SJ 26/27 5B".
  String eduvidualCourseLabel(String courseName) {
    final code = eduvidualSubject(courseName);
    return code != null ? subjectCodeLabel(code) : parseSjCourse(courseName)?.rest ?? courseName;
  }

  /// "Datenbanken (DBI)", or the bare code without a long name.
  String subjectCodeLabel(String code) {
    final long = subjectLongName(code);
    return long.isNotEmpty ? '$long (${code.toUpperCase()})' : code.toUpperCase();
  }

  /// This year's Eduvidual courses of a WebUntis subject.
  List<EduvidualCourse> materialCoursesFor(String subject) => [
        for (final c in eduvidual.currentCourses)
          if (eduvidualSubject(c.fullName) == subject.toUpperCase()) c,
      ];

  /// Subjects with a course this year, by label.
  List<String> get materialSubjects {
    final codes = {for (final c in eduvidual.currentCourses) ?eduvidualSubject(c.fullName)};
    return codes.toList()..sort((a, b) => subjectCodeLabel(a).toLowerCase().compareTo(subjectCodeLabel(b).toLowerCase()));
  }

  /// This year's courses that belong to no subject ("Other courses").
  List<EduvidualCourse> get otherMaterialCourses => [
        for (final c in eduvidual.currentCourses)
          if (eduvidualSubject(c.fullName) == null) c,
      ];

  /// Files and links of a subject's courses, newest first.
  List<CourseMaterial> materialsFor(String subject) => _materialsOf(materialCoursesFor(subject));

  List<CourseMaterial> materialsOfCourse(EduvidualCourse course) => _materialsOf([course]);

  // ponytail: recomputed per build; memoize per contents version if lists get slow.
  List<CourseMaterial> _materialsOf(List<EduvidualCourse> courses) => courses.isEmpty
      ? const []
      : materialsOf(courses, eduvidual.contents, eduvidual.assignments, siteUrl: eduvidual.siteUrl);

  /// Upcoming Eduvidual quizzes that WebUntis does not already list as an
  /// exam of the same subject on the same day.
  List<EduvidualEvent> get eduvidualQuizzes {
    if (!eduvidual.isConnected) return const [];
    return [
      for (final q in eduvidual.quizzes)
        if (!_exams.any((e) =>
            e.date == formatUntisDate(q.at) &&
            e.subject.toUpperCase() == eduvidualSubject(q.courseName)))
          q,
    ];
  }

  /// Normalizes [date] to the Monday of its ISO week at `00:00`.
  static DateTime mondayOf(DateTime date) {
    final dayOnly = DateTime(date.year, date.month, date.day);
    return DateTime(
      dayOnly.year,
      dayOnly.month,
      dayOnly.day - (dayOnly.weekday - DateTime.monday),
    );
  }

  /// The week the timetable opens with: this week, on Saturday/Sunday the
  /// next one.
  static DateTime currentSchoolWeek(DateTime now) {
    final monday = mondayOf(now);
    if (now.weekday >= DateTime.saturday) {
      return DateTime(monday.year, monday.month, monday.day + 7);
    }
    return monday;
  }

  static DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

  bool get _persist => !(_activeProfile?.isDemo ?? true);
  String get _scope => _activeProfile?.id ?? '';

  // ---------------------------------------------------------------------------
  // Start-up and profiles
  // ---------------------------------------------------------------------------

  /// Loads settings and profiles and decides where to start.
  Future<void> initialize() async {
    _phase = AppPhase.starting;
    notifyListeners();
    try {
      _settings = await _cache.loadSettings();
      var profiles = await _cache.loadProfiles();
      if (profiles.isEmpty) {
        final migrated = await _cache.migrateLegacyAccount();
        if (migrated != null) profiles = [migrated];
      }
      _profiles = List<SchoolProfile>.unmodifiable(profiles);
    } catch (e) {
      _profiles = const [];
    }

    if (_profiles.isEmpty) {
      _phase = AppPhase.onboarding;
      notifyListeners();
      return;
    }
    if (_profiles.length == 1) {
      await activateProfile(_profiles.first.id);
      return;
    }
    _phase = AppPhase.choosingProfile;
    notifyListeners();
  }

  /// Switches to the profile [id]: loads its cache, then logs in and syncs.
  Future<void> activateProfile(String id) async {
    final match = _profiles.where((p) => p.id == id);
    if (match.isEmpty) return;
    // A running sync would keep the new profile from logging in and save the
    // old profile's data under the new one.
    // ponytail: waits until the request timeout at worst.
    await _syncFuture?.catchError((_) {});
    await _eduvidualSync?.catchError((_) {});
    final previous = _activeProfile;
    if (previous != null && previous.id != id) {
      unawaited(_client.logout());
    }
    _resetProfileState();
    final profile = match.first.copyWith(lastUsedAt: now);
    _activeProfile = profile;
    _isAddingProfile = false;
    _draftSchool = null;
    _client = profile.isDemo ? DemoUntisClient(clock: _clock) : _clientFactory();

    if (_persist) {
      await _replaceProfile(profile);
      await _cache.saveLastProfileId(profile.id);
      await _loadCachedSnapshots();
      _gradeBook = await _cache.loadGradeBook(_scope);
      await planner.load(_scope, persist: true);
      await eduvidual.load(_scope);
    }

    if (profile.isDemo) {
      _gradeBook = DemoGradeBook.sample(now);
      await planner.load(_scope, persist: false, seed: PlannerStore.demoSample(now));
      await eduvidual.load(_scope, persist: false);
      _phase = AppPhase.ready;
      notifyListeners();
      await refreshAll(); // logs the demo in
      return;
    }

    final creds = await _cache.loadCredentials(profile.id);
    // QR logins keep a secret instead of a password.
    if (creds == null || (creds.password.isEmpty && !creds.usesSecret)) {
      // E.g. web reload without stored password: ask again, prefilled.
      _phase = AppPhase.needsLogin;
      notifyListeners();
      return;
    }

    // Offline first: show cached data right away. refreshAll logs in; and
    // Eduvidual syncs even when WebUntis is unreachable.
    _phase = AppPhase.ready;
    notifyListeners();
    await refreshAll();
  }

  /// Opens the profile picker from inside the app.
  void showProfilePicker() {
    _phase = AppPhase.choosingProfile;
    notifyListeners();
  }

  /// Leaves the picker without switching (only with an active profile).
  void cancelProfilePicker() {
    if (_activeProfile == null) return;
    _phase = _session != null || _lastSyncedAt != null
        ? AppPhase.ready
        : AppPhase.needsLogin;
    notifyListeners();
  }

  /// Starts the "add another school" flow on top of the current profile.
  void beginAddProfile() {
    _isAddingProfile = true;
    _draftSchool = null;
    _error = null;
    if (_phase == AppPhase.choosingProfile) _phase = AppPhase.onboarding;
    notifyListeners();
  }

  void cancelAddProfile() {
    _isAddingProfile = false;
    _draftSchool = null;
    if (_phase == AppPhase.onboarding && _profiles.isNotEmpty) {
      _phase = _activeProfile != null ? AppPhase.ready : AppPhase.choosingProfile;
    }
    notifyListeners();
  }

  /// Remembers the school picked in the search step.
  void selectDraftSchool(SchoolSearchResult? school) {
    _draftSchool = school;
    _error = null;
    notifyListeners();
  }

  /// Logs in with new or re-entered credentials. Creates a profile when no
  /// profile for this school + user exists yet.
  Future<bool> login({
    required String server,
    required String school,
    required String username,
    required String password,
    String schoolDisplayName = '',
    String schoolAddress = '',
    String corsProxyUrl = '',
    String otpSecret = '',
  }) async {
    final trimmedServer = _normalizeServer(server);
    final trimmedSchool = school.trim();
    final trimmedUser = username.trim();
    final proxy =
        corsProxyUrl.trim().isNotEmpty ? corsProxyUrl.trim() : _settings.corsProxyUrl;

    _error = null;
    if (!await _cache.secretStoreAvailable()) {
      _error = const AppError(AppErrorKind.keychain, 'No Secret Service (keyring) available');
      notifyListeners();
      return false;
    }
    _begin();
    try {
      final client = _clientFactory();
      final secret = otpSecret.trim();
      final session = secret.isNotEmpty
          ? await client.loginWithSecret(
              server: trimmedServer,
              school: trimmedSchool,
              username: trimmedUser,
              secret: secret,
              corsProxyUrl: proxy,
            )
          : await client.login(
              server: trimmedServer,
              school: trimmedSchool,
              username: trimmedUser,
              password: password,
              corsProxyUrl: proxy,
            );

      final existing = _profiles.where(
        (p) =>
            !p.isDemo &&
            p.server.toLowerCase() == trimmedServer.toLowerCase() &&
            p.schoolLoginName.toLowerCase() == trimmedSchool.toLowerCase() &&
            p.username.toLowerCase() == trimmedUser.toLowerCase(),
      );
      final previous = _activeProfile;
      final SchoolProfile profile;
      if (existing.isNotEmpty) {
        profile = existing.first.copyWith(
          schoolDisplayName: schoolDisplayName.isNotEmpty
              ? schoolDisplayName
              : existing.first.schoolDisplayName,
          schoolAddress: schoolAddress.isNotEmpty
              ? schoolAddress
              : existing.first.schoolAddress,
          lastUsedAt: now,
        );
      } else {
        profile = SchoolProfile(
          id: 'p${now.microsecondsSinceEpoch}',
          server: trimmedServer,
          schoolLoginName: trimmedSchool,
          username: trimmedUser,
          schoolDisplayName: schoolDisplayName,
          schoolAddress: schoolAddress,
          colorIndex: _nextColorIndex(),
          lastUsedAt: now,
        );
      }

      final switching = previous?.id != profile.id;
      if (switching) {
        // As in activateProfile: the old profile's running sync would save its
        // data under the new one, or stand in for the new one's first sync.
        await _syncFuture?.catchError((_) {});
        await _eduvidualSync?.catchError((_) {});
        if (previous != null) unawaited(_client.logout());
        _resetProfileState();
      }

      _activeProfile = profile;
      _client = client;
      _session = session;
      _isAddingProfile = false;
      _draftSchool = null;
      // A real login replaces the temporary demo profile.
      _profiles = List<SchoolProfile>.unmodifiable(
        _profiles.where((p) => !p.isDemo),
      );
      await _replaceProfile(profile);
      await _cache.saveLastProfileId(profile.id);
      await _cache.saveCredentials(
        profile.id,
        SavedCredentials(
          server: trimmedServer,
          school: trimmedSchool,
          username: trimmedUser,
          password: secret.isNotEmpty ? '' : password,
          corsProxyUrl: proxy,
          otpSecret: secret,
        ),
      );
      if (switching) {
        await _loadCachedSnapshots();
        _gradeBook = await _cache.loadGradeBook(_scope);
        await planner.load(_scope, persist: true);
        await eduvidual.load(_scope);
      }
      _phase = AppPhase.ready;
      notifyListeners();
      unawaited(refreshAll());
      return true;
    } on UntisAuthException catch (e) {
      _error = AppError(AppErrorKind.auth, e.message);
      return false;
    } on UntisNetworkException catch (e) {
      _error = AppError(AppErrorKind.network, e.message);
      return false;
    } catch (e) {
      _error = AppError(AppErrorKind.server, e.toString());
      return false;
    } finally {
      _end();
    }
  }

  /// Starts a profile with generated offline data (not persisted).
  ///
  /// Only a fixture for tests and store screenshots: the app itself offers
  /// no demo mode.
  @visibleForTesting
  Future<void> startDemo() async {
    final demo = SchoolProfile(
      id: demoProfileId,
      server: 'demo',
      schoolLoginName: 'demo',
      username: 'demo',
      schoolDisplayName: 'Musterschule Grieskirchen',
      schoolAddress: 'Musterstraße 1, 4710 Grieskirchen',
      colorIndex: 3,
      isDemo: true,
    );
    _profiles = List<SchoolProfile>.unmodifiable([
      ..._profiles.where((p) => p.id != demoProfileId),
      demo,
    ]);
    await activateProfile(demoProfileId);
  }

  /// Signs out of the active profile but keeps it (and its grade book).
  Future<void> signOut() async {
    final profile = _activeProfile;
    if (profile == null) return;
    if (profile.isDemo) {
      await removeProfile(profile.id);
      return;
    }
    await _client.logout();
    await _cache.clearCredentials(profile.id);
    _session = null;
    _phase = AppPhase.needsLogin;
    notifyListeners();
  }

  /// Deletes a profile including credentials, cache and grade book.
  Future<void> removeProfile(String id) async {
    final wasActive = _activeProfile?.id == id;
    final removed = _profiles.where((p) => p.id == id);
    if (removed.isEmpty) return;
    if (wasActive) {
      await _client.logout();
      // Before its storage goes: a sync still running for it then saves
      // nothing (no profile, no session, no Eduvidual scope).
      _resetProfileState();
      _activeProfile = null;
    }
    Object? folder;
    if (!removed.first.isDemo) {
      folder = (await _cache.loadSnapshot(id, EduvidualStore.doneKey))?['docsFolder'];
      await _cache.clearCredentials(id);
      await _cache.clearScope(id);
      await MaterialFiles.deleteAll(id);
    }
    _profiles = List<SchoolProfile>.unmodifiable(
      _profiles.where((p) => p.id != id),
    );
    await _cache.saveProfiles(_profiles.where((p) => !p.isDemo).toList());
    if (folder is String) await eduvidual.releaseDocsFolder(folder);

    if (!wasActive) {
      notifyListeners();
      return;
    }
    await _cache.saveLastProfileId(null);
    if (_profiles.isEmpty) {
      _phase = AppPhase.onboarding;
      notifyListeners();
    } else if (_profiles.length == 1) {
      await activateProfile(_profiles.first.id);
    } else {
      _phase = AppPhase.choosingProfile;
      notifyListeners();
    }
  }

  /// Legacy name for [removeProfile] of the active profile.
  Future<void> logout() async {
    final id = _activeProfile?.id;
    if (id != null) await removeProfile(id);
  }

  /// Updates profile fields (overrides, self-authorized flag, ...).
  Future<void> updateProfile(SchoolProfile next) async {
    await _replaceProfile(next);
    if (_activeProfile?.id == next.id) _activeProfile = next;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Sync
  // ---------------------------------------------------------------------------

  /// Re-tries the login with stored credentials (e.g. after being offline).
  Future<void> reconnect() async {
    final profile = _activeProfile;
    if (profile == null) return;
    if (profile.isDemo) {
      await refreshAll();
      return;
    }
    final creds = await _cache.loadCredentials(profile.id);
    if (creds == null) {
      _phase = AppPhase.needsLogin;
      notifyListeners();
      return;
    }
    final ok = await _connect(creds);
    if (ok) await refreshAll();
  }

  Future<bool> _connect(SavedCredentials creds) async {
    _begin();
    try {
      _session = await _client.loginWithCredentials(creds, corsProxyUrl: _settings.corsProxyUrl);
      if (_error?.kind != AppErrorKind.server) _error = null;
      return true;
    } on UntisAuthException catch (e) {
      _session = null;
      _error = AppError(AppErrorKind.auth, e.message);
      _phase = AppPhase.needsLogin;
      return false;
    } on UntisNetworkException catch (e) {
      _error = AppError(AppErrorKind.network, e.message);
      return false;
    } catch (e) {
      _error = AppError(AppErrorKind.network, e.toString());
      return false;
    } finally {
      _end();
    }
  }

  /// Periodic catch-up (desktop): syncs when the last sync is older than
  /// [maxAge]; nothing while a sync runs, in the demo or before login.
  Future<void> refreshIfOlderThan(Duration maxAge) async {
    if (_phase != AppPhase.ready || isDemo || isSyncing) return;
    final last = _lastSyncedAt;
    if (last != null && now.difference(last) < maxAge) return;
    await refreshAll();
  }

  /// Syncs everything. Concurrent calls share one run.
  Future<void> refreshAll() {
    final running = _syncFuture;
    if (running != null) return running;
    // Eduvidual syncs alongside and does not depend on WebUntis being up.
    _eduvidualSync = eduvidual.refresh();
    // Only while the app is open; the background job calls refresh() alone.
    unawaited(_eduvidualSync!.then((_) => eduvidual.foregroundExtras(), onError: (_) {}));
    final future = _refreshAll();
    _syncFuture = future;
    notifyListeners();
    return future.whenComplete(() {
      if (identical(_syncFuture, future)) _syncFuture = null;
      notifyListeners();
    });
  }

  Future<void> _refreshAll() async {
    final profile = _activeProfile;
    if (profile == null) return;
    if (_session == null) {
      if (profile.isDemo) {
        final ok = await _connect(const SavedCredentials(
          server: 'demo',
          school: 'demo',
          username: 'demo',
          password: 'demo',
        ));
        if (!ok) return;
      } else {
        final creds = await _cache.loadCredentials(profile.id);
        if (creds == null) {
          _phase = AppPhase.needsLogin;
          notifyListeners();
          return;
        }
        if (!await _connect(creds)) return;
      }
    }

    _begin();
    try {
      final current = now;
      final today = _dayOf(current);
      final calendarWeek = mondayOf(current);
      final selected = _selectedWeekStart;
      AppError? primaryError;

      await Future.wait([
        _module(AppModules.masterData, () async {
          _masterData = await _client.getMasterData();
        }),
        _module('schoolYear', () async {
          final year = await _client.getCurrentSchoolyear();
          if (year != null) _schoolYear = year;
        }, quiet: true),
        _module(AppModules.timetable, () => _fetchWeek(selected),
            onError: (e) => primaryError ??= e),
        if (formatUntisDate(calendarWeek) != formatUntisDate(selected))
          _module(AppModules.timetable, () => _fetchWeek(calendarWeek),
              onError: (e) => primaryError ??= e),
      ]);

      final yearStart = ScheduleUtils.yearFetchStart(schoolYear, today);

      await Future.wait([
        _module(AppModules.absences, () async {
          _absences = List<UntisAbsence>.unmodifiable(
            await _client.getAbsences(
              yearStart,
              today.add(const Duration(days: 30)),
            ),
          );
        }),
        _module(AppModules.exams, () async {
          _exams = List<UntisExam>.unmodifiable(
            await _client.getExams(
              yearStart,
              today.add(const Duration(days: 150)),
            ),
          );
        }),
        _module(AppModules.homeworks, () async {
          _homeworks = List<UntisHomework>.unmodifiable(
            await _client.getHomeworks(
              today.subtract(const Duration(days: 14)),
              today.add(const Duration(days: 45)),
            ),
          );
        }),
        _module(AppModules.classreg, () async {
          _classRegEvents = List<UntisClassRegEvent>.unmodifiable(
            await _client.getClassRegEvents(
              today.subtract(const Duration(days: 30)),
              today.add(const Duration(days: 7)),
            ),
          );
        }),
        _module(AppModules.messages, () async {
          _messages = _mergeMessages(await _client.getMessages());
        }),
        _module(AppModules.grades, () async {
          _untisGrades = List<UntisGrade>.unmodifiable(
            await _client.getGrades(yearStart, today),
          );
        }, quiet: true),
        if (_holidays.isEmpty || !_holidaysLoadedThisSession)
          _module(AppModules.holidays, () async {
            final fresh = await _client.getHolidays();
            _holidays = List<UntisHoliday>.unmodifiable(fresh);
            _holidaysLoadedThisSession = true;
          }, quiet: true),
        _module(AppModules.news, () async {
          _news = List<UntisNewsItem>.unmodifiable(await _client.getNews(today));
          _newsDate = formatUntisDate(today);
        }, quiet: true),
        if (!_profileEnrichedThisSession) _enrichProfile(),
      ]);

      _error = primaryError;
      if (primaryError == null) _lastSyncedAt = now;
      _session = _client.session ?? _session;

      _updateGradeBookFromSync();
      await _saveSnapshots();
      notifyListeners();

      unawaited(_prefetchAround());

      final callback = onDataSynced;
      if (callback != null) {
        try {
          await _eduvidualSync;
          await callback();
        } catch (_) {
          // Widgets/notifications must never break the sync.
        }
      }
    } finally {
      _end();
    }
  }

  Future<void> _module(
    String key,
    Future<void> Function() action, {
    void Function(AppError error)? onError,
    bool quiet = false,
  }) async {
    try {
      await action();
      _moduleIssues.remove(key);
    } on UntisPermissionException catch (e) {
      if (!quiet) {
        _moduleIssues[key] = ModuleIssue(ModuleIssueKind.forbidden, e.message);
      }
    } on UntisNotAvailableException catch (e) {
      if (!quiet) {
        _moduleIssues[key] = ModuleIssue(ModuleIssueKind.unavailable, e.message);
      }
    } on UntisNetworkException catch (e) {
      if (!quiet) {
        _moduleIssues[key] = ModuleIssue(ModuleIssueKind.offline, e.message);
      }
      onError?.call(AppError(AppErrorKind.network, e.message));
    } on UntisAuthException catch (e) {
      _moduleIssues[key] = ModuleIssue(ModuleIssueKind.failed, e.message);
      onError?.call(AppError(AppErrorKind.auth, e.message));
    } catch (e) {
      if (!quiet) {
        _moduleIssues[key] = ModuleIssue(ModuleIssueKind.failed, e.toString());
      }
      onError?.call(AppError(AppErrorKind.server, e.toString()));
    }
  }

  Future<void> _enrichProfile() async {
    final profile = _activeProfile;
    final session = _session;
    if (profile == null || session == null) return;
    try {
      final details = await ProfileEnricher.load(
        _client,
        session: session,
        masterData: _masterData,
        now: now,
      );
      _profileEnrichedThisSession = true;
      if (details.schoolYear != null && _schoolYear == null) {
        _schoolYear = details.schoolYear;
      }
      final current = _activeProfile;
      if (current == null || current.id != profile.id) return;
      final next = current.copyWith(
        studentDisplayName: details.studentName.isNotEmpty
            ? details.studentName
            : current.studentDisplayName,
        className:
            details.className.isNotEmpty ? details.className : current.className,
        classTeacherAuto: details.classTeacher.isNotEmpty
            ? details.classTeacher
            : current.classTeacherAuto,
        schoolDisplayName: current.schoolDisplayName.isEmpty
            ? details.schoolName
            : current.schoolDisplayName,
      );
      _activeProfile = next;
      await _replaceProfile(next);
    } catch (_) {
      // Best effort.
    }
  }

  /// Counts profile activations: a week fetched for an earlier one (another
  /// profile, or this one before it was reset) is not kept. A new WebUntis
  /// session of the same activation (signed in again) is fine.
  int _activation = 0;

  Future<void> _fetchWeek(DateTime monday) async {
    final session = _session, activation = _activation;
    if (session == null) return;
    final key = formatUntisDate(monday);
    _loadingWeeks.add(key);
    notifyListeners();
    try {
      final lessons = await _client.getTimetable(
        elementId: session.personId,
        elementType: session.personType,
        start: monday,
        end: DateTime(monday.year, monday.month, monday.day + 6),
      );
      if (activation != _activation) return;
      _putWeek(key, lessons);
      final today = formatUntisDate(now);
      if (key == formatUntisDate(mondayOf(now))) {
        _todayLessons = List<UntisLesson>.unmodifiable(
          lessons.where((l) => l.date == today),
        );
        _todayLessonsDate = today;
      }
    } finally {
      _loadingWeeks.remove(key);
    }
  }

  void _putWeek(int key, List<UntisLesson> lessons) {
    _weekCache.remove(key);
    _weekCache[key] = List<UntisLesson>.unmodifiable(lessons);
    _weekFetchedAt[key] = now;
    final pinned = {
      formatUntisDate(mondayOf(now)),
      formatUntisDate(_selectedWeekStart),
    };
    while (_weekCache.length > _maxCachedWeeks) {
      final victim = _weekCache.keys.firstWhere(
        (k) => !pinned.contains(k),
        orElse: () => -1,
      );
      if (victim == -1) break;
      _weekCache.remove(victim);
      _weekFetchedAt.remove(victim);
    }
  }

  /// Shows [monday]'s week (cached immediately) and refreshes it.
  Future<void> loadWeek(DateTime monday, {bool force = false}) async {
    final normalized = mondayOf(monday);
    _selectedWeekStart = normalized;
    notifyListeners();
    final session = _session, activation = _activation;
    if (session == null) return;

    final key = formatUntisDate(normalized);
    final fetchedAt = _weekFetchedAt[key];
    final fresh = fetchedAt != null && now.difference(fetchedAt) < _weekFreshness;
    if (force || !fresh) {
      _begin();
      try {
        await _module(AppModules.timetable, () => _fetchWeek(normalized));
        if (activation == _activation) await _saveWeeks();
      } finally {
        _end();
      }
    }
    unawaited(prefetchWeek(
      DateTime(normalized.year, normalized.month, normalized.day + 7),
    ));
  }

  /// Loads [monday]'s week silently in the background, unless it is younger
  /// than [maxAge]. [save] false leaves storing to the caller.
  Future<void> prefetchWeek(
    DateTime monday, {
    Duration maxAge = _weekFreshness,
    bool save = true,
  }) async {
    final normalized = mondayOf(monday);
    final key = formatUntisDate(normalized);
    final session = _session, activation = _activation;
    if (session == null || _loadingWeeks.contains(key)) return;
    final fetchedAt = _weekFetchedAt[key];
    if (fetchedAt != null && now.difference(fetchedAt) < maxAge) return;
    try {
      await _fetchWeek(normalized);
      if (!save || activation != _activation) return;
      await _saveWeeks();
      notifyListeners();
    } catch (_) {
      // Prefetch is opportunistic.
    }
  }

  /// Keeps about a month offline: the weeks −1 … +4 around the current school
  /// week, plus the one after the selected week.
  /// ponytail: [_weekFetchedAt] is not stored, so a restart refetches them once.
  Future<void> _prefetchAround() async {
    final activation = _activation;
    final week = currentSchoolWeek(now);
    final selected = _selectedWeekStart;
    final mondays = {
      for (final offset in const [-1, 1, 2, 3, 4]) DateTime(week.year, week.month, week.day + 7 * offset),
      DateTime(selected.year, selected.month, selected.day + 7),
    };
    await _runWithConcurrency(
      mondays.toList(),
      2,
      (monday) => prefetchWeek(monday, maxAge: const Duration(hours: 6), save: false),
    );
    if (activation != _activation) return;
    await _saveWeeks();
    notifyListeners();
  }

  /// Jumps to the current school week (next week on weekends).
  Future<void> goToCurrentWeek() => loadWeek(currentSchoolWeek(now));

  /// Fetches the timetable of any [entity] (class, teacher, room, subject).
  Future<List<UntisLesson>> loadFilteredTimetable(
    UntisEntity entity,
    DateTime weekStart,
  ) async {
    if (_session == null) return const [];
    final monday = mondayOf(weekStart);
    try {
      final lessons = await _client.getTimetable(
        elementId: entity.id,
        elementType: entity.type,
        start: monday,
        end: DateTime(monday.year, monday.month, monday.day + 6),
      );
      _moduleIssues.remove(AppModules.filter);
      notifyListeners();
      return List<UntisLesson>.unmodifiable(lessons);
    } on UntisPermissionException catch (e) {
      _moduleIssues[AppModules.filter] =
          ModuleIssue(ModuleIssueKind.forbidden, e.message);
      notifyListeners();
      return const [];
    } on UntisNetworkException catch (e) {
      _moduleIssues[AppModules.filter] =
          ModuleIssue(ModuleIssueKind.offline, e.message);
      notifyListeners();
      return const [];
    }
  }

  /// Loads a school-wide day snapshot across classes or rooms.
  Future<void> loadSchoolDaySnapshot(DateTime date) async {
    if (_session == null) return;

    final day = _dayOf(date);
    // Classes are fewer requests; rooms are the fallback when a school does
    // not let students read class timetables.
    final sources = <(List<UntisEntity>, int)>[
      if (_masterData.klassen.isNotEmpty) (_masterData.klassen, 1),
      if (_masterData.rooms.isNotEmpty) (_masterData.rooms, 4),
    ];

    if (sources.isEmpty) {
      _schoolDayLessons = const [];
      _schoolDayDate = 0;
      notifyListeners();
      return;
    }

    _begin();
    final collected = <String, UntisLesson>{};
    var successCount = 0;
    String? permissionMessage;

    try {
      for (final (entities, fallbackType) in sources) {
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
          } on UntisNetworkException {
            // Skip unreachable entities.
          }
        });
        if (successCount > 0) break;
      }

      if (successCount > 0) {
        _moduleIssues.remove(AppModules.filter);
        final sorted = collected.values.toList(growable: false)
          ..sort((a, b) {
            final startCmp = a.startTime.compareTo(b.startTime);
            if (startCmp != 0) return startCmp;
            final endCmp = a.endTime.compareTo(b.endTime);
            if (endCmp != 0) return endCmp;
            return a.id.compareTo(b.id);
          });
        _schoolDayLessons = List<UntisLesson>.unmodifiable(sorted);
        _schoolDayDate = formatUntisDate(day);
        if (_persist) {
          await _cache.saveSnapshot(_scope, 'school_day_lessons', {
            'date': formatUntisDate(day),
            'items': _schoolDayLessons.map((e) => e.toJson()).toList(),
          });
        }
      } else if (permissionMessage != null) {
        _moduleIssues[AppModules.filter] =
            ModuleIssue(ModuleIssueKind.forbidden, permissionMessage!);
      }
    } finally {
      _end();
    }
  }

  /// Keeps full texts and local read state of messages already opened.
  List<UntisMessage> _mergeMessages(List<UntisMessage> fresh) {
    final previous = {for (final m in _messages) m.id: m};
    return List<UntisMessage>.unmodifiable([
      for (final m in fresh)
        switch (previous[m.id]) {
          final old? when old.fullLoaded => old.copyWith(isRead: m.isRead || old.isRead),
          final old? => m.copyWith(isRead: m.isRead || old.isRead),
          null => m,
        },
    ]);
  }

  /// Loads the full text and attachments of a message. WebUntis marks it as
  /// read on the server; offline it is at least marked read locally.
  Future<void> openMessage(int id) async {
    final current = _messages.where((m) => m.id == id).firstOrNull;
    if (current == null || (current.fullLoaded && current.isRead)) return;
    UntisMessage updated;
    try {
      updated = await _client.getMessageDetail(current);
    } on Exception {
      updated = current.copyWith(isRead: true);
    }
    _messages = List<UntisMessage>.unmodifiable([
      for (final m in _messages) m.id == id ? updated : m,
    ]);
    notifyListeners();
    if (_persist) {
      await _cache.saveSnapshot(_scope, 'messages', _itemsJson(_messages));
    }
  }

  /// The WebUntis web app, e.g. to open attachments the API cannot deliver.
  Uri? webAppUri([String fragment = '']) => _client.webAppUri(fragment);

  /// Submits a self-reported absence and reloads the absence list.
  Future<void> reportAbsence({
    required DateTime start,
    required DateTime end,
    required String reason,
    String note = '',
    bool wholeDay = true,
  }) async {
    try {
      await _client.reportAbsence(
        start: start,
        end: end,
        reason: reason,
        note: note,
        wholeDay: wholeDay,
      );
      _moduleIssues.remove(AppModules.absences);
      final today = _dayOf(now);
      final yearStart = ScheduleUtils.yearFetchStart(schoolYear, today);
      _absences = List<UntisAbsence>.unmodifiable(
        await _client.getAbsences(yearStart, today.add(const Duration(days: 30))),
      );
      if (_persist) {
        await _cache.saveSnapshot(_scope, 'absences', _itemsJson(_absences));
      }
      notifyListeners();
    } on UntisPermissionException catch (e) {
      _moduleIssues[AppModules.absences] =
          ModuleIssue(ModuleIssueKind.forbidden, e.message);
      notifyListeners();
      rethrow;
    }
  }

  /// Checks which optional WebUntis endpoints answer (diagnostics screen).
  Future<Map<String, String>> probeEndpoints() async {
    if (_session == null) return const {};
    _begin();
    try {
      return await _client.probeEndpoints();
    } finally {
      _end();
    }
  }

  /// Topic, homework and attachments of [lesson] from WebUntis. Null when
  /// the school does not offer it (cached per session, also the failure).
  Future<LessonExtraInfo?> lessonExtraInfo(UntisLesson lesson) async {
    final key = NoteKeys.lesson(lesson);
    if (_lessonInfo.containsKey(key)) return _lessonInfo[key];
    if (_session == null) return null;
    try {
      final info = await _client.getLessonExtraInfo(lesson);
      _lessonInfo[key] = info;
      return info;
    } on UntisNetworkException {
      return null; // try again next time
    } catch (_) {
      _lessonInfo[key] = null;
      return null;
    }
  }

  /// Ticks a WebUntis homework off on this device.
  Future<void> setHomeworkDone(UntisHomework homework, bool done) =>
      planner.setHomeworkDone(homework.id, done);

  /// Clears cached timetable data of the active profile (keeps grades).
  Future<void> clearCache() async {
    if (_persist) {
      await _cache.clearDataSnapshots(_scope);
      await eduvidual.deleteDownloads();
      // The offline course contents went too.
      eduvidual.forgetContentsSync();
    }
    _weekCache.clear();
    _weekFetchedAt.clear();
    _todayLessons = const [];
    notifyListeners();
    final joined = isSyncing;
    await refreshAll();
    // A sync that was running already may have done its Eduvidual extras
    // before the clear: once more, for the offline course contents (not
    // awaited: a folder sync they join can take minutes).
    if (joined && _persist) unawaited(eduvidual.foregroundExtras());
  }

  // ---------------------------------------------------------------------------
  // Settings and deep links
  // ---------------------------------------------------------------------------

  Future<void> updateSettings(UserSettings next) async {
    final previous = _settings;
    _settings = next;
    notifyListeners();
    await _cache.saveSettings(next);
    final callback = onSettingsChanged;
    if (callback != null) {
      try {
        await callback(previous, next);
      } catch (_) {
        // Side effects are best effort.
      }
    }
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  /// Queues a deep-link action such as `'quickprint'` or `'report'`.
  void setPendingAction(String? action) {
    if (_pendingAction == action) return;
    _pendingAction = action;
    notifyListeners();
  }

  String? consumePendingAction() {
    final action = _pendingAction;
    _pendingAction = null;
    return action;
  }

  // ---------------------------------------------------------------------------
  // Grade book
  // ---------------------------------------------------------------------------

  Future<void> updateGradeBook(GradeBook next) async {
    _gradeBook = next;
    notifyListeners();
    if (_persist) await _cache.saveGradeBook(_scope, next);
  }

  Future<void> saveGradeEntry(GradeEntry entry) =>
      updateGradeBook(_gradeBook.upsert(entry));

  Future<void> deleteGradeEntry(String id) {
    final entry = _entry(id);
    var book = _gradeBook.remove(id);
    final examId = entry?.examId;
    if (examId != null) {
      book = book.copyWith(
        dismissedExamIds: {...book.dismissedExamIds, examId},
      );
    }
    return updateGradeBook(book);
  }

  /// "How did it go?" answer right after the assessment.
  Future<void> answerEstimate(
    String id, {
    double? grade,
    double? percent,
  }) async {
    final entry = _entry(id);
    if (entry == null) return;
    await saveGradeEntry(entry.copyWith(
      estimateGrade: grade,
      estimatePercent: percent,
      status: entry.hasResult
          ? GradeEntryStatus.done
          : GradeEntryStatus.awaitingResult,
    ));
  }

  /// The real result once it was handed back.
  Future<void> answerResult(
    String id, {
    double? grade,
    double? percent,
  }) async {
    final entry = _entry(id);
    if (entry == null) return;
    await saveGradeEntry(entry.copyWith(
      actualGrade: grade,
      actualPercent: percent,
      status: GradeEntryStatus.done,
    ));
  }

  /// "Not returned yet": ask again after the next lesson of the subject.
  Future<void> markNotReturned(String id) async {
    final entry = _entry(id);
    if (entry == null) return;
    await saveGradeEntry(
      entry.copyWith(lastResultPromptDate: formatUntisDate(now)),
    );
  }

  /// Stops asking about [id] (it stays in the list without a grade).
  Future<void> skipGradeEntry(String id) async {
    final entry = _entry(id);
    if (entry == null) return;
    await saveGradeEntry(entry.copyWith(status: GradeEntryStatus.skipped));
  }

  GradeEntry? _entry(String id) {
    for (final entry in _gradeBook.entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  void _updateGradeBookFromSync() {
    var book = GradeCalculator.syncExams(
      _gradeBook,
      _exams,
      now,
      subjectLongNames: subjectLongNames,
    );
    book = GradeCalculator.applyUntisGrades(
      book,
      [
        ..._untisGrades,
        for (final exam in _exams) ?UntisGrade.fromExam(exam),
      ],
      subjectLongNames: subjectLongNames,
    );
    if (!identical(book, _gradeBook)) {
      _gradeBook = book;
      if (_persist) unawaited(_cache.saveGradeBook(_scope, book));
    }
  }

  // ---------------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------------

  void _begin() {
    _busy++;
    notifyListeners();
  }

  void _end() {
    _busy = math.max(0, _busy - 1);
    notifyListeners();
  }

  int _nextColorIndex() {
    final used = _profiles.map((p) => p.colorIndex).toSet();
    for (var i = 0; i < 8; i++) {
      if (!used.contains(i)) return i;
    }
    return _profiles.length % 8;
  }

  static String _normalizeServer(String server) {
    var s = server.trim();
    s = s.replaceFirst(RegExp(r'^https?://'), '');
    final slash = s.indexOf('/');
    if (slash >= 0) s = s.substring(0, slash);
    return s;
  }

  Future<void> _replaceProfile(SchoolProfile profile) async {
    final list = [
      for (final p in _profiles)
        if (p.id != profile.id) p,
      profile,
    ]..sort((a, b) {
        final au = a.lastUsedAt ?? DateTime(2000);
        final bu = b.lastUsedAt ?? DateTime(2000);
        return bu.compareTo(au);
      });
    _profiles = List<SchoolProfile>.unmodifiable(list);
    await _cache.saveProfiles(_profiles.where((p) => !p.isDemo).toList());
  }

  void _resetProfileState() {
    _activation++;
    _session = null;
    _error = null;
    _moduleIssues.clear();
    _lastSyncedAt = null;
    _masterData = const MasterData();
    _weekCache.clear();
    _weekFetchedAt.clear();
    _loadingWeeks.clear();
    _selectedWeekStart = currentSchoolWeek(now);
    _todayLessons = const [];
    _todayLessonsDate = 0;
    _schoolDayLessons = const [];
    _schoolDayDate = 0;
    _absences = const [];
    _exams = const [];
    _homeworks = const [];
    _classRegEvents = const [];
    _messages = const [];
    _untisGrades = const [];
    _schoolYear = null;
    _gradeBook = const GradeBook();
    _holidays = const [];
    _news = const [];
    _newsDate = 0;
    _lessonInfo.clear();
    planner.reset();
    eduvidual.reset();
    _profileEnrichedThisSession = false;
    _holidaysLoadedThisSession = false;
    _gradePromptsShown = false;
  }

  Future<void> _loadCachedSnapshots() async {
    final scope = _scope;
    Future<Map<String, dynamic>?> load(String key) =>
        _cache.loadSnapshot(scope, key);

    final master = await load('master_data');
    if (master != null) _masterData = MasterData.fromJson(master);

    final weeks = await load('weeks');
    final rawWeeks = weeks?['weeks'];
    if (rawWeeks is Map) {
      for (final entry in rawWeeks.entries) {
        final key = int.tryParse(entry.key.toString());
        final value = entry.value;
        if (key == null || value is! Map) continue;
        _weekCache[key] = _decodeList(
          Map<String, dynamic>.from(value),
          UntisLesson.fromJson,
        );
      }
    }

    final today = await load('today_lessons');
    if (today != null) {
      _todayLessonsDate = (today['date'] as num?)?.toInt() ?? 0;
      _todayLessons = _decodeList(today, UntisLesson.fromJson);
    }

    final schoolDay = await load('school_day_lessons');
    if (schoolDay != null) {
      _schoolDayDate = (schoolDay['date'] as num?)?.toInt() ?? 0;
      _schoolDayLessons = _decodeList(schoolDay, UntisLesson.fromJson);
    }
    final absences = await load('absences');
    if (absences != null) {
      _absences = _decodeList(absences, UntisAbsence.fromJson);
    }
    final exams = await load('exams');
    if (exams != null) _exams = _decodeList(exams, UntisExam.fromJson);
    final homeworks = await load('homeworks');
    if (homeworks != null) {
      _homeworks = _decodeList(homeworks, UntisHomework.fromJson);
    }
    final classreg = await load('classreg');
    if (classreg != null) {
      _classRegEvents = _decodeList(classreg, UntisClassRegEvent.fromJson);
    }
    final messages = await load('messages');
    if (messages != null) {
      _messages = _decodeList(messages, UntisMessage.fromJson);
    }
    final holidays = await load('holidays');
    if (holidays != null) {
      _holidays = _decodeList(holidays, UntisHoliday.fromJson);
    }
    final news = await load('news');
    if (news != null) {
      _newsDate = (news['date'] as num?)?.toInt() ?? 0;
      _news = _decodeList(news, UntisNewsItem.fromJson);
    }

    final meta = await load('meta');
    if (meta != null) {
      final rawSynced = meta['lastSyncedAt']?.toString();
      _lastSyncedAt = rawSynced != null ? DateTime.tryParse(rawSynced) : null;
      final rawYear = meta['schoolYear'];
      if (rawYear is Map) {
        final year = SchoolYear.fromJson(Map<String, dynamic>.from(rawYear));
        if (year.startDate > 0) _schoolYear = year;
      }
    }
  }

  Future<void> _saveWeeks() async {
    if (!_persist) return;
    // Around the school week (on a weekend the coming one, like the prefetch).
    final current = currentSchoolWeek(now);
    // Keep the weeks closest to it; on a tie the coming week wins.
    // (Rounded: DST makes some weeks 167 or 169 hours long.)
    int rank(int key) {
      final weeks = (parseUntisDate(key).difference(current).inHours / (24 * 7)).round();
      return weeks.abs() * 2 + (weeks < 0 ? 1 : 0);
    }

    final kept = (_weekCache.keys.toList()..sort((a, b) => rank(a).compareTo(rank(b)))).take(_persistedWeeks);
    await _cache.saveSnapshot(_scope, 'weeks', {
      'weeks': {
        for (final k in kept) '$k': _itemsJson(_weekCache[k]!),
      },
    });
  }

  Future<void> _saveSnapshots() async {
    if (!_persist) return;
    final scope = _scope;
    await Future.wait([
      _cache.saveSnapshot(scope, 'master_data', _masterData.toJson()),
      _saveWeeks(),
      _cache.saveSnapshot(scope, 'today_lessons', {
        'date': _todayLessonsDate,
        ..._itemsJson(_todayLessons),
      }),
      _cache.saveSnapshot(scope, 'absences', _itemsJson(_absences)),
      _cache.saveSnapshot(scope, 'exams', _itemsJson(_exams)),
      _cache.saveSnapshot(scope, 'homeworks', _itemsJson(_homeworks)),
      _cache.saveSnapshot(scope, 'classreg', _itemsJson(_classRegEvents)),
      _cache.saveSnapshot(scope, 'messages', _itemsJson(_messages)),
      _cache.saveSnapshot(scope, 'holidays', _itemsJson(_holidays)),
      _cache.saveSnapshot(scope, 'news', {'date': _newsDate, ..._itemsJson(_news)}),
      _cache.saveSnapshot(scope, 'meta', {
        'lastSyncedAt': _lastSyncedAt?.toIso8601String(),
        if (_schoolYear != null) 'schoolYear': _schoolYear!.toJson(),
      }),
    ]);
  }

  bool _disposed = false;

  // Background work (prefetch, sync) may still finish after dispose.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    planner.removeListener(notifyListeners);
    planner.dispose();
    eduvidual.removeListener(notifyListeners);
    eduvidual.dispose();
    if (_syncStarted) sync.dispose();
    _client.close();
    super.dispose();
  }
}

Map<String, dynamic> _itemsJson(List<dynamic> items) => {
      'items': items.map((e) => (e as dynamic).toJson()).toList(growable: false),
    };

List<T> _decodeList<T>(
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
