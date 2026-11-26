import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/services/widget_sync_service.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:workmanager/workmanager.dart';

const _bgTaskUniqueName = 'units_timetable_sync_periodic';
const _bgTaskName = 'unitsTimetableSync';
const _notificationChannelId = 'units_timetable_changes';
const _notificationChannelName = 'Stundenplan-Änderungen';
const _notificationChannelDesc =
    'Benachrichtigungen bei Entfall, Vertretung oder Raumänderung.';

/// Top-level Android Workmanager entry point for periodic timetable & widget sync.
@pragma('vm:entry-point')
void unitsBackgroundCallbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      await BackgroundSync._runSyncJob();
      return true;
    } catch (_) {
      return false;
    }
  });
}

/// Manages Android background timetable polling, change notifications, and widget updates.
class BackgroundSync {
  const BackgroundSync._();

  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _workmanagerInitialized = false;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Initializes notifications and Android Workmanager, then schedules or cancels periodic sync.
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

  /// Updates the periodic Android Workmanager schedule (minimum 15 minutes).
  static Future<void> schedule({
    required bool enabled,
    required int intervalMinutes,
  }) async {
    if (!_isAndroid) return;

    if (!enabled) {
      await Workmanager().cancelByUniqueName(_bgTaskUniqueName);
      return;
    }

    final safeMinutes = math.max(15, intervalMinutes);
    await Workmanager().registerPeriodicTask(
      _bgTaskUniqueName,
      _bgTaskName,
      frequency: Duration(minutes: safeMinutes),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  static Future<void> _initNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidInit);
    await _notifications.initialize(settings: settings);
  }

  static Future<void> _runSyncJob() async {
    final cache = LocalCache();
    final creds = await cache.loadCredentials();
    if (creds == null) return;

    final settings = await cache.loadSettings();
    final client = WebUntisClient();
    final effectiveProxy = creds.corsProxyUrl.isNotEmpty
        ? creds.corsProxyUrl
        : settings.corsProxyUrl;

    final session = await client.login(
      server: creds.server,
      school: creds.school,
      username: creds.username,
      password: creds.password,
      corsProxyUrl: effectiveProxy,
    );

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final monday = today.subtract(Duration(days: today.weekday - DateTime.monday));
    final friday = monday.add(const Duration(days: 4));
    final fetchEnd = tomorrow.isAfter(friday) ? tomorrow : friday;
    final todayInt = formatUntisDate(today);
    final tomorrowInt = formatUntisDate(tomorrow);

    final weekLessons = await client.getTimetable(
      elementId: session.personId,
      elementType: session.personType,
      start: monday,
      end: fetchEnd,
    );

    final currentLessons = weekLessons
        .where((lesson) => lesson.date == todayInt || lesson.date == tomorrowInt)
        .toList(growable: false);

    final previousSnapshot =
        await cache.loadSnapshot('bg_lessons') ??
        await cache.loadSnapshot('today_lessons');
    final previousLessons = _decodeLessons(previousSnapshot);

    if (previousLessons.isNotEmpty) {
      final changes = TimetableAnalyzer.diffLessons(
        previousLessons,
        currentLessons,
      );
      if (changes.isNotEmpty) {
        await _notifyChanges(changes);
      }
    }

    final todayLessons = currentLessons
        .where((lesson) => lesson.date == todayInt)
        .toList(growable: false);

    await Future.wait([
      cache.saveSnapshot('bg_lessons', {
        'date': todayInt,
        'items': currentLessons.map((e) => e.toJson()).toList(growable: false),
      }),
      cache.saveSnapshot('today_lessons', {
        'date': todayInt,
        'items': todayLessons.map((e) => e.toJson()).toList(growable: false),
      }),
    ]);

    List<UntisAbsence> absences = const [];
    try {
      absences = await client.getAbsences(
        today.subtract(const Duration(days: 120)),
        today.add(const Duration(days: 30)),
      );
      await cache.saveSnapshot('absences', {
        'items': absences.map((e) => e.toJson()).toList(growable: false),
      });
    } catch (_) {
      final cachedAbs = await cache.loadSnapshot('absences');
      absences = _decodeAbsences(cachedAbs);
    }

    await WidgetSyncService.syncData(
      todayLessons: todayLessons,
      absences: absences,
      weekLessons: weekLessons,
      selectedWeekStart: monday,
      excuseDeadlineDays: settings.excuseDeadlineDays,
      now: now,
    );
  }

  static Future<void> _notifyChanges(List<TimetableChange> changes) async {
    await _initNotifications();

    final title = changes.length == 1
        ? 'Stundenplan-Änderung'
        : '${changes.length} Stundenplan-Änderungen';
    final body = changes.take(3).map((c) => c.summary).join('\n');

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _notificationChannelId,
        _notificationChannelName,
        channelDescription: _notificationChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
      ),
    );

    await _notifications.show(
      id: 1001,
      title: title,
      body: body,
      notificationDetails: details,
      payload: 'units://timetable',
    );
  }

  static List<UntisLesson> _decodeLessons(Map<String, dynamic>? snapshot) {
    if (snapshot == null || snapshot['cleared'] == true) return const [];
    final raw = snapshot['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => UntisLesson.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false);
  }

  static List<UntisAbsence> _decodeAbsences(Map<String, dynamic>? snapshot) {
    if (snapshot == null || snapshot['cleared'] == true) return const [];
    final raw = snapshot['items'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => UntisAbsence.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false);
  }
}
