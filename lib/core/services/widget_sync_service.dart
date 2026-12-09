import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/features/absences/absence_gauge.dart';
import 'package:units/features/timetable/lesson_style.dart';
import 'package:units/features/timetable/week_grid.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// Everything the Android home screen widgets show, computed in Dart so the
/// Kotlin side only renders strings and states.
class WidgetInput {
  const WidgetInput({
    required this.now,
    required this.todayLessons,
    required this.weekMonday,
    required this.weekLessons,
    required this.absences,
    required this.settings,
    this.nextSchoolDay,
    this.examKeys = const {},
    this.exams = const [],
    this.homework = const [],
  });

  final DateTime now;
  final List<UntisLesson> todayLessons;
  final DateTime weekMonday;
  final List<UntisLesson> weekLessons;
  final AbsenceSummary absences;
  final UserSettings settings;

  /// Shown in the day widget when today has no (more) lessons.
  final (DateTime, List<UntisLesson>)? nextSchoolDay;

  /// `yyyymmdd|SUBJECT` keys with an exam (see [TimetableDisplayOptions.keyOf]).
  final Set<String> examKeys;

  /// Upcoming exams and open homework for the agenda widget: date + title.
  final List<(DateTime, String)> exams;
  final List<(DateTime, String)> homework;
}

/// States the Kotlin providers map to colors.
abstract final class HomeWidgetState {
  static const normal = 'normal';
  static const past = 'past';
  static const current = 'current';
  static const cancelled = 'cancelled';
  static const changed = 'changed';
  static const exam = 'exam';
  static const today = 'today';
}

class WidgetSyncService {
  const WidgetSyncService._();

  static const dayRows = 8;
  static const weekSlots = 8;
  static const agendaRows = 3;

  /// Markers in the text templates the Kotlin side fills in at draw time.
  static const subjectMarker = '\u0001';
  static const minutesMarker = 4242;

  static const _timetableProvider = 'TimetableWidgetProvider';
  static const _weeklyTimetableProvider = 'WeeklyTimetableWidgetProvider';
  static const _absenceProvider = 'AbsenceWidgetProvider';
  static const _nowNextProvider = 'NowNextWidgetProvider';
  static const _agendaProvider = 'AgendaWidgetProvider';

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

  /// Language for widgets and notifications (no BuildContext available).
  static AppLocalizations localizationsFor(UserSettings settings) {
    final code = settings.languageCode == 'system'
        ? PlatformDispatcher.instance.locale.languageCode
        : settings.languageCode;
    return lookupAppLocalizations(Locale(code == 'de' ? 'de' : 'en'));
  }

  /// Pushes the active profile's data from [controller] to the widgets.
  static Future<void> syncFromController(AppController controller) {
    if (!_isAndroid || controller.activeProfile == null) return Future.value();
    return push(inputFrom(controller));
  }

  /// What the widgets show, from [controller] (also the Windows tray).
  static WidgetInput inputFrom(AppController controller) {
    final now = controller.now;
    final monday = AppController.currentSchoolWeek(now);
    return WidgetInput(
      now: now,
      todayLessons: controller.todayLessons,
      weekMonday: monday,
      weekLessons: controller.lessonsForWeek(monday),
      absences: controller.absenceSummary,
      settings: controller.settings,
      nextSchoolDay: controller.nextSchoolDay,
      examKeys: {
        for (final e in controller.exams)
          TimetableDisplayOptions.keyOf(e.date, e.subject.toUpperCase()),
      },
      exams: agendaExams(controller.upcomingExams, controller.subjectLongNames),
      homework: withEduvidual(
        agendaHomework(controller.openHomeworks, controller.subjectLongNames),
        controller.eduvidual.dueWithin(14),
      ),
    );
  }

  /// Agenda lines for exams that are still ahead (already filtered and
  /// sorted by the caller or by [upcoming]).
  static List<(DateTime, String)> agendaExams(Iterable<UntisExam> exams, Map<String, String> subjectNames) => [
        for (final e in exams.take(agendaRows))
          (
            parseUntisDate(e.date),
            [
              (subjectNames[e.subject.toUpperCase()] ?? '').ifEmpty(e.subject),
              e.name.isNotEmpty ? e.name : e.examType,
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
      ];

  static List<(DateTime, String)> agendaHomework(Iterable<UntisHomework> homework, Map<String, String> subjectNames) => [
        for (final h in homework.take(agendaRows))
          (
            parseUntisDate(h.dueDate),
            [(subjectNames[h.subject.toUpperCase()] ?? '').ifEmpty(h.subject), h.text]
                .where((s) => s.isNotEmpty)
                .join(': ')
                .replaceAll('\n', ' '),
          ),
      ];

  /// Homework rows plus open Eduvidual deadlines, soonest first.
  static List<(DateTime, String)> withEduvidual(List<(DateTime, String)> homework, Iterable<EduvidualAssignment> open) {
    final rows = [
      ...homework,
      for (final a in open)
        if (a.due != null) (DateTime(a.due!.year, a.due!.month, a.due!.day), 'Eduvidual: ${a.name}'),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return rows.take(agendaRows).toList();
  }

  /// Exams from today on and open homework, for the background job (which
  /// has no controller): same order as the app shows them.
  static (List<UntisExam>, List<UntisHomework>) upcoming({
    required DateTime now,
    required List<UntisExam> exams,
    required List<UntisHomework> homeworks,
    Set<int> homeworkDone = const {},
  }) {
    final today = formatUntisDate(now);
    final upcomingExams = exams.where((e) => e.date >= today).toList()
      ..sort((a, b) {
        final d = a.date.compareTo(b.date);
        return d != 0 ? d : a.startTime.compareTo(b.startTime);
      });
    final open = homeworks
        .where((h) => !h.completed && !homeworkDone.contains(h.id) && h.dueDate >= today)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return (upcomingExams, open);
  }

  static Future<void> push(WidgetInput input) async {
    if (!_isAndroid) return;
    final l10n = localizationsFor(input.settings);
    await initializeDateFormatting(l10n.localeName);
    final data = buildPayload(input, l10n);
    try {
      await Future.wait([
        for (final e in data.entries)
          if (e.value is int)
            HomeWidget.saveWidgetData<int>(e.key, e.value as int)
          else
            HomeWidget.saveWidgetData<String>(e.key, e.value.toString()),
      ]);
      await HomeWidget.updateWidget(androidName: _timetableProvider);
      await HomeWidget.updateWidget(androidName: _weeklyTimetableProvider);
      await HomeWidget.updateWidget(androidName: _absenceProvider);
      await HomeWidget.updateWidget(androidName: _nowNextProvider);
      await HomeWidget.updateWidget(androidName: _agendaProvider);
    } catch (_) {
      // No widget channel (tests, unsupported launchers).
    }
  }

  /// Pure: all widget keys and values. Exposed for tests.
  static Map<String, Object> buildPayload(WidgetInput input, AppLocalizations l10n) {
    final dates = Dates(l10n.localeName);
    final now = input.now;
    final settings = input.settings;
    List<UntisLesson> display(List<UntisLesson> list) => settings.mergeDoubleLessons
        ? TimetableAnalyzer.mergeConsecutiveLessons(list)
        : (List.of(list)..sort((a, b) => a.startDateTime.compareTo(b.startDateTime)));

    final data = <String, Object>{};

    // --- Day widget -------------------------------------------------------
    final today = display(input.todayLessons);
    final status = TimetableAnalyzer.resolveCurrentStatus(today, now);
    var dayLessons = today;
    var dayTitle = dates.medium(now);
    String subtitle;
    if (status.currentLesson != null) {
      subtitle = l10n.widgetNow(
        _subject(status.currentLesson!),
        status.remainingMinutes ?? 0,
      );
    } else if (status.nextLesson != null) {
      subtitle = l10n.widgetNext(_subject(status.nextLesson!), status.minutesUntilNext ?? 0);
    } else {
      final next = input.nextSchoolDay;
      final nextIsLater = next != null && formatUntisDate(next.$1) != formatUntisDate(now);
      subtitle = today.isNotEmpty ? l10n.widgetSchoolOver : l10n.widgetNoLessons;
      if (nextIsLater && next.$2.isNotEmpty) {
        dayLessons = display(next.$2);
        dayTitle = dates.medium(next.$1);
        subtitle = '$subtitle · ${l10n.widgetNextDay(dates.weekdayLong(next.$1))}';
      }
    }
    data['tt_date'] = dayTitle;
    data['tt_subtitle'] = subtitle;
    // Live data: the Kotlin side recomputes states and the subtitle from the
    // start/end epochs whenever it draws, so the widget never goes stale.
    data['tt_is_today'] = identical(dayLessons, today) ? '1' : '0';
    data['tt_dim_past'] = settings.dimPastLessons ? '1' : '0';
    data['tt_tpl_now'] = l10n.widgetNow(subjectMarker, minutesMarker);
    data['tt_tpl_next'] = l10n.widgetNext(subjectMarker, minutesMarker);
    data['tt_tpl_left'] = l10n.widgetMinutesLeft(minutesMarker);
    data['tt_txt_over'] = l10n.widgetSchoolOver;
    data['tt_txt_none'] = l10n.widgetNoLessons;
    data['tt_txt_next_day'] = subtitle;
    data['nn_now'] = l10n.widgetNowLabel;
    data['nn_then'] = l10n.widgetThenLabel;
    data['nn_free'] = l10n.widgetFreeNow;
    // Keep the current lesson visible: drop past rows only when they don't fit.
    var rows = dayLessons;
    if (rows.length > dayRows) {
      final firstRelevant = rows.indexWhere((l) => l.endDateTime.isAfter(now));
      final start = firstRelevant < 0 ? rows.length - dayRows : firstRelevant.clamp(0, rows.length - dayRows);
      rows = rows.sublist(start, start + dayRows);
    }
    for (var i = 0; i < dayRows; i++) {
      final key = 'tt_row_${i + 1}';
      if (i >= rows.length) {
        data[key] = '';
        data['${key}_state'] = HomeWidgetState.normal;
        for (final suffix in const ['start', 'end', 'kind', 'subject', 'room', 'time']) {
          data['${key}_$suffix'] = '';
        }
        continue;
      }
      final lesson = rows[i];
      data[key] = _dayRow(lesson, l10n, input.examKeys);
      data['${key}_state'] = _state(lesson, now, settings.dimPastLessons, input.examKeys);
      data['${key}_start'] = '${lesson.startDateTime.millisecondsSinceEpoch ~/ 1000}';
      data['${key}_end'] = '${lesson.endDateTime.millisecondsSinceEpoch ~/ 1000}';
      data['${key}_kind'] = _kind(lesson, input.examKeys);
      data['${key}_subject'] = _subject(lesson);
      data['${key}_room'] = lesson.isCancelled ? l10n.widgetCancelled : _rooms(lesson);
      data['${key}_time'] = '${formatUntisTime(lesson.startTime)}–${formatUntisTime(lesson.endTime)}';
    }

    // --- Week widget ------------------------------------------------------
    final monday = input.weekMonday;
    final week = display(input.weekLessons);
    final todayIndex = DateTime(now.year, now.month, now.day).difference(monday).inDays;
    data['wk_title'] = l10n.widgetWeekTitle;
    data['wk_range'] = '${l10n.weekLabel(isoWeekNumber(monday))} · ${dates.weekRange(monday)}';
    data['wk_today_index'] = (todayIndex >= 0 && todayIndex < 5) ? todayIndex : -1;
    for (var day = 0; day < 5; day++) {
      final date = DateTime(monday.year, monday.month, monday.day + day);
      final dateInt = formatUntisDate(date);
      data['wk_hdr_$day'] = '${dates.weekdayShort(date)} ${date.day}';
      data['wk_hdr_${day}_state'] = day == todayIndex
          ? HomeWidgetState.today
          : (settings.dimPastLessons && day < todayIndex ? HomeWidgetState.past : HomeWidgetState.normal);
      final lessons = week.where((l) => l.date == dateInt).toList();
      // Parallel lessons (groups) at the same time collapse into one slot.
      final unique = <UntisLesson>[];
      final seen = <String>{};
      for (final lesson in lessons) {
        if (seen.add('${lesson.startTime}|${_subject(lesson)}|${lesson.isCancelled}')) {
          unique.add(lesson);
        }
      }
      for (var slot = 0; slot < weekSlots; slot++) {
        final key = 'wk_d${day}_s$slot';
        if (slot >= unique.length) {
          data[key] = '';
          data['${key}_state'] = HomeWidgetState.normal;
          continue;
        }
        final lesson = unique[slot];
        data[key] = _weekSlot(lesson);
        data['${key}_state'] = _state(lesson, now, settings.dimPastLessons, input.examKeys);
        data['${key}_start'] = '${lesson.startDateTime.millisecondsSinceEpoch ~/ 1000}';
        data['${key}_end'] = '${lesson.endDateTime.millisecondsSinceEpoch ~/ 1000}';
        data['${key}_kind'] = _kind(lesson, input.examKeys);
      }
    }

    // --- Absence widget ---------------------------------------------------
    final summary = input.absences;
    data['abs_title'] = l10n.widgetAbsencesTitle;
    data['abs_hours'] = '${summary.unexcusedHours}';
    data['abs_unit'] = l10n.widgetAbsenceUnit(summary.threshold);
    data['abs_subtitle'] = absenceLevelText(l10n, summary);
    data['abs_color'] = summary.severity.color.toARGB32();
    data['abs_level'] = summary.severity.level.index;
    data['abs_threshold'] = summary.threshold;
    data['abs_button'] = l10n.widgetQuickPrint;
    // --- Agenda widget (exams & homework) ----------------------------------
    data['ag_title'] = l10n.widgetAgendaTitle;
    data['ag_exams_title'] = l10n.widgetAgendaExams;
    data['ag_hw_title'] = l10n.widgetAgendaHomework;
    data['ag_exams_empty'] = l10n.widgetAgendaNoExams;
    data['ag_hw_empty'] = l10n.widgetAgendaNoHomework;
    String agendaLine((DateTime, String) item) {
      final (date, title) = item;
      final days = DateTime(date.year, date.month, date.day)
          .difference(DateTime(now.year, now.month, now.day))
          .inDays;
      final when = switch (days) {
        0 => l10n.commonToday,
        1 => l10n.commonTomorrow,
        _ => '${dates.weekdayShort(date)} ${date.day}.${date.month}.',
      };
      return '$when · $title';
    }
    for (var i = 0; i < agendaRows; i++) {
      data['ag_exam_${i + 1}'] = i < input.exams.length ? agendaLine(input.exams[i]) : '';
      data['ag_hw_${i + 1}'] = i < input.homework.length ? agendaLine(input.homework[i]) : '';
    }

    // Legacy keys (older widget layouts still installed until re-added).
    data['abs_open_count'] = '${summary.unexcusedHours}';
    data['abs_open_subtitle'] = absenceLevelText(l10n, summary);
    return data;
  }

  static String _state(
    UntisLesson lesson,
    DateTime now,
    bool dimPast,
    Set<String> examKeys,
  ) {
    final kind = lessonKindOf(lesson);
    if (kind == LessonKind.cancelled) {
      return dimPast && lesson.endDateTime.isBefore(now) ? HomeWidgetState.past : HomeWidgetState.cancelled;
    }
    final timing = lessonTimingOf(lesson, now);
    if (timing == LessonTiming.current) return HomeWidgetState.current;
    if (timing == LessonTiming.past && dimPast) return HomeWidgetState.past;
    if (kind == LessonKind.exam ||
        examKeys.contains(TimetableDisplayOptions.keyOf(lesson.date, lesson.subjectKey))) {
      return HomeWidgetState.exam;
    }
    if (kind == LessonKind.substitution || kind == LessonKind.roomChange) {
      return HomeWidgetState.changed;
    }
    return HomeWidgetState.normal;
  }

  /// The lesson's own kind, independent of the time (the Kotlin side adds
  /// past/current at draw time).
  static String _kind(UntisLesson lesson, Set<String> examKeys) {
    final kind = lessonKindOf(lesson);
    if (kind == LessonKind.cancelled) return HomeWidgetState.cancelled;
    if (kind == LessonKind.exam ||
        examKeys.contains(TimetableDisplayOptions.keyOf(lesson.date, lesson.subjectKey))) {
      return HomeWidgetState.exam;
    }
    if (kind == LessonKind.substitution || kind == LessonKind.roomChange) {
      return HomeWidgetState.changed;
    }
    return HomeWidgetState.normal;
  }

  static String _dayRow(UntisLesson lesson, AppLocalizations l10n, Set<String> examKeys) {
    final time = '${formatUntisTime(lesson.startTime)}–${formatUntisTime(lesson.endTime)}';
    final subject = _subject(lesson);
    final room = _rooms(lesson);
    final kind = lessonKindOf(lesson);
    final parts = <String>[subject];
    if (kind == LessonKind.cancelled) {
      parts.add(l10n.widgetCancelled);
    } else {
      if (room.isNotEmpty) parts.add(room);
      if (kind == LessonKind.exam ||
          examKeys.contains(TimetableDisplayOptions.keyOf(lesson.date, lesson.subjectKey))) {
        parts.add(l10n.widgetExam);
      } else if (kind == LessonKind.substitution) {
        parts.add(l10n.widgetSubstitution);
      }
    }
    return '$time  ${parts.join(' · ')}';
  }

  static String _weekSlot(UntisLesson lesson) {
    final subject = _subject(lesson);
    if (lesson.isCancelled) return '× $subject';
    final room = _rooms(lesson);
    return room.isNotEmpty ? '$subject\n$room' : subject;
  }

  static String _rooms(UntisLesson lesson) => lesson.rooms
      .map((r) => r.name.isNotEmpty ? r.name : r.longName)
      .where((s) => s.isNotEmpty)
      .join(',');

  static String _subject(UntisLesson lesson) {
    final label = lesson.subjectLabel;
    if (label.isNotEmpty) return label;
    final text = lesson.lessonText ?? '';
    return text.isNotEmpty ? text : '–';
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
