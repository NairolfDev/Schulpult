import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/services/calendar_sync.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/state/app_controller.dart';

/// Schulpult's own calendar on the device (Android CalendarContract, iOS
/// EventKit, see CalendarBridge.kt / AppDelegate.swift).
// ponytail: foreground only (after each sync in the app); the background
// isolate has no access to the activity's channel. Add a real plugin if
// updates while the app is closed are needed.
class DeviceCalendar {
  const DeviceCalendar._();

  static const _channel = MethodChannel('schulpult/calendar');
  static const _calendarName = 'Schulpult';
  static const _calendarKey = 'calendar_sync_id';
  static String _stateKey(String profileId) => 'calendar_sync_state_$profileId';

  static bool get isSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static Future<bool> requestAccess() async =>
      isSupported && (await _channel.invokeMethod<bool>('requestAccess') ?? false);

  static Future<void>? _running;

  /// Writes the active profile's data into the calendar. Never throws: the
  /// calendar must not break a WebUntis refresh.
  static Future<void> syncFromController(AppController controller) {
    final profile = controller.activeProfile;
    if (!isSupported || !controller.settings.calendarSync || profile == null) return Future.value();
    return _running ??= _sync(controller, profile.id).whenComplete(() => _running = null);
  }

  static Future<void> _sync(AppController controller, String profileId) async {
    try {
      if (await _channel.invokeMethod<bool>('hasAccess') != true) return;
      final prefs = await SharedPreferences.getInstance();
      final calendarId = await _channel.invokeMethod<String>(
        'ensureCalendar',
        {'name': _calendarName, 'id': prefs.getString(_calendarKey)},
      );
      if (calendarId == null) return;
      if (prefs.getString(_calendarKey) != calendarId) {
        // A new calendar: what we tracked lived in the old one.
        await prefs.setString(_calendarKey, calendarId);
        await prefs.remove(_stateKey(profileId));
      }

      final raw = prefs.getString(_stateKey(profileId));
      final tracked = <String, TrackedEvent>{
        if (raw != null)
          for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map<String, dynamic>).entries)
            key: TrackedEvent.fromJson(key, (value as Map).cast<String, dynamic>()),
      };

      final de = controller.settings.languageCode == 'de' ||
          (controller.settings.languageCode == 'system' && PlatformDispatcher.instance.locale.languageCode == 'de');
      final now = controller.now;
      final next = await syncCalendar(
        desired: desiredFrom(controller, de: de),
        tracked: tracked,
        now: now,
        de: de,
        lessonDays: {for (final l in controller.knownLessons) l.date},
        upsert: (event, id) => _channel.invokeMethod<String>('upsert', {
          ...event.toJson(),
          'calendarId': calendarId,
          'id': id,
        }),
      );
      await prefs.setString(_stateKey(profileId), jsonEncode({for (final e in next.entries) e.key: e.value.toJson()}));
    } catch (e) {
      debugPrint('Calendar sync failed: $e');
    }
  }

  /// The entries the active profile should have. Independent of display
  /// settings and of ticking things off in the app: either would otherwise
  /// make entries vanish and turn into "Abgesagt: …".
  @visibleForTesting
  static List<CalendarEvent> desiredFrom(AppController controller, {required bool de}) => desiredCalendarEvents(
        now: controller.now,
        de: de,
        lessons: TimetableAnalyzer.mergeConsecutiveLessons(controller.knownLessons),
        exams: controller.exams,
        homework: controller.homeworks,
        assignments: controller.eduvidual.assignments,
        subjectNames: controller.subjectLongNames,
        eduvidualSite: controller.eduvidual.siteUrl,
      );

  /// Turning the sync off removes Schulpult's calendar with all its events.
  static Future<void> remove() async {
    if (!isSupported) return;
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_calendarKey);
    try {
      if (id != null && await _channel.invokeMethod<bool>('hasAccess') == true) {
        await _channel.invokeMethod<void>('deleteCalendar', {'id': id});
      }
    } catch (e) {
      debugPrint('Removing the calendar failed: $e');
    }
    await prefs.remove(_calendarKey);
    for (final key in prefs.getKeys().where((k) => k.startsWith('calendar_sync_state_'))) {
      await prefs.remove(key);
    }
  }
}
