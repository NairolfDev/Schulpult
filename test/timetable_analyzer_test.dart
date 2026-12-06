import 'package:flutter_test/flutter_test.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/timetable_analyzer.dart';

UntisEntity _subject(int id, String name) =>
    UntisEntity(id: id, name: name, type: 3);

UntisEntity _teacher(int id, String name) =>
    UntisEntity(id: id, name: name, type: 2);

UntisEntity _room(int id, String name) =>
    UntisEntity(id: id, name: name, type: 4);

UntisLesson _lesson({
  required int id,
  int date = 20261125,
  required int startTime,
  required int endTime,
  List<UntisEntity> subjects = const [],
  List<UntisEntity> teachers = const [],
  List<UntisEntity> rooms = const [],
  String? code,
  String? substText,
}) {
  return UntisLesson(
    id: id,
    date: date,
    startTime: startTime,
    endTime: endTime,
    subjects: subjects,
    teachers: teachers,
    rooms: rooms,
    code: code,
    substText: substText,
  );
}

void main() {
  group('TimetableAnalyzer.resolveCurrentStatus', () {
    test(
      'calculates active lesson progress, remaining minutes, and next lesson',
      () {
        final first = _lesson(
          id: 1,
          startTime: 800,
          endTime: 850,
          subjects: [_subject(10, 'AM')],
        );
        final second = _lesson(
          id: 2,
          startTime: 900,
          endTime: 950,
          subjects: [_subject(11, 'POS')],
        );

        final status = TimetableAnalyzer.resolveCurrentStatus([
          second,
          first,
        ], DateTime(2026, 11, 25, 8, 25));

        expect(status.currentLesson?.id, 1);
        expect(status.nextLesson?.id, 2);
        expect(status.remainingMinutes, 25);
        expect(status.minutesUntilNext, 35);
        expect(status.progress, closeTo(0.5, 0.0001));
        expect(status.isInBreak, isFalse);
        expect(status.isSchoolOver, isFalse);
      },
    );

    test('detects break between lessons with countdown', () {
      final first = _lesson(id: 1, startTime: 800, endTime: 850);
      final second = _lesson(id: 2, startTime: 905, endTime: 955);

      final status = TimetableAnalyzer.resolveCurrentStatus([
        first,
        second,
      ], DateTime(2026, 11, 25, 8, 55));

      expect(status.currentLesson, isNull);
      expect(status.nextLesson?.id, 2);
      expect(status.remainingMinutes, isNull);
      expect(status.minutesUntilNext, 10);
      expect(status.progress, 0.0);
      expect(status.isInBreak, isTrue);
      expect(status.isSchoolOver, isFalse);
    });

    test(
      'handles before first lesson without marking break or school over',
      () {
        final first = _lesson(id: 1, startTime: 800, endTime: 850);

        final status = TimetableAnalyzer.resolveCurrentStatus([
          first,
        ], DateTime(2026, 11, 25, 7, 45));

        expect(status.currentLesson, isNull);
        expect(status.nextLesson?.id, 1);
        expect(status.minutesUntilNext, 15);
        expect(status.isInBreak, isFalse);
        expect(status.isSchoolOver, isFalse);
      },
    );

    test('handles empty day', () {
      final status = TimetableAnalyzer.resolveCurrentStatus(
        const [],
        DateTime(2026, 11, 25, 10, 0),
      );

      expect(status.currentLesson, isNull);
      expect(status.nextLesson, isNull);
      expect(status.remainingMinutes, isNull);
      expect(status.minutesUntilNext, isNull);
      expect(status.progress, 0.0);
      expect(status.isInBreak, isFalse);
      expect(status.isSchoolOver, isFalse);
    });

    test('handles after-school time', () {
      final last = _lesson(id: 1, startTime: 800, endTime: 1330);

      final status = TimetableAnalyzer.resolveCurrentStatus([
        last,
      ], DateTime(2026, 11, 25, 13, 30));

      expect(status.currentLesson, isNull);
      expect(status.nextLesson, isNull);
      expect(status.remainingMinutes, isNull);
      expect(status.minutesUntilNext, isNull);
      expect(status.progress, 0.0);
      expect(status.isInBreak, isFalse);
      expect(status.isSchoolOver, isTrue);
    });

    test('ignores cancelled lesson when overlapping with active lesson', () {
      final cancelled = _lesson(
        id: 1,
        startTime: 800,
        endTime: 850,
        subjects: [_subject(10, 'AM')],
        code: 'cancelled',
      );
      final replacement = _lesson(
        id: 2,
        startTime: 800,
        endTime: 850,
        subjects: [_subject(12, 'DBI')],
        code: 'irregular',
      );

      final status = TimetableAnalyzer.resolveCurrentStatus([
        cancelled,
        replacement,
      ], DateTime(2026, 11, 25, 8, 10));

      expect(status.currentLesson?.id, 2);
      expect(status.remainingMinutes, 40);
      expect(status.progress, closeTo(0.2, 0.0001));
    });
  });

  group('TimetableAnalyzer.findFreeRooms', () {
    test(
      'returns free rooms with next occupied time or null for rest of day',
      () {
        final r101 = _room(1, 'E101');
        final r102 = _room(2, 'E102');
        final r103 = _room(3, 'E103');
        final timegrid = const [
          TimegridSlot(name: '1', startTime: 800, endTime: 850),
          TimegridSlot(name: '2', startTime: 850, endTime: 940),
          TimegridSlot(name: '3', startTime: 955, endTime: 1045),
        ];
        final lessons = [
          // r101 occupied right now (08:00-08:50)
          _lesson(id: 1, startTime: 800, endTime: 850, rooms: [r101]),
          // r102 cancelled right now, occupied at 09:55
          _lesson(
            id: 2,
            startTime: 800,
            endTime: 850,
            rooms: [r102],
            code: 'cancelled',
          ),
          _lesson(id: 3, startTime: 955, endTime: 1045, rooms: [r102]),
        ];

        final free = TimetableAnalyzer.findFreeRooms(
          allRooms: [r101, r102, r103],
          dayLessons: lessons,
          timegrid: timegrid,
          at: DateTime(2026, 11, 25, 8, 15),
        );

        expect(free.length, 2);
        expect(free[0].room.id, r103.id);
        expect(free[0].freeUntilHhmm, isNull);
        expect(free[1].room.id, r102.id);
        expect(free[1].freeUntilHhmm, 955);
      },
    );
  });

  group('TimetableAnalyzer.findTeacher', () {
    test('finds current and next active lesson for teacher', () {
      final teacher = _teacher(20, 'MUE');
      final other = _teacher(21, 'HUB');
      final lessons = [
        _lesson(
          id: 1,
          startTime: 800,
          endTime: 850,
          teachers: [teacher],
          rooms: [_room(1, 'A101')],
        ),
        _lesson(
          id: 2,
          startTime: 850,
          endTime: 940,
          teachers: [teacher],
          code: 'cancelled',
        ),
        _lesson(
          id: 3,
          startTime: 955,
          endTime: 1045,
          teachers: [teacher],
          rooms: [_room(2, 'B202')],
        ),
        _lesson(id: 4, startTime: 800, endTime: 850, teachers: [other]),
      ];

      final duringFirst = TimetableAnalyzer.findTeacher(
        teacher: teacher,
        dayLessons: lessons,
        at: DateTime(2026, 11, 25, 8, 30),
      );
      expect(duringFirst.teacher.id, teacher.id);
      expect(duringFirst.currentLesson?.id, 1);
      expect(duringFirst.nextLesson?.id, 3);

      final duringBreak = TimetableAnalyzer.findTeacher(
        teacher: teacher,
        dayLessons: lessons,
        at: DateTime(2026, 11, 25, 9, 0),
      );
      expect(duringBreak.currentLesson, isNull);
      expect(duringBreak.nextLesson?.id, 3);
    });
  });

  group('TimetableAnalyzer.diffLessons', () {
    test('detects cancelled, substituted, and roomChanged differences', () {
      final prev = [
        _lesson(
          id: 1,
          startTime: 800,
          endTime: 850,
          subjects: [_subject(1, 'AM')],
          teachers: [_teacher(10, 'MUE')],
          rooms: [_room(100, 'A101')],
        ),
        _lesson(
          id: 2,
          startTime: 850,
          endTime: 940,
          subjects: [_subject(2, 'POS')],
          teachers: [_teacher(11, 'HUB')],
          rooms: [_room(101, 'E101')],
        ),
        _lesson(
          id: 3,
          startTime: 955,
          endTime: 1045,
          subjects: [_subject(3, 'DBI')],
          teachers: [_teacher(12, 'MAY')],
          rooms: [_room(102, 'E202')],
        ),
        _lesson(
          id: 4,
          startTime: 1050,
          endTime: 1140,
          subjects: [_subject(4, 'ENG')],
          teachers: [_teacher(13, 'LEI')],
          rooms: [_room(103, 'A204')],
        ),
      ];

      final curr = [
        // 1: cancelled
        _lesson(
          id: 1,
          startTime: 800,
          endTime: 850,
          subjects: [_subject(1, 'AM')],
          teachers: [_teacher(10, 'MUE')],
          rooms: [_room(100, 'A101')],
          code: 'cancelled',
        ),
        // 2: substituted teacher
        _lesson(
          id: 2,
          startTime: 850,
          endTime: 940,
          subjects: [_subject(2, 'POS')],
          teachers: [_teacher(19, 'NEU')],
          rooms: [_room(101, 'E101')],
          code: 'irregular',
        ),
        // 3: room changed
        _lesson(
          id: 3,
          startTime: 955,
          endTime: 1045,
          subjects: [_subject(3, 'DBI')],
          teachers: [_teacher(12, 'MAY')],
          rooms: [_room(109, 'B303')],
        ),
        // 4: unchanged
        prev[3],
      ];

      final changes = TimetableAnalyzer.diffLessons(prev, curr);

      expect(changes.length, 3);
      expect(changes[0].type, TimetableChangeType.cancelled);
      expect(changes[0].lesson.id, 1);
      expect(changes[1].type, TimetableChangeType.substituted);
      expect(changes[1].lesson.id, 2);
      expect(changes[2].type, TimetableChangeType.roomChanged);
      expect(changes[2].lesson.id, 3);
      expect(changes[2].summary, contains('E202 -> B303'));
    });

    test('returns empty diff for identical regular lessons', () {
      final lessons = [
        _lesson(
          id: 1,
          startTime: 800,
          endTime: 850,
          subjects: [_subject(1, 'AM')],
        ),
      ];
      expect(TimetableAnalyzer.diffLessons(lessons, lessons), isEmpty);
    });
  });

  group('TimetableAnalyzer.computeAbsenceDeadline', () {
    test('returns explicit deadline when present', () {
      final explicit = DateTime(2026, 12, 5);
      final absence = UntisAbsence(
        id: 1,
        startDate: 20261125,
        endDate: 20261125,
        startTime: 800,
        endTime: 1200,
        deadline: explicit,
      );

      expect(TimetableAnalyzer.computeAbsenceDeadline(absence), explicit);
    });

    test('adds defaultDays to endDate when deadline is null', () {
      final absence = const UntisAbsence(
        id: 2,
        startDate: 20261125,
        endDate: 20261126,
        startTime: 800,
        endTime: 1400,
      );

      expect(
        TimetableAnalyzer.computeAbsenceDeadline(absence),
        DateTime(2026, 12, 3),
      );
      expect(
        TimetableAnalyzer.computeAbsenceDeadline(absence, defaultDays: 3),
        DateTime(2026, 11, 29),
      );
    });
  });

  group('TimetableAnalyzer.groupAbsencesByDay', () {
    test('returns empty list for empty absences', () {
      expect(TimetableAnalyzer.groupAbsencesByDay(const []), isEmpty);
    });

    test('merges multiple absences on same day, sorts chronologically, and formats duration', () {
      final absences = [
        // Day 2 (listed first to verify ascending sort)
        const UntisAbsence(
          id: 3,
          startDate: 20261125,
          endDate: 20261125,
          startTime: 800,
          endTime: 850, // 50 min -> 1 Schulstd, 0:50
          text: 'Arzttermin',
          isExcused: true,
        ),
        // Day 1 - afternoon block
        const UntisAbsence(
          id: 2,
          startDate: 20261124,
          endDate: 20261124,
          startTime: 1050,
          endTime: 1230, // 100 min -> 2 Schulstd
          reason: 'Krankheit',
          isExcused: true,
        ),
        // Day 1 - morning block (same reason should deduplicate)
        const UntisAbsence(
          id: 1,
          startDate: 20261124,
          endDate: 20261124,
          startTime: 800,
          endTime: 1030, // 150 min -> 3 Schulstd
          reason: 'Krankheit',
          text: 'Fieber',
          isExcused: false,
        ),
        // Day 3 - zero duration edge case
        const UntisAbsence(
          id: 4,
          startDate: 20261126,
          endDate: 20261126,
          startTime: 900,
          endTime: 900, // 0 min -> 1 Schulstd, 0:00
          isExcused: false,
        ),
      ];

      final groups = TimetableAnalyzer.groupAbsencesByDay(absences);

      expect(groups.length, 3);

      // Day 1: 24.11.2026 (total 250 min = 4:10, 5 Schulstd)
      expect(groups[0].date, DateTime(2026, 11, 24));
      expect(groups[0].items.map((a) => a.id).toList(), [1, 2]);
      expect(groups[0].totalMinutes, 250);
      expect(groups[0].formattedDuration, '4:10');
      expect(groups[0].schoolHours, 5);
      expect(groups[0].combinedReason, 'Krankheit');
      expect(groups[0].allExcused, isFalse);
      expect(groups[0].anyOpen, isTrue);

      // Day 2: 25.11.2026 (50 min = 0:50, 1 Schulstd)
      expect(groups[1].date, DateTime(2026, 11, 25));
      expect(groups[1].totalMinutes, 50);
      expect(groups[1].formattedDuration, '0:50');
      expect(groups[1].schoolHours, 1);
      expect(groups[1].combinedReason, 'Arzttermin');
      expect(groups[1].allExcused, isTrue);
      expect(groups[1].anyOpen, isFalse);

      // Day 3: 26.11.2026 (0 min = 0:00, 1 Schulstd, empty reason)
      expect(groups[2].date, DateTime(2026, 11, 26));
      expect(groups[2].totalMinutes, 0);
      expect(groups[2].formattedDuration, '0:00');
      expect(groups[2].schoolHours, 1);
      expect(groups[2].combinedReason, '');
      expect(groups[2].allExcused, isFalse);
      expect(groups[2].anyOpen, isTrue);
    });

    test('joins distinct non-empty reasons and text fallbacks with comma', () {
      final groups = TimetableAnalyzer.groupAbsencesByDay(const [
        UntisAbsence(
          id: 1,
          startDate: 20261124,
          endDate: 20261124,
          startTime: 800,
          endTime: 850,
          reason: 'Krankheit',
          isExcused: false,
        ),
        UntisAbsence(
          id: 2,
          startDate: 20261124,
          endDate: 20261124,
          startTime: 900,
          endTime: 950,
          text: 'Arzttermin',
          isExcused: false,
        ),
      ]);

      expect(groups.single.combinedReason, 'Krankheit, Arzttermin');
      expect(groups.single.schoolHours, 2);
      expect(groups.single.formattedDuration, '1:40');
    });
  });
}
