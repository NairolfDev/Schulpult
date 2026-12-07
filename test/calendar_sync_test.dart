import 'package:flutter_test/flutter_test.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/calendar_sync.dart';
import 'package:units/core/services/device_calendar.dart';

import 'support/harness.dart';

UntisLesson lesson(int date, int start, int end, {String subject = 'M', String? code, String teacher = 'Hu', String org = ''}) => UntisLesson(
      id: start,
      date: date,
      startTime: start,
      endTime: end,
      code: code,
      subjects: [UntisEntity(id: 1, name: subject)],
      teachers: [UntisEntity(id: 2, name: teacher, orgName: org)],
      rooms: const [UntisEntity(id: 3, name: 'R1')],
    );

void main() {
  final now = DateTime(2026, 12, 7, 7);

  group('desiredCalendarEvents', () {
    test('cancellations, substitutions and a later start', () {
      final events = desiredCalendarEvents(now: now, de: true, subjectNames: const {'M': 'Mathematik'}, lessons: [
        lesson(20261207, 800, 850, code: 'cancelled'),
        lesson(20261207, 855, 945, subject: 'E', teacher: 'Ab', org: 'Hu'),
        lesson(20261208, 800, 850),
      ]);
      final byKey = {for (final e in events) e.key: e};
      expect(byKey['untis-cancel-20261207-800-M']!.title, 'Entfall: Mathematik');
      expect(byKey['untis-subst-20261207-855-E']!.title, 'Supplierung: E');
      expect(byKey['untis-subst-20261207-855-E']!.description, contains('Lehrkraft: Ab'));
      final late = byKey['untis-late-20261207']!;
      expect(late.title, 'Später Schule');
      expect(late.start, DateTime(2026, 12, 7, 8));
      expect(late.end, DateTime(2026, 12, 7, 8, 55));
      expect(late.alarmMinutes, 60);
      expect(byKey.containsKey('untis-late-20261208'), isFalse);
      expect(events, hasLength(3), reason: 'regular lessons are no calendar entries');
    });

    test('a fully cancelled day is a day off, not a later start', () {
      final events = desiredCalendarEvents(now: now, de: true, lessons: [
        lesson(20261207, 800, 850, code: 'cancelled'),
        lesson(20261208, 800, 850),
      ]);
      expect(events.map((e) => e.key), ['untis-cancel-20261207-800-M']);
    });

    test('exams, homework and Eduvidual deadlines; past ones are dropped', () {
      final events = desiredCalendarEvents(
        now: now,
        de: false,
        exams: const [
          UntisExam(id: 1, name: 'Test 2', examType: 'Test', date: 20261210, startTime: 800, endTime: 850, subject: 'M'),
          UntisExam(id: 2, name: '', date: 20261211, startTime: 0, endTime: 0, subject: 'E'),
          UntisExam(id: 3, name: 'Old', date: 20261201, startTime: 800, endTime: 850),
        ],
        homework: const [UntisHomework(id: 9, date: 20261201, dueDate: 20261209, subject: 'D', text: 'Aufsatz\nmehr')],
        assignments: [
          EduvidualAssignment(cmid: 5, courseId: 1, courseName: 'Physik', name: 'Protokoll', due: DateTime(2026, 12, 9, 23, 59)),
          const EduvidualAssignment(cmid: 6, courseId: 1, courseName: 'Physik', name: 'Ohne Frist'),
        ],
      );
      final byKey = {for (final e in events) e.key: e};
      expect(byKey.keys, unorderedEquals(['untis-exam-1-20261210', 'untis-exam-2-20261211', 'untis-hw-9', 'edu-5']));
      expect(byKey['untis-exam-1-20261210']!.title, 'Test: Test 2');
      expect(byKey['untis-exam-2-20261211']!.allDay, isTrue);
      expect(byKey['untis-exam-2-20261211']!.title, 'Exam: E');
      expect(byKey['untis-hw-9']!.title, 'Due: D – Aufsatz');
      expect(byKey['edu-5']!.description, contains('https://www.eduvidual.at/mod/assign/view.php?id=5'));
      expect(byKey['edu-5']!.end.difference(byKey['edu-5']!.start), const Duration(minutes: 1));
    });
  });

  group('syncCalendar', () {
    CalendarEvent ev(String key, {String title = 'Entfall: M', DateTime? start}) =>
        CalendarEvent(key: key, title: title, start: start ?? DateTime(2026, 12, 8, 8), end: (start ?? DateTime(2026, 12, 8, 8)).add(const Duration(hours: 1)));

    late List<(String, String?)> calls;
    var nextId = 0;
    Future<String?> upsert(CalendarEvent e, String? id) async {
      calls.add((e.title, id));
      return id ?? 'id${nextId++}';
    }

    setUp(() {
      calls = [];
      nextId = 0;
    });

    test('creates, then leaves unchanged entries alone, then updates', () async {
      var state = await syncCalendar(desired: [ev('untis-cancel-20261208-800-M')], tracked: const {}, now: now, de: true, upsert: upsert);
      expect(calls, [('Entfall: M', null)]);
      state = await syncCalendar(desired: [ev('untis-cancel-20261208-800-M')], tracked: state, now: now, de: true, upsert: upsert);
      expect(calls, hasLength(1));
      await syncCalendar(desired: [ev('untis-cancel-20261208-800-M', title: 'Entfall: Mathe')], tracked: state, now: now, de: true, upsert: upsert);
      expect(calls.last, ('Entfall: Mathe', 'id0'));
    });

    test('an event the user deleted is never recreated', () async {
      final state = await syncCalendar(
        desired: [ev('untis-exam-1-20261208')],
        tracked: {'untis-exam-1-20261208': TrackedEvent(id: 'id0', hash: 'old', event: ev('untis-exam-1-20261208'))},
        now: now,
        de: true,
        upsert: (e, id) async => null,
      );
      expect(state['untis-exam-1-20261208']!.id, isNull);
      await syncCalendar(desired: [ev('untis-exam-1-20261208', title: 'x')], tracked: state, now: now, de: true, upsert: upsert);
      expect(calls, isEmpty);
    });

    test('a withdrawn entry becomes "Abgesagt", only where the source is known', () async {
      final tracked = {
        'untis-cancel-20261208-800-M': TrackedEvent(id: 'a', hash: 'h', event: ev('untis-cancel-20261208-800-M')),
        'untis-cancel-20261215-800-M': TrackedEvent(id: 'b', hash: 'h', event: ev('untis-cancel-20261215-800-M', start: DateTime(2026, 12, 15, 8))),
        'edu-5': TrackedEvent(id: 'c', hash: 'h', event: ev('edu-5')),
        'untis-exam-1-20261201': TrackedEvent(id: 'd', hash: 'h', event: ev('untis-exam-1-20261201', start: DateTime(2026, 12, 1))),
      };
      final state = await syncCalendar(
        desired: [ev('untis-exam-2-20261209')],
        tracked: tracked,
        now: now,
        de: true,
        upsert: upsert,
        lessonDays: {20261208},
      );
      expect(calls, [('Entfall: M', null), ('Abgesagt: Entfall: M', 'a')]);
      expect(state['untis-cancel-20261208-800-M']!.cancelled, isTrue);
      expect(state['untis-cancel-20261215-800-M']!.cancelled, isFalse, reason: 'that week was not loaded');
      expect(state['edu-5']!.cancelled, isFalse, reason: 'no Eduvidual data at all');
      expect(state.containsKey('untis-exam-1-20261201'), isFalse, reason: 'past entries are no longer tracked');

      calls.clear();
      await syncCalendar(desired: [ev('untis-exam-2-20261209')], tracked: state, now: now, de: true, upsert: upsert, lessonDays: {20261208});
      expect(calls, isEmpty, reason: 'already marked');
    });

    test('a failed write is retried later and does not stop the others', () async {
      final state = await syncCalendar(
        desired: [ev('untis-exam-1-20261208'), ev('untis-exam-2-20261209', title: 'ok')],
        tracked: const {},
        now: now,
        de: true,
        upsert: (e, id) async => e.title == 'ok' ? 'id' : throw Exception('busy'),
      );
      expect(state.keys, ['untis-exam-2-20261209']);
    });

    test('tracking state survives JSON', () {
      final t = TrackedEvent(id: 'x', hash: 'h', event: ev('edu-5'), cancelled: true);
      final back = TrackedEvent.fromJson('edu-5', t.toJson().cast<String, dynamic>());
      expect(back.event.hash, t.event.hash);
      expect(back.cancelled, isTrue);
      expect(back.id, 'x');
    });
  });

  test('entries do not depend on the merge setting or on ticking homework off', () async {
    final controller = await demoController(mondayMorning);
    Set<String> keys() => {for (final e in DeviceCalendar.desiredFrom(controller, de: true)) e.key};
    final before = keys();
    expect(before, isNotEmpty);

    // Nothing may vanish (a vanished entry becomes "Abgesagt: …"); the demo
    // may load another week meanwhile, so more is fine.
    await controller.updateSettings(controller.settings.copyWith(mergeDoubleLessons: !controller.settings.mergeDoubleLessons));
    expect(keys().containsAll(before), isTrue);

    for (final h in controller.homeworks) {
      await controller.setHomeworkDone(h, true);
    }
    expect(keys().containsAll(before), isTrue);
  });
}
