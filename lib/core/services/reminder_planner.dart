import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/l10n/l10n.dart';

/// What a reminder is about; also selects its notification channel.
enum ReminderKind { briefing, nextLesson, exam, homework, todo, excuse, live }

/// One local notification to schedule.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.kind,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
    this.until,
  });

  /// Stable per item, so rescheduling replaces instead of duplicating.
  final int id;
  final ReminderKind kind;
  final DateTime at;
  final String title;
  final String body;

  /// `units://` link opened on tap.
  final String payload;

  /// Live lesson: end of the lesson (countdown target, auto-dismiss).
  final DateTime? until;

  @override
  String toString() => '$kind@$at $title';
}

/// Everything the planner looks at.
class ReminderInput {
  const ReminderInput({
    required this.now,
    required this.settings,
    this.lessons = const [],
    this.exams = const [],
    this.homeworks = const [],
    this.homeworkDone = const {},
    this.todos = const [],
    this.absences = const [],
    this.subjectNames = const {},
    this.eduvidual = const [],
    this.includeLive = false,
  });

  final DateTime now;
  final UserSettings settings;

  /// Raw lessons of the coming days (today included).
  final List<UntisLesson> lessons;
  final List<UntisExam> exams;
  final List<UntisHomework> homeworks;
  final Set<int> homeworkDone;
  final List<TodoItem> todos;
  final List<UntisAbsence> absences;
  final Map<String, String> subjectNames;

  /// Open Eduvidual assignments with a deadline (done ones filtered out).
  final List<EduvidualAssignment> eduvidual;

  /// Live lesson notifications (Android only).
  final bool includeLive;
}

/// Pure: turns timetable, planner and settings into the reminders to
/// schedule. The scheduler replaces all earlier reminders with this list.
abstract final class ReminderPlanner {
  /// Reminder ids live in [idBase, idBase + 10 000 000).
  static const idBase = 10000000;

  /// iOS keeps at most 64 pending notifications; stay below.
  static const maxReminders = 60;

  /// Days ahead for timetable based reminders.
  static const horizonDays = 8;

  static bool isReminderId(int id) => id >= idBase && id < idBase + 10000000;

  static int idFor(ReminderKind kind, String key) => idBase + kind.index * 1000000 + _fnv(key) % 1000000;

  /// FNV-1a: stable across runs (String.hashCode is not).
  static int _fnv(String text) {
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  static DateTime _at(DateTime day, int minutes) =>
      DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static List<PlannedReminder> plan(ReminderInput input, AppLocalizations l10n) {
    final s = input.settings;
    final now = input.now;
    final today = _dayOnly(now);
    final horizon = today.add(const Duration(days: horizonDays));
    final dates = Dates(l10n.localeName);
    final result = <PlannedReminder>[];

    String subject(String code) {
      final long = input.subjectNames[code.toUpperCase()] ?? '';
      return long.isNotEmpty ? long : code;
    }

    String lessonSubject(UntisLesson l) {
      final code = l.subjectLabel;
      if (code.isEmpty) return l.lessonText?.isNotEmpty == true ? l.lessonText! : '–';
      return subject(code);
    }

    String rooms(UntisLesson l) => l.rooms.map((r) => r.name).where((n) => n.isNotEmpty).join(', ');

    void add(ReminderKind kind, String key, DateTime at, String title, String body, String payload, {DateTime? until}) {
      if (!at.isAfter(now)) return;
      result.add(PlannedReminder(
        id: idFor(kind, key),
        kind: kind,
        at: at,
        title: title,
        body: body,
        payload: payload,
        until: until,
      ));
    }

    // Lessons per day, merged like the timetable shows them.
    final byDay = <int, List<UntisLesson>>{};
    for (final lesson in input.lessons) {
      final day = lesson.day;
      if (day.isBefore(today) || !day.isBefore(horizon)) continue;
      byDay.putIfAbsent(lesson.date, () => []).add(lesson);
    }
    final days = byDay.keys.toList()..sort();
    final mergedByDay = {
      for (final d in days)
        d: TimetableAnalyzer.mergeConsecutiveLessons(byDay[d]!..sort((a, b) => a.startTime.compareTo(b.startTime))),
    };

    final openHomeworks = [
      for (final h in input.homeworks)
        if (!h.completed && !input.homeworkDone.contains(h.id) && h.dueDate >= formatUntisDate(today)) h,
    ];

    // --- Morning briefing ---------------------------------------------------
    if (s.remindBriefing) {
      for (final d in days) {
        final lessons = mergedByDay[d]!;
        final active = lessons.where((l) => !l.isCancelled).toList();
        final cancelled = lessons.length - active.length;
        final day = parseUntisDate(d);
        final parts = <String>[];
        if (active.isNotEmpty) {
          final first = active.first;
          final room = rooms(first);
          parts.add(l10n.reminderBriefingStart(
            [formatUntisTime(first.startTime), lessonSubject(first), if (room.isNotEmpty) room].join(' · '),
          ));
        }
        if (cancelled > 0) parts.add(l10n.reminderBriefingCancelled(cancelled));
        final changed = active.where((l) => l.isIrregular || l.isRoomChanged || l.isTeacherSubstituted).length;
        if (changed > 0) parts.add(l10n.reminderBriefingChanges(changed));
        final due = openHomeworks.where((h) => h.dueDate == d).map((h) => h.subject).toSet();
        if (due.isNotEmpty) parts.add(l10n.reminderBriefingHomework(due.join(', ')));
        final exams = input.exams.where((e) => e.date == d).map((e) => e.subject.isNotEmpty ? e.subject : e.name);
        if (exams.isNotEmpty) parts.add(l10n.reminderBriefingExam(exams.join(', ')));
        final moodle = input.eduvidual.where((a) => a.due != null && _dayOnly(a.due!) == day).map((a) => a.name);
        if (moodle.isNotEmpty) parts.add(l10n.reminderBriefingEduvidual(moodle.join(', ')));
        final todos = input.todos.where((t) => !t.done && t.due != null && _dayOnly(t.due!) == day).length;
        if (todos > 0) parts.add(l10n.reminderBriefingTodos(todos));
        add(
          ReminderKind.briefing,
          'b:$d',
          _at(day, s.remindBriefingMinutes),
          active.isEmpty
              ? l10n.reminderBriefingAllCancelled(dates.weekdayLong(day))
              : l10n.reminderBriefingTitle(dates.weekdayLong(day), active.length),
          parts.join(' · '),
          'units://timetable',
        );
      }
    }

    // --- Next lesson / live lesson --------------------------------------------
    if (s.remindNextLesson || (s.liveLesson && input.includeLive)) {
      final soon = today.add(const Duration(days: 2));
      for (final d in days) {
        final day = parseUntisDate(d);
        if (!day.isBefore(soon)) break;
        final active = mergedByDay[d]!.where((l) => !l.isCancelled).toList();
        for (var i = 0; i < active.length; i++) {
          final lesson = active[i];
          final room = rooms(lesson);
          final key = '$d:${lesson.startTime}';
          if (s.remindNextLesson) {
            add(
              ReminderKind.nextLesson,
              key,
              lesson.startDateTime.subtract(Duration(minutes: s.remindNextLessonLead)),
              l10n.reminderNextTitle(lessonSubject(lesson), s.remindNextLessonLead),
              [
                if (room.isNotEmpty) l10n.shareRoom(room),
                lesson.teachers.map((t) => t.longName.isNotEmpty ? t.longName : t.name).where((n) => n.isNotEmpty).join(', '),
                if (lesson.substText?.isNotEmpty == true) lesson.substText!,
              ].where((p) => p.isNotEmpty).join(' · '),
              'units://timetable',
            );
          }
          if (s.liveLesson && input.includeLive && lesson.endDateTime.isAfter(now)) {
            final next = i + 1 < active.length ? active[i + 1] : null;
            final nextRoom = next == null ? '' : rooms(next);
            final startsAt = lesson.startDateTime;
            add(
              ReminderKind.live,
              key,
              // A lesson already running starts its countdown right away.
              startsAt.isAfter(now) ? startsAt : now.add(const Duration(seconds: 5)),
              [lessonSubject(lesson), if (room.isNotEmpty) room].join(' · '),
              [
                l10n.reminderLiveUntil(formatUntisTime(lesson.endTime)),
                if (next != null)
                  l10n.reminderLiveNext(
                    [lessonSubject(next), if (nextRoom.isNotEmpty) nextRoom].join(' · '),
                  ),
              ].join(' · '),
              'units://timetable',
              until: lesson.endDateTime,
            );
          }
        }
      }
    }

    // --- Exams ------------------------------------------------------------------
    if (s.remindExams) {
      for (final exam in input.exams) {
        final day = parseUntisDate(exam.date);
        if (day.isBefore(today)) continue;
        final name = exam.subject.isNotEmpty ? subject(exam.subject) : exam.name;
        final days = s.remindExamDays;
        add(
          ReminderKind.exam,
          'e:${exam.id}:${exam.date}',
          _at(day.subtract(Duration(days: days)), s.remindEveningMinutes),
          days == 1 ? l10n.reminderExamTomorrow(name) : l10n.reminderExamInDays(name, days),
          [
            if (exam.name.isNotEmpty && exam.name != name) exam.name,
            if (exam.examType.isNotEmpty) exam.examType,
            dates.medium(day),
            if (exam.startTime > 0) formatUntisTime(exam.startTime),
            if (exam.rooms.isNotEmpty) l10n.shareRoom(exam.rooms.join(', ')),
          ].join(' · '),
          'units://planner/exams',
        );
      }
    }

    // --- Homework (one reminder per due day) ----------------------------------
    if (s.remindHomework) {
      final byDue = <int, List<UntisHomework>>{};
      for (final h in openHomeworks) {
        byDue.putIfAbsent(h.dueDate, () => []).add(h);
      }
      for (final entry in byDue.entries) {
        final due = parseUntisDate(entry.key);
        final list = entry.value;
        add(
          ReminderKind.homework,
          'h:${entry.key}',
          _at(due.subtract(const Duration(days: 1)), s.remindEveningMinutes),
          l10n.reminderHomeworkTitle(list.map((h) => subject(h.subject)).toSet().join(', ')),
          list.map((h) => h.text.isNotEmpty ? '${h.subject}: ${h.text}' : h.subject).join('\n'),
          'units://planner/homework',
        );
      }
    }

    // --- Eduvidual deadlines: the evening before and 2 hours before -------------
    if (s.remindHomework) {
      final limit = today.add(const Duration(days: 30));
      for (final a in input.eduvidual) {
        final due = a.due;
        if (due == null || !due.isAfter(now) || due.isAfter(limit)) continue;
        final body = [a.courseName, l10n.eduvidualDueAt('${dates.medium(due)} ${dates.time(due)}')]
            .where((p) => p.isNotEmpty)
            .join(' · ');
        final evening = _at(DateTime(due.year, due.month, due.day - 1), s.remindEveningMinutes); // calendar day: DST-safe
        final key = '${a.key}:${due.millisecondsSinceEpoch ~/ 60000}';
        add(ReminderKind.homework, 'm:$key', evening, l10n.reminderEduvidualTitle(a.name), body, 'units://planner/eduvidual');
        final soon = due.subtract(const Duration(hours: 2));
        if (soon.isAfter(evening)) {
          add(ReminderKind.homework, 'n:$key', soon, l10n.reminderEduvidualSoonTitle(a.name), body, 'units://planner/eduvidual');
        }
      }
    }

    // --- Personal tasks -----------------------------------------------------------
    if (s.remindTodos) {
      final limit = today.add(const Duration(days: 30));
      for (final todo in input.todos) {
        final at = todo.remindAt;
        if (todo.done || at == null || at.isAfter(limit)) continue;
        add(
          ReminderKind.todo,
          't:${todo.id}',
          at,
          todo.title,
          [
            if (todo.subject.isNotEmpty) subject(todo.subject),
            if (todo.due != null) '${l10n.todoDue}: ${dates.medium(todo.due!)}',
            if (todo.checklist.isNotEmpty)
              '${todo.checklist.where((c) => c.done).length}/${todo.checklist.length}',
          ].join(' · '),
          'units://planner/mine',
        );
      }
    }

    // --- Excuse deadlines (one reminder per deadline day) ---------------------------
    if (s.remindExcuse) {
      final byDeadline = <DateTime, List<UntisAbsence>>{};
      for (final absence in input.absences) {
        if (absence.isExcused) continue;
        final deadline = _dayOnly(TimetableAnalyzer.computeAbsenceDeadline(
          absence,
          defaultDays: s.excuseDeadlineDays,
        ));
        if (deadline.isBefore(today)) continue;
        byDeadline.putIfAbsent(deadline, () => []).add(absence);
      }
      for (final entry in byDeadline.entries) {
        final list = entry.value;
        add(
          ReminderKind.excuse,
          'x:${formatUntisDate(entry.key)}',
          _at(entry.key.subtract(const Duration(days: 1)), s.remindEveningMinutes),
          l10n.reminderExcuseTitle(list.length),
          list.map((a) => dates.medium(parseUntisDate(a.startDate))).toSet().join(', '),
          'units://absences',
        );
      }
    }

    result.sort((a, b) => a.at.compareTo(b.at));
    // Keep explicit to-do reminders even when the list is long.
    if (result.length <= maxReminders) return result;
    final todos = result.where((r) => r.kind == ReminderKind.todo).take(maxReminders ~/ 2).toList();
    final rest = result.where((r) => r.kind != ReminderKind.todo).take(maxReminders - todos.length);
    return [...todos, ...rest]..sort((a, b) => a.at.compareTo(b.at));
  }
}
