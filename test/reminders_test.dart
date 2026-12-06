import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/reminder_planner.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/reminder_coordinator.dart';

import 'support/harness.dart';

const _am = UntisEntity(id: 1, name: 'AM', type: 3);
const _d = UntisEntity(id: 2, name: 'D', type: 3);
const _e = UntisEntity(id: 3, name: 'E', type: 3);
const _room = UntisEntity(id: 7, name: '2.14', type: 4);
const _mayer = UntisEntity(id: 31, name: 'MAY', longName: 'Prof. Mayer', type: 2);

UntisLesson _lesson(int id, int date, int start, int end, UntisEntity subject, {String? code}) => UntisLesson(
      id: id,
      date: date,
      startTime: start,
      endTime: end,
      subjects: [subject],
      teachers: const [_mayer],
      rooms: const [_room],
      code: code,
    );

/// Monday 30 Nov 2026 and Tuesday 1 Dec.
final _lessons = [
  _lesson(1, 20261130, 800, 850, _am),
  _lesson(2, 20261130, 850, 940, _am),
  _lesson(3, 20261130, 955, 1045, _d),
  _lesson(4, 20261130, 1045, 1135, _e, code: 'cancelled'),
  _lesson(5, 20261201, 800, 850, _d),
  // Thursday: outside the two-day window of "next lesson".
  _lesson(6, 20261203, 800, 850, _e),
];

const _allOn = UserSettings(
  remindBriefing: true,
  remindNextLesson: true,
  remindExams: true,
  remindHomework: true,
  remindTodos: true,
  remindExcuse: true,
  liveLesson: true,
);

final _l10n = lookupAppLocalizations(const Locale('de'));

List<PlannedReminder> _plan({
  DateTime? now,
  UserSettings settings = _allOn,
  List<UntisLesson>? lessons,
  List<UntisExam> exams = const [],
  List<UntisHomework> homeworks = const [],
  Set<int> done = const {},
  List<TodoItem> todos = const [],
  List<UntisAbsence> absences = const [],
  List<EduvidualAssignment> eduvidual = const [],
  bool live = true,
}) =>
    ReminderPlanner.plan(
      ReminderInput(
        now: now ?? DateTime(2026, 11, 30, 6),
        settings: settings,
        lessons: lessons ?? _lessons,
        exams: exams,
        homeworks: homeworks,
        homeworkDone: done,
        todos: todos,
        absences: absences,
        subjectNames: const {'AM': 'Angewandte Mathematik'},
        eduvidual: eduvidual,
        includeLive: live,
      ),
      _l10n,
    );

Iterable<PlannedReminder> _of(List<PlannedReminder> list, ReminderKind kind) => list.where((r) => r.kind == kind);

void main() {
  setUpAll(() => initializeDateFormatting('de'));

  group('reminder planner', () {
    test('Eduvidual deadline: evening before, 2 hours before and in the briefing', () {
      final a = EduvidualAssignment(cmid: 1, courseId: 7, courseName: 'Informatik', name: 'Übung 5', due: DateTime(2026, 12, 1, 23, 59));
      final reminders = _plan(eduvidual: [a]);
      final moodle = _of(reminders, ReminderKind.homework).where((r) => r.payload == 'units://planner/eduvidual').toList();
      expect(moodle.map((r) => r.title), ['Morgen fällig: Übung 5', 'In 2 Stunden fällig: Übung 5']);
      expect(moodle.first.at.day, 30);
      expect(moodle.last.at, DateTime(2026, 12, 1, 21, 59));
      expect(moodle.first.body, startsWith('Informatik · fällig'));
      final tuesday = _of(reminders, ReminderKind.briefing).firstWhere((r) => r.at.day == 1);
      expect(tuesday.body, contains('Eduvidual: Übung 5'));
    });

    test('morning briefing per school day with first lesson, cancellations, homework and exams', () {
      final reminders = _plan(
        homeworks: const [UntisHomework(id: 9, date: 20261125, dueDate: 20261130, subject: 'D', text: 'Aufsatz')],
        exams: const [UntisExam(id: 4, name: 'SA', examType: 'Schularbeit', date: 20261130, startTime: 800, endTime: 940, subject: 'AM', teachers: [], rooms: [], text: '')],
      );
      final briefings = _of(reminders, ReminderKind.briefing).toList();
      expect(briefings.map((r) => r.at), [
        DateTime(2026, 11, 30, 6, 45),
        DateTime(2026, 12, 1, 6, 45),
        DateTime(2026, 12, 3, 6, 45),
      ]);
      final monday = briefings.first;
      // Double AM is merged; the cancelled E does not count.
      expect(monday.title, 'Montag: 2 Stunden');
      expect(monday.body, contains('Beginn 08:00 · Angewandte Mathematik · 2.14'));
      expect(monday.body, contains('1 Entfall'));
      expect(monday.body, contains('HÜ fällig: D'));
      expect(monday.body, contains('Prüfung: AM'));
      expect(monday.payload, 'units://timetable');
    });

    test('a briefing time that has passed is skipped', () {
      final reminders = _plan(now: DateTime(2026, 11, 30, 7));
      expect(_of(reminders, ReminderKind.briefing).first.at.day, 1);
    });

    test('next lesson: lead time, room and teacher, only two days, never for cancelled lessons', () {
      final next = _of(_plan(), ReminderKind.nextLesson).toList();
      expect(next.map((r) => r.at), [
        DateTime(2026, 11, 30, 7, 55),
        DateTime(2026, 11, 30, 9, 50),
        DateTime(2026, 12, 1, 7, 55),
      ]);
      expect(next.first.title, 'Angewandte Mathematik in 5 min');
      expect(next.first.body, 'Raum 2.14 · Prof. Mayer');
    });

    test('live lesson counts down to the end and names the next lesson', () {
      final live = _of(_plan(now: DateTime(2026, 11, 30, 8, 20)), ReminderKind.live).toList();
      // The running lesson starts right away.
      expect(live.first.at.isBefore(DateTime(2026, 11, 30, 8, 21)), isTrue);
      expect(live.first.until, DateTime(2026, 11, 30, 9, 40));
      expect(live.first.title, 'Angewandte Mathematik · 2.14');
      expect(live.first.body, 'bis 09:40 · danach D · 2.14');
      expect(_of(_plan(live: false), ReminderKind.live), isEmpty);
    });

    test('exams the evening before or days ahead', () {
      const exam = UntisExam(id: 4, name: 'SA', examType: 'Schularbeit', date: 20261203, startTime: 800, endTime: 940, subject: 'AM', teachers: [], rooms: ['2.14'], text: '');
      final tomorrow = _of(_plan(exams: const [exam]), ReminderKind.exam).single;
      expect(tomorrow.at, DateTime(2026, 12, 2, 18));
      expect(tomorrow.title, 'Morgen Prüfung: Angewandte Mathematik');
      expect(tomorrow.body, contains('Schularbeit'));
      expect(tomorrow.payload, 'units://planner/exams');

      final early = _of(
        _plan(exams: const [exam], settings: _allOn.copyWith(remindExamDays: 3, remindEveningMinutes: 19 * 60 + 30)),
        ReminderKind.exam,
      ).single;
      expect(early.at, DateTime(2026, 11, 30, 19, 30));
      expect(early.title, 'In 3 Tagen Prüfung: Angewandte Mathematik');
    });

    test('homework: one reminder per due day, done items left out', () {
      final reminders = _of(
        _plan(
          homeworks: const [
            UntisHomework(id: 1, date: 20261125, dueDate: 20261202, subject: 'D', text: 'Aufsatz'),
            UntisHomework(id: 2, date: 20261125, dueDate: 20261202, subject: 'E', text: 'Vokabeln'),
            UntisHomework(id: 3, date: 20261125, dueDate: 20261202, subject: 'AM', text: 'Bsp 4', completed: true),
            UntisHomework(id: 4, date: 20261125, dueDate: 20261204, subject: 'AM', text: 'Bsp 5'),
          ],
          done: {4},
        ),
        ReminderKind.homework,
      ).toList();
      expect(reminders, hasLength(1));
      expect(reminders.single.at, DateTime(2026, 12, 1, 18));
      expect(reminders.single.title, 'Morgen fällig: D, E');
      expect(reminders.single.body, 'D: Aufsatz\nE: Vokabeln');
    });

    test('personal tasks at their reminder time', () {
      final created = DateTime(2026, 11, 1);
      final reminders = _of(
        _plan(todos: [
          TodoItem(id: 'a', title: 'Hefte kaufen', createdAt: created, remindAt: DateTime(2026, 11, 30, 16), subject: 'AM'),
          TodoItem(id: 'b', title: 'Erledigt', createdAt: created, remindAt: DateTime(2026, 11, 30, 16), done: true),
          TodoItem(id: 'c', title: 'Vorbei', createdAt: created, remindAt: DateTime(2026, 11, 29, 16)),
          TodoItem(id: 'd', title: 'Weit weg', createdAt: created, remindAt: DateTime(2027, 3, 1, 16)),
        ]),
        ReminderKind.todo,
      ).toList();
      expect(reminders.single.title, 'Hefte kaufen');
      expect(reminders.single.body, 'Angewandte Mathematik');
      expect(reminders.single.payload, 'units://planner/mine');
    });

    test('excuse deadlines: server deadline or default days, excused ones skipped', () {
      final reminders = _of(
        _plan(absences: [
          const UntisAbsence(id: 1, startDate: 20261127, endDate: 20261127, startTime: 800, endTime: 1200, reason: '', text: '', isExcused: false, excuseStatus: ''),
          UntisAbsence(id: 2, startDate: 20261126, endDate: 20261126, startTime: 800, endTime: 1200, reason: '', text: '', isExcused: false, excuseStatus: '', deadline: DateTime(2026, 12, 4)),
          const UntisAbsence(id: 3, startDate: 20261127, endDate: 20261127, startTime: 800, endTime: 1200, reason: '', text: '', isExcused: true, excuseStatus: ''),
        ]),
        ReminderKind.excuse,
      ).toList();
      // 27 Nov + 7 days = 4 Dec, same as the server deadline: one reminder.
      expect(reminders.single.at, DateTime(2026, 12, 3, 18));
      expect(reminders.single.title, '2 Entschuldigungen bis morgen abgeben');
      expect(reminders.single.payload, 'units://absences');
    });

    test('ids are stable, unique and in the reminder range; nothing when all is off', () {
      final a = _plan(now: DateTime(2026, 11, 30, 5));
      final b = _plan(now: DateTime(2026, 11, 30, 5));
      expect(a.map((r) => r.id), b.map((r) => r.id));
      expect(a.map((r) => r.id).toSet(), hasLength(a.length));
      expect(a.every((r) => ReminderPlanner.isReminderId(r.id)), isTrue);
      expect(ReminderPlanner.isReminderId(1001), isFalse);
      expect(_plan(settings: const UserSettings(
        remindExams: false,
        remindHomework: false,
        remindTodos: false,
        remindExcuse: false,
      )), isEmpty);
    });

    test('caps the list but keeps personal task reminders', () {
      final created = DateTime(2026, 11, 1);
      final reminders = _plan(
        lessons: [
          for (var day = 0; day < 7; day++)
            for (var h = 0; h < 10; h++)
              _lesson(day * 100 + h, 20261130 + (day < 1 ? 0 : day) + (day >= 1 ? 70 : 0), 800 + h * 100, 845 + h * 100, h.isEven ? _am : _d),
        ],
        todos: [
          for (var i = 0; i < 5; i++)
            TodoItem(id: 't$i', title: 'Aufgabe $i', createdAt: created, remindAt: DateTime(2026, 12, 20, 9)),
        ],
      );
      expect(reminders.length, lessThanOrEqualTo(ReminderPlanner.maxReminders));
      expect(_of(reminders, ReminderKind.todo), hasLength(5));
    });
  });

  group('reminder settings', () {
    test('round-trip and clamp', () {
      final settings = _allOn.copyWith(remindBriefingMinutes: 420, remindNextLessonLead: 10, remindExamDays: 3);
      final restored = UserSettings.fromJson(jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>);
      expect(restored.remindBriefing, isTrue);
      expect(restored.remindBriefingMinutes, 420);
      expect(restored.remindNextLessonLead, 10);
      expect(restored.remindExamDays, 3);
      expect(restored.liveLesson, isTrue);
      expect(restored.anyReminder, isTrue);
      final clamped = UserSettings.fromJson(const {'remindExamDays': 99, 'remindBriefingMinutes': -5});
      expect(clamped.remindExamDays, 7);
      expect(clamped.remindBriefingMinutes, 0);
      // Defaults: helpful reminders on, chatty ones off.
      const defaults = UserSettings();
      expect(defaults.remindExams && defaults.remindHomework && defaults.remindTodos, isTrue);
      expect(defaults.remindBriefing || defaults.remindNextLesson || defaults.liveLesson, isFalse);
    });
  });

  group('reminder coordinator', () {
    test('plans nothing for the demo profile, but the data is there', () async {
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);
      final applied = <List<PlannedReminder>>[];
      final coordinator = ReminderCoordinator(controller, apply: (list, _) async {
        applied.add(list);
        return list.length;
      });
      addTearDown(coordinator.dispose);
      expect(await coordinator.reschedule(), 0);
      expect(applied.single, isEmpty);

      final input = ReminderCoordinator.inputFor(controller);
      expect(input.lessons, isNotEmpty);
      final all = ReminderPlanner.plan(
        ReminderInput(
          now: input.now,
          settings: _allOn,
          lessons: input.lessons,
          exams: input.exams,
          homeworks: input.homeworks,
          homeworkDone: input.homeworkDone,
          todos: input.todos,
          absences: input.absences,
          subjectNames: input.subjectNames,
        ),
        _l10n,
      );
      expect(_of(all, ReminderKind.briefing), isNotEmpty);
      expect(_of(all, ReminderKind.nextLesson), isNotEmpty);
      expect(all.every((r) => r.at.isAfter(mondayMorning)), isTrue);
    });
  });
}
