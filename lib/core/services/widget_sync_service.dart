import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/state/app_controller.dart';

/// Synchronizes timetable and absence summaries to native Android Home Screen Widgets.
class WidgetSyncService {
  const WidgetSyncService._();

  static const _timetableProvider = 'TimetableWidgetProvider';
  static const _absenceProvider = 'AbsenceWidgetProvider';

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Stream of URIs delivered when the user taps an Android Home Screen Widget.
  static Stream<Uri?> get widgetClickStream {
    if (!_isAndroid) return const Stream.empty();
    return HomeWidget.widgetClicked;
  }

  /// Returns the URI if the app was cold-launched from an Android Home Screen Widget.
  static Future<Uri?> initiallyLaunchedFromHomeWidget() async {
    if (!_isAndroid) return null;
    try {
      return await HomeWidget.initiallyLaunchedFromHomeWidget();
    } catch (_) {
      return null;
    }
  }

  /// Pushes the latest timetable and absence snapshot from [controller] to Android widgets.
  static Future<void> syncFromController(AppController controller) {
    return syncData(
      todayLessons: controller.todayLessons,
      absences: controller.absences,
      excuseDeadlineDays: controller.settings.excuseDeadlineDays,
    );
  }

  /// Pushes raw [todayLessons] and [absences] summaries to Android Home Screen Widgets.
  static Future<void> syncData({
    required List<UntisLesson> todayLessons,
    required List<UntisAbsence> absences,
    int excuseDeadlineDays = 7,
    DateTime? now,
  }) async {
    if (!_isAndroid) return;

    final currentNow = now ?? DateTime.now();
    final ttDate = _formatShortGermanDate(currentNow);
    final status = TimetableAnalyzer.resolveCurrentStatus(todayLessons, currentNow);
    final ttSubtitle = _buildTimetableSubtitle(status);
    final rows = _buildTimetableRows(todayLessons, currentNow);

    final openAbsences = absences.where((a) => !a.isExcused).toList(growable: false);
    final excusedCount = absences.length - openAbsences.length;
    final absDeadline = _buildAbsenceDeadline(
      openAbsences,
      excuseDeadlineDays: excuseDeadlineDays,
      now: currentNow,
    );

    try {
      await Future.wait([
        HomeWidget.saveWidgetData<String>('tt_date', ttDate),
        HomeWidget.saveWidgetData<String>('tt_subtitle', ttSubtitle),
        HomeWidget.saveWidgetData<String>('tt_row_1', rows[0]),
        HomeWidget.saveWidgetData<String>('tt_row_2', rows[1]),
        HomeWidget.saveWidgetData<String>('tt_row_3', rows[2]),
      ]);
      await HomeWidget.updateWidget(androidName: _timetableProvider);

      await Future.wait([
        HomeWidget.saveWidgetData<String>('abs_open_count', '${openAbsences.length}'),
        HomeWidget.saveWidgetData<String>('abs_excused_count', '$excusedCount'),
        HomeWidget.saveWidgetData<String>('abs_deadline', absDeadline),
      ]);
      await HomeWidget.updateWidget(androidName: _absenceProvider);
    } catch (_) {
      // Ignore widget sync errors on devices/tests without the widget channel.
    }
  }

  static String _formatShortGermanDate(DateTime date) {
    const weekdays = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
    final wd = weekdays[(date.weekday - 1).clamp(0, 6)];
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    return '$wd, $dd.$mm.';
  }

  static String _buildTimetableSubtitle(CurrentLessonStatus status) {
    if (status.currentLesson != null) {
      final subj = _lessonSubject(status.currentLesson!);
      final rem = status.remainingMinutes;
      return rem != null ? 'Jetzt: $subj · noch $rem Min' : 'Jetzt: $subj';
    }
    if (status.nextLesson != null) {
      final subj = _lessonSubject(status.nextLesson!);
      final until = status.minutesUntilNext;
      return until != null ? 'Nächste: $subj in $until Min' : 'Nächste: $subj';
    }
    if (status.isSchoolOver) {
      return 'Unterricht beendet';
    }
    return 'Keine Stunden heute';
  }

  static List<String> _buildTimetableRows(
    List<UntisLesson> todayLessons,
    DateTime now,
  ) {
    if (todayLessons.isEmpty) {
      return const ['Heute kein Unterricht eingetragen', '', ''];
    }

    final sorted = List<UntisLesson>.from(todayLessons)
      ..sort((a, b) {
        final s = a.startTime.compareTo(b.startTime);
        if (s != 0) return s;
        return a.endTime.compareTo(b.endTime);
      });

    final nowMin = now.hour * 60 + now.minute;
    final upcoming = sorted
        .where((l) => parseUntisTime(l.endTime) > nowMin)
        .toList(growable: false);
    final selected = (upcoming.isNotEmpty ? upcoming : sorted).take(3).toList();

    return List<String>.generate(3, (index) {
      if (index >= selected.length) return '';
      return _formatLessonRow(selected[index]);
    });
  }

  static String _formatLessonRow(UntisLesson lesson) {
    final time = formatUntisTime(lesson.startTime);
    final subject = _lessonSubject(lesson);
    final room = lesson.rooms
        .map((r) => r.name.isNotEmpty ? r.name : r.longName)
        .where((s) => s.isNotEmpty)
        .join(',');

    if (lesson.isCancelled) {
      return '$time  $subject · Entfällt';
    }
    if (lesson.isIrregular) {
      return room.isNotEmpty
          ? '$time  $subject · $room (Vertretung)'
          : '$time  $subject · Vertretung';
    }
    return room.isNotEmpty ? '$time  $subject · $room' : '$time  $subject';
  }

  static String _lessonSubject(UntisLesson lesson) {
    if (lesson.subjects.isNotEmpty) {
      return lesson.subjects
          .map((s) => s.name.isNotEmpty ? s.name : s.longName)
          .where((s) => s.isNotEmpty)
          .join('/');
    }
    if (lesson.lessonText != null && lesson.lessonText!.isNotEmpty) {
      return lesson.lessonText!;
    }
    return 'Stunde';
  }

  static String _buildAbsenceDeadline(
    List<UntisAbsence> openAbsences, {
    required int excuseDeadlineDays,
    required DateTime now,
  }) {
    if (openAbsences.isEmpty) {
      return 'Alle entschuldigt';
    }
    DateTime? earliest;
    for (final absence in openAbsences) {
      final deadline = TimetableAnalyzer.computeAbsenceDeadline(
        absence,
        defaultDays: excuseDeadlineDays,
      );
      if (earliest == null || deadline.isBefore(earliest)) {
        earliest = deadline;
      }
    }
    if (earliest == null) return 'Offene Fristen prüfen';

    final today = DateTime(now.year, now.month, now.day);
    final deadlineDay = DateTime(earliest.year, earliest.month, earliest.day);
    final dd = deadlineDay.day.toString().padLeft(2, '0');
    final mm = deadlineDay.month.toString().padLeft(2, '0');
    if (deadlineDay.isBefore(today)) {
      return 'Frist abgelaufen ($dd.$mm.)';
    }
    if (deadlineDay == today) {
      return 'Frist heute ($dd.$mm.)';
    }
    return 'Nächste Frist: $dd.$mm.';
  }
}
