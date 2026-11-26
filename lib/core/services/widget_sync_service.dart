import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/state/app_controller.dart';

/// Synchronizes timetable and absence summaries to native Android Home Screen Widgets.
class WidgetSyncService {
  const WidgetSyncService._();

  static const _timetableProvider = 'TimetableWidgetProvider';
  static const _weeklyTimetableProvider = 'WeeklyTimetableWidgetProvider';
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
      weekLessons: controller.weekLessons,
      selectedWeekStart: controller.selectedWeekStart,
      excuseDeadlineDays: controller.settings.excuseDeadlineDays,
    );
  }

  /// Pushes raw [todayLessons], [weekLessons], and [absences] summaries to Android Home Screen Widgets.
  static Future<void> syncData({
    required List<UntisLesson> todayLessons,
    required List<UntisAbsence> absences,
    List<UntisLesson> weekLessons = const [],
    DateTime? selectedWeekStart,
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
    final absOpenSubtitle = _buildAbsenceSubtitle(openAbsences);

    final dayOnly = DateTime(currentNow.year, currentNow.month, currentNow.day);
    final monday = selectedWeekStart != null
        ? AppController.mondayOf(selectedWeekStart)
        : AppController.mondayOf(dayOnly);
    final friday = monday.add(const Duration(days: 4));
    final wkRange = '${_formatDdMm(monday)} – ${_formatDdMm(friday)}';
    final dayDiff = dayOnly.difference(monday).inDays;
    final wkTodayIndex = (dayDiff >= 0 && dayDiff < 5) ? dayDiff : -1;

    final sourceWeekLessons = weekLessons.isNotEmpty ? weekLessons : todayLessons;
    final weeklySlots = _buildWeeklySlots(sourceWeekLessons, monday);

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
        HomeWidget.saveWidgetData<String>('abs_open_subtitle', absOpenSubtitle),
      ]);
      await HomeWidget.updateWidget(androidName: _absenceProvider);

      final weeklyFutures = <Future<bool?>>[
        HomeWidget.saveWidgetData<String>('wk_range', wkRange),
        HomeWidget.saveWidgetData<int>('wk_today_index', wkTodayIndex),
      ];
      for (var day = 0; day < 5; day++) {
        for (var slot = 0; slot < 6; slot++) {
          weeklyFutures.add(
            HomeWidget.saveWidgetData<String>(
              'wk_d${day}_s$slot',
              weeklySlots[day][slot],
            ),
          );
        }
      }
      await Future.wait(weeklyFutures);
      await HomeWidget.updateWidget(androidName: _weeklyTimetableProvider);
    } catch (_) {
      // Ignore widget sync errors on devices/tests without the widget channel.
    }
  }

  static String _formatShortGermanDate(DateTime date) {
    const weekdays = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
    final wd = weekdays[(date.weekday - 1).clamp(0, 6)];
    return '$wd, ${_formatDdMm(date)}';
  }

  static String _formatDdMm(DateTime date) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    return '$dd.$mm.';
  }

  static String _buildAbsenceSubtitle(List<UntisAbsence> openAbsences) {
    if (openAbsences.isEmpty) {
      return 'Keine offenen Abwesenheiten';
    }
    var totalHours = 0;
    for (final absence in openAbsences) {
      final minutes =
          parseUntisTime(absence.endTime) - parseUntisTime(absence.startTime);
      totalHours += (minutes / 50).round().clamp(1, 14);
    }
    return 'offen · $totalHours Std.';
  }

  static List<List<String>> _buildWeeklySlots(
    List<UntisLesson> weekLessons,
    DateTime monday,
  ) {
    return List<List<String>>.generate(5, (dayIndex) {
      final targetDate = formatUntisDate(monday.add(Duration(days: dayIndex)));
      final dayLessons = weekLessons
          .where((lesson) => lesson.date == targetDate)
          .toList()
        ..sort((a, b) {
          final s = a.startTime.compareTo(b.startTime);
          if (s != 0) return s;
          final e = a.endTime.compareTo(b.endTime);
          if (e != 0) return e;
          return a.id.compareTo(b.id);
        });

      final unique = <UntisLesson>[];
      final seenKeys = <String>{};
      for (final lesson in dayLessons) {
        final key =
            '${lesson.startTime}|${lesson.endTime}|${_lessonSubject(lesson)}|${lesson.code ?? ''}';
        if (seenKeys.add(key)) {
          unique.add(lesson);
        }
      }

      final selected = unique.take(6).toList(growable: false);
      return List<String>.generate(6, (slotIndex) {
        if (slotIndex >= selected.length) return '';
        return _formatWeeklySlot(selected[slotIndex]);
      });
    });
  }

  static String _formatWeeklySlot(UntisLesson lesson) {
    final subj = _lessonSubject(lesson);
    final room = lesson.rooms
        .map((r) => r.name.isNotEmpty ? r.name : r.longName)
        .where((s) => s.isNotEmpty)
        .join(',');

    if (lesson.isCancelled) {
      return '× $subj';
    }
    if (lesson.isIrregular) {
      return room.isNotEmpty ? '↕ $subj $room' : '↕ $subj';
    }
    return room.isNotEmpty ? '$subj\n$room' : subj;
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
}
