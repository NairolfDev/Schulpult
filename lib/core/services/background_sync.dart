import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/services/widget_sync_service.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/features/timetable/week_grid.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:workmanager/workmanager.dart';

const _bgTaskUniqueName = 'units_timetable_sync_periodic';
const _bgTaskName = 'unitsTimetableSync';
const _notificationChannelId = 'units_timetable_changes';

/// Top-level Android Workmanager entry point for periodic timetable & widget sync.
@pragma('vm:entry-point')
void unitsBackgroundCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await BackgroundSync.runSyncJob();
      return true;
    } catch (_) {
      return false;
    }
  });
}

/// A change worth a notification, already localized.
class ChangeNotice {
  const ChangeNotice(this.kind, this.text);

  /// `cancelled`, `substitution`, `room` or `exam`.
  final String kind;
  final String text;
}

/// Android background polling, change notifications and widget updates for
/// the most recently used profile.
class BackgroundSync {
  const BackgroundSync._();

  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _workmanagerInitialized = false;
  static bool _notificationsInitialized = false;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Initializes notifications and Workmanager, then schedules or cancels the job.
  static Future<void> initialize({
    required bool enabled,
    required int intervalMinutes,
  }) async {
    if (!_isAndroid) return;
    await _initNotifications();
    if (!_workmanagerInitialized) {
      await Workmanager().initialize(unitsBackgroundCallbackDispatcher);
      _workmanagerInitialized = true;
    }
    await schedule(enabled: enabled, intervalMinutes: intervalMinutes);
  }

  /// Applies changed settings immediately (no app restart needed).
  static Future<void> configure({
    required bool enabled,
    required int intervalMinutes,
  }) async {
    if (!_isAndroid) return;
    try {
      await initialize(enabled: enabled, intervalMinutes: intervalMinutes);
    } catch (_) {
      // Plugin not available (tests).
    }
  }

  /// Asks for the Android 13+ notification permission. Returns whether
  /// notifications may be shown.
  static Future<bool> requestNotificationPermission() async {
    if (!_isAndroid) return false;
    try {
      await _initNotifications();
      final android = _notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Updates the periodic schedule (Android minimum: 15 minutes).
  static Future<void> schedule({
    required bool enabled,
    required int intervalMinutes,
  }) async {
    if (!_isAndroid) return;
    if (!enabled) {
      await Workmanager().cancelByUniqueName(_bgTaskUniqueName);
      return;
    }
    await Workmanager().registerPeriodicTask(
      _bgTaskUniqueName,
      _bgTaskName,
      frequency: Duration(minutes: math.max(15, intervalMinutes)),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  static Future<void> _initNotifications() async {
    if (_notificationsInitialized) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _notifications.initialize(settings: settings);
    _notificationsInitialized = true;
  }

  /// One background run: log in with the last used profile, diff the
  /// timetable, notify, refresh caches and widgets.
  static Future<void> runSyncJob({LocalCache? cache, DateTime? clock}) async {
    final store = cache ?? LocalCache();
    final settings = await store.loadSettings();
    final profiles = await store.loadProfiles();
    final lastId = await store.loadLastProfileId();
    final profile = profiles.where((p) => p.id == lastId).firstOrNull ??
        (profiles.length == 1 ? profiles.first : null);
    if (profile == null || profile.isDemo) return;
    final creds = await store.loadCredentials(profile.id);
    if (creds == null) return;

    final l10n = WidgetSyncService.localizationsFor(settings);
    await initializeDateFormatting(l10n.localeName);
    final scope = profile.id;
    final client = WebUntisClient();
    try {
      final session = await client.login(
        server: creds.server,
        school: creds.school,
        username: creds.username,
        password: creds.password,
        corsProxyUrl: creds.corsProxyUrl.isNotEmpty ? creds.corsProxyUrl : settings.corsProxyUrl,
      );

      final now = clock ?? DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final monday = AppController.currentSchoolWeek(now);
      final weekEnd = monday.add(const Duration(days: 6));
      final start = today.isBefore(monday) ? today : monday;
      final lessons = await client.getTimetable(
        elementId: session.personId,
        elementType: session.personType,
        start: start,
        end: weekEnd,
      );

      // --- Change notifications -------------------------------------------
      final previous = _decode(await store.loadSnapshot(scope, 'bg_lessons'), UntisLesson.fromJson);
      final notices = <ChangeNotice>[];
      if (previous.isNotEmpty) {
        final covered = previous.map((l) => l.date).toSet();
        final comparable = lessons
            .where((l) => covered.contains(l.date) && !l.endDateTime.isBefore(now))
            .toList();
        notices.addAll(describeChanges(
          TimetableAnalyzer.diffLessons(previous, comparable),
          settings,
          l10n,
        ));
      }

      List<UntisExam> exams = const [];
      try {
        exams = await client.getExams(today, today.add(const Duration(days: 150)));
        final known = _decode(await store.loadSnapshot(scope, 'exams'), UntisExam.fromJson);
        if (settings.notifyNewExams && known.isNotEmpty) {
          final knownIds = known.map((e) => e.id).toSet();
          final dates = Dates(l10n.localeName);
          for (final exam in exams) {
            if (exam.id != 0 && !knownIds.contains(exam.id)) {
              notices.add(ChangeNotice(
                'exam',
                l10n.notifyNewExam(
                  exam.subject.isNotEmpty ? exam.subject : exam.name,
                  dates.medium(parseUntisDate(exam.date)),
                ),
              ));
            }
          }
        }
        await store.saveSnapshot(scope, 'exams', _items(exams));
      } catch (_) {
        exams = _decode(await store.loadSnapshot(scope, 'exams'), UntisExam.fromJson);
      }

      if (notices.isNotEmpty) {
        await _notify(notices, l10n, profiles.length > 1 ? profile : null);
      }

      // --- Cache updates the app reads at start ---------------------------
      final todayInt = formatUntisDate(today);
      final todayLessons = lessons.where((l) => l.date == todayInt).toList();
      final weekLessons = lessons.where((l) => !parseUntisDate(l.date).isBefore(monday)).toList();
      await store.saveSnapshot(scope, 'bg_lessons', _items(lessons));
      await store.saveSnapshot(scope, 'today_lessons', {'date': todayInt, ..._items(todayLessons)});
      final weeksSnapshot = await store.loadSnapshot(scope, 'weeks');
      final weeks = Map<String, dynamic>.from(weeksSnapshot?['weeks'] as Map? ?? const {});
      weeks['${formatUntisDate(monday)}'] = _items(weekLessons);
      await store.saveSnapshot(scope, 'weeks', {'weeks': weeks});

      final masterSnapshot = await store.loadSnapshot(scope, 'master_data');
      final master = masterSnapshot != null ? MasterData.fromJson(masterSnapshot) : const MasterData();
      final meta = await store.loadSnapshot(scope, 'meta');
      final rawYear = meta?['schoolYear'];
      var year = rawYear is Map ? SchoolYear.fromJson(Map<String, dynamic>.from(rawYear)) : null;
      if (year == null || year.startDate == 0) year = SchoolYear.fallbackFor(now);

      List<UntisAbsence> absences;
      try {
        final yearStart = year.start.isAfter(today) ? today.subtract(const Duration(days: 120)) : year.start;
        absences = await client.getAbsences(yearStart, today.add(const Duration(days: 30)));
        await store.saveSnapshot(scope, 'absences', _items(absences));
      } catch (_) {
        absences = _decode(await store.loadSnapshot(scope, 'absences'), UntisAbsence.fromJson);
      }

      final next = _nextSchoolDay(weekLessons, now);
      await WidgetSyncService.push(WidgetInput(
        now: now,
        todayLessons: todayLessons,
        weekMonday: monday,
        weekLessons: weekLessons,
        absences: AbsenceStats.summarize(
          absences: absences,
          timegrid: master.timegrid,
          schoolYear: year,
          threshold: settings.absenceThresholdHours,
        ),
        settings: settings,
        nextSchoolDay: next,
        examKeys: {
          for (final e in exams) TimetableDisplayOptions.keyOf(e.date, e.subject.toUpperCase()),
        },
      ));
    } finally {
      client.close();
    }
  }

  /// Localized notification lines for [changes], filtered by the user's toggles.
  static List<ChangeNotice> describeChanges(
    List<TimetableChange> changes,
    UserSettings settings,
    AppLocalizations l10n,
  ) {
    final dates = Dates(l10n.localeName);
    final result = <ChangeNotice>[];
    for (final change in changes) {
      final lesson = change.lesson;
      final subject = lesson.subjectLabel.isNotEmpty ? lesson.subjectLabel : '–';
      final day = dates.weekdayShort(lesson.day);
      final time = formatUntisTime(lesson.startTime);
      switch (change.type) {
        case TimetableChangeType.cancelled:
          if (settings.notifyCancellations) {
            result.add(ChangeNotice('cancelled', l10n.notifyCancelled(subject, day, time)));
          }
        case TimetableChangeType.substituted:
          if (settings.notifySubstitutions) {
            result.add(ChangeNotice('substitution', l10n.notifySubstitution(subject, day, time)));
          }
        case TimetableChangeType.roomChanged:
          if (settings.notifyRoomChanges) {
            final room = lesson.rooms.map((r) => r.name).where((n) => n.isNotEmpty).join(', ');
            result.add(ChangeNotice('room', l10n.notifyRoomChange(subject, room, day, time)));
          }
      }
    }
    return result;
  }

  static Future<void> _notify(
    List<ChangeNotice> notices,
    AppLocalizations l10n,
    SchoolProfile? profile,
  ) async {
    await _initNotifications();
    final lines = notices.take(5).map((n) => n.text).toList();
    if (notices.length > 5) lines.add(l10n.notifyMore(notices.length - 5));
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _notificationChannelId,
        l10n.notifyChannelName,
        channelDescription: l10n.notifyChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        subText: profile?.schoolLabel,
        styleInformation: InboxStyleInformation(lines),
      ),
    );
    await _notifications.show(
      id: 1001,
      title: l10n.notifyTitle(notices.length),
      body: lines.first,
      notificationDetails: details,
      payload: 'units://timetable',
    );
  }

  static (DateTime, List<UntisLesson>)? _nextSchoolDay(List<UntisLesson> lessons, DateTime now) {
    final today = formatUntisDate(now);
    final byDate = <int, List<UntisLesson>>{};
    for (final l in lessons) {
      if (l.date > today) byDate.putIfAbsent(l.date, () => []).add(l);
    }
    final dates = byDate.keys.toList()..sort();
    for (final d in dates) {
      if (byDate[d]!.any((l) => !l.isCancelled)) return (parseUntisDate(d), byDate[d]!);
    }
    return null;
  }

  static Map<String, Object> _items(List<dynamic> list) => {
        'items': [for (final item in list) item.toJson()],
      };

  static List<T> _decode<T>(
    Map<String, dynamic>? snapshot,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final raw = snapshot?['items'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => fromJson(Map<String, dynamic>.from(e))).toList();
  }
}
