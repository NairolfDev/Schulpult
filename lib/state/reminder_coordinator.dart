import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/notification_service.dart';
import 'package:units/core/services/reminder_planner.dart';
import 'package:units/core/services/reminder_scheduler.dart';
import 'package:units/core/services/widget_sync_service.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

typedef ReminderApply = Future<int> Function(List<PlannedReminder> reminders, AppLocalizations l10n);

/// Keeps the scheduled reminders in step with the app's data: after syncs,
/// planner edits and settings changes (debounced).
class ReminderCoordinator {
  ReminderCoordinator(this.controller, {ReminderApply? apply, this.debounce = const Duration(seconds: 2)})
      : _apply = apply ?? ReminderScheduler.apply;

  final AppController controller;
  final Duration debounce;
  final ReminderApply _apply;
  Timer? _timer;
  int _scheduled = 0;

  /// Reminders handed to the OS by the last run.
  int get scheduledCount => _scheduled;

  static ReminderInput inputFor(AppController controller) {
    final now = controller.now;
    final monday = AppController.mondayOf(now);
    return ReminderInput(
      now: now,
      settings: controller.settings,
      lessons: [
        ...controller.lessonsForWeek(monday),
        ...controller.lessonsForWeek(monday.add(const Duration(days: 7))),
      ],
      exams: controller.exams,
      homeworks: controller.homeworks,
      homeworkDone: controller.planner.data.homeworkDone,
      todos: controller.planner.todos,
      absences: controller.absences,
      subjectNames: controller.subjectLongNames,
      eduvidual: controller.eduvidual.open,
      includeLive: NotificationService.isAndroid,
    );
  }

  /// What would be scheduled now (nothing for the demo or signed out).
  List<PlannedReminder> plan() {
    if (controller.isDemo || controller.phase != AppPhase.ready) return const [];
    return ReminderPlanner.plan(inputFor(controller), WidgetSyncService.localizationsFor(controller.settings));
  }

  void scheduleSoon() {
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(reschedule()));
  }

  Future<int> reschedule() async {
    _timer?.cancel();
    try {
      _scheduled = await _apply(plan(), WidgetSyncService.localizationsFor(controller.settings));
    } catch (e) {
      debugPrint('Reminders not scheduled: $e');
    }
    return _scheduled;
  }

  void dispose() => _timer?.cancel();
}

/// Background variant: builds the input from the cached snapshots.
ReminderInput reminderInputFromCache({
  required DateTime now,
  required UserSettings settings,
  required List<UntisLesson> lessons,
  required List<UntisExam> exams,
  required List<UntisHomework> homeworks,
  required List<UntisAbsence> absences,
  required MasterData master,
  Map<String, dynamic>? plannerJson,
  List<EduvidualAssignment> eduvidual = const [],
}) {
  final planner = plannerJson == null ? null : PlannerData.fromJson(plannerJson);
  return ReminderInput(
    now: now,
    settings: settings,
    lessons: lessons,
    exams: exams,
    homeworks: homeworks,
    homeworkDone: planner?.homeworkDone ?? const {},
    todos: planner?.todos ?? const [],
    absences: absences,
    subjectNames: {
      for (final s in master.subjects)
        if (s.longName.isNotEmpty) s.name.toUpperCase(): s.longName,
    },
    eduvidual: eduvidual,
    includeLive: NotificationService.isAndroid,
  );
}
