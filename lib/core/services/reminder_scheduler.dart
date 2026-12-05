import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import 'package:units/core/services/notification_service.dart';
import 'package:units/core/services/reminder_planner.dart';
import 'package:units/l10n/l10n.dart';

/// Hands planned reminders to the OS: replaces all earlier reminders with
/// the new plan. Inexact alarms only (no exact-alarm permission needed).
abstract final class ReminderScheduler {
  static bool _timezoneReady = false;
  static String? _lastSignature;
  static final List<Timer> _timers = [];

  /// Identity of a plan; equal plans are not scheduled twice.
  static String signature(List<PlannedReminder> reminders) =>
      reminders.map((r) => '${r.id}|${r.at.millisecondsSinceEpoch}|${r.title}|${r.body}').join('\n');

  /// Returns the number of scheduled reminders.
  static Future<int> apply(List<PlannedReminder> reminders, AppLocalizations l10n) async {
    if (!NotificationService.isSupported) return 0;
    final signature = ReminderScheduler.signature(reminders);
    if (signature == _lastSignature) return reminders.length;
    if (!await NotificationService.init()) return 0;
    final plugin = NotificationService.plugin;

    if (!NotificationService.canSchedule) {
      _scheduleTimers(reminders, l10n);
      _lastSignature = signature;
      return reminders.length;
    }

    await _ensureTimezone();
    final keep = {for (final r in reminders) r.id};
    try {
      for (final pending in await plugin.pendingNotificationRequests()) {
        if (ReminderPlanner.isReminderId(pending.id) && !keep.contains(pending.id)) {
          await plugin.cancel(id: pending.id);
        }
      }
    } catch (_) {
      // Not supported everywhere: rescheduling the same ids replaces them.
    }
    var scheduled = 0;
    for (final r in reminders) {
      try {
        await plugin.zonedSchedule(
          id: r.id,
          scheduledDate: tz.TZDateTime.from(r.at, tz.local),
          notificationDetails: details(r, l10n),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: r.title,
          body: r.body,
          payload: r.payload,
        );
        scheduled++;
      } catch (_) {
        // One bad entry must not stop the rest.
      }
    }
    _lastSignature = signature;
    return scheduled;
  }

  /// Shows a reminder right away (settings: "send test reminder").
  static Future<void> showNow(PlannedReminder reminder, AppLocalizations l10n) async {
    if (!await NotificationService.init()) return;
    await NotificationService.plugin.show(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      notificationDetails: details(reminder, l10n),
      payload: reminder.payload,
    );
  }

  static Future<void> _ensureTimezone() async {
    if (_timezoneReady) return;
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // TZDateTime.from keeps the instant, so UTC still fires on time.
    }
    _timezoneReady = true;
  }

  static void _scheduleTimers(List<PlannedReminder> reminders, AppLocalizations l10n) {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
    final now = DateTime.now();
    for (final r in reminders) {
      final wait = r.at.difference(now);
      if (wait.isNegative || wait > const Duration(hours: 24)) continue;
      _timers.add(Timer(wait, () => unawaited(showNow(r, l10n))));
    }
  }

  static NotificationDetails details(PlannedReminder r, AppLocalizations l10n) {
    final (channel, name) = switch (r.kind) {
      ReminderKind.briefing => ('units_briefing', l10n.reminderChannelBriefing),
      ReminderKind.nextLesson => ('units_lessons', l10n.reminderChannelLessons),
      ReminderKind.live => ('units_live', l10n.reminderChannelLive),
      ReminderKind.excuse => ('units_excuse', l10n.reminderChannelExcuse),
      _ => ('units_planner', l10n.reminderChannelPlanner),
    };
    final live = r.kind == ReminderKind.live && r.until != null;
    final android = live
        ? AndroidNotificationDetails(
            channel,
            name,
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            silent: true,
            playSound: false,
            enableVibration: false,
            showWhen: true,
            when: r.until!.millisecondsSinceEpoch,
            usesChronometer: true,
            chronometerCountDown: true,
            timeoutAfter: r.until!.difference(r.at).inMilliseconds.clamp(60000, 6 * 3600000),
            category: AndroidNotificationCategory.status,
          )
        : AndroidNotificationDetails(
            channel,
            name,
            importance: r.kind == ReminderKind.nextLesson ? Importance.high : Importance.defaultImportance,
            priority: r.kind == ReminderKind.nextLesson ? Priority.high : Priority.defaultPriority,
            category: AndroidNotificationCategory.reminder,
            styleInformation: BigTextStyleInformation(r.body),
          );
    final darwin = DarwinNotificationDetails(threadIdentifier: r.kind.name);
    return NotificationDetails(android: android, iOS: darwin, macOS: darwin);
  }
}
