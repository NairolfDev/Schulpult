import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/watch_sync_service.dart';
import 'package:units/state/app_controller.dart';
import 'package:units_watch_payload/units_watch_payload.dart';

import 'support/harness.dart';

WatchInput _inputFrom(AppController controller, DateTime now) {
  final monday = AppController.mondayOf(now);
  return WatchInput(
    now: now,
    lessons: [
      ...controller.lessonsForWeek(monday),
      ...controller.lessonsForWeek(monday.add(const Duration(days: 7))),
    ],
    absences: controller.absenceSummary,
    settings: controller.settings,
    language: 'de',
    profile: 'Demo-Schule · 4AHIT',
    exams: controller.exams,
  );
}

void main() {
  test('next Eduvidual deadline goes to the watch', () async {
    final now = mondayMorning;
    final controller = await demoController(now);
    WatchPayload build(EduvidualAssignment? a) => WatchPayload.fromContext(WatchSyncService.buildPayload(WatchInput(
          now: now,
          lessons: const [],
          absences: controller.absenceSummary,
          settings: controller.settings,
          deadline: a,
        )).toContext())!;

    final due = build(EduvidualAssignment(cmid: 1, courseId: 2, courseName: 'Physik', name: 'Protokoll', due: DateTime(2026, 12, 2, 23, 59)))
        .nextDeadline!;
    expect((due.subject, due.title, due.date), ('Physik', 'Protokoll', DateTime(2026, 12, 2)));
    expect(build(null).nextDeadline, isNull);
    expect(build(const EduvidualAssignment(cmid: 1, courseId: 2, courseName: 'P', name: 'x')).nextDeadline, isNull);
  });

  test(
    'demo week becomes a compact payload that survives a round trip',
    () async {
      final now = mondayMorning.add(const Duration(minutes: 40)); // Mo 09:00
      final controller = await demoController(now);
      final payload = WatchSyncService.buildPayload(
        _inputFrom(controller, now),
      );

      expect(payload.days, isNotEmpty);
      expect(payload.days.length, lessThanOrEqualTo(WatchSyncService.maxDays));
      expect(payload.days.first.date, DateTime(2026, 11, 30));
      expect(payload.absence!.limit, 32);
      expect(payload.absence!.hours, controller.absenceSummary.unexcusedHours);

      // Merged double lessons: no two adjacent rows with the same subject and room.
      final monday = payload.days.first.lessons;
      for (var i = 1; i < monday.length; i++) {
        final a = monday[i - 1];
        final b = monday[i];
        final adjacent = !b.start.isAfter(
          a.end.add(const Duration(minutes: 15)),
        );
        expect(
          adjacent &&
              a.subject == b.subject &&
              a.room == b.room &&
              a.state == b.state,
          isFalse,
          reason: '${a.subject} ${a.start} / ${b.subject} ${b.start}',
        );
      }

      final encoded = payload.encode();
      expect(
        encoded.length,
        lessThan(20000),
        reason: 'DataItem limit is 100 KB',
      );
      final decoded = WatchPayload.fromContext(payload.toContext())!;
      expect(decoded.language, 'de');
      expect(decoded.profile, 'Demo-Schule · 4AHIT');
      expect(decoded.days.length, payload.days.length);
      expect(
        decoded.days.first.lessons.first.subject,
        payload.days.first.lessons.first.subject,
      );
      expect(decoded.days.first.lessons.first.color, isNotNull);

      final state = decoded.at(now);
      expect(
        state.current,
        isNotNull,
        reason: 'Monday 09:00 is inside a lesson',
      );
      expect(state.current!.isCurrentAt(now), isTrue);
      expect(state.next, isNotNull);
      expect(state.next!.start.isAfter(now), isTrue);
      expect(state.day!.date, DateTime(2026, 11, 30));
    },
  );

  test('payload drops past days and switches to the next school day', () async {
    final friday = DateTime(2026, 12, 4, 20); // school is over
    final controller = await demoController(friday);
    final payload = WatchSyncService.buildPayload(
      _inputFrom(controller, friday),
    );
    for (final day in payload.days) {
      expect(day.date.isBefore(DateTime(2026, 12, 4)), isFalse);
    }
    final state = payload.at(friday);
    expect(state.current, isNull);
    if (state.day != null) {
      expect(state.day!.date.isAfter(DateTime(2026, 12, 4)), isTrue);
      expect(state.next!.start.isAfter(friday), isTrue);
    }
  });

  test(
    'watch state logic: cancelled lessons are skipped, progress is clamped',
    () {
      final day = DateTime(2026, 12, 7);
      DateTime at(int h, int m) => DateTime(2026, 12, 7, h, m);
      final payload = WatchPayload(
        generatedAt: at(7, 0),
        days: [
          WatchDay(
            date: day,
            lessons: [
              WatchLesson(start: at(8, 0), end: at(8, 50), subject: 'D'),
              WatchLesson(
                start: at(8, 50),
                end: at(9, 40),
                subject: 'E',
                state: WatchLessonState.cancelled,
              ),
              WatchLesson(
                start: at(9, 55),
                end: at(11, 35),
                subject: 'AM',
                room: 'E12',
              ),
            ],
          ),
        ],
      );
      final during = payload.at(at(8, 25));
      expect(during.current!.subject, 'D');
      expect(during.current!.progressAt(at(8, 25)), closeTo(.5, .01));
      expect(during.next!.subject, 'AM', reason: 'E is cancelled');

      final inBreak = payload.at(at(9, 0));
      expect(inBreak.current, isNull);
      expect(inBreak.next!.subject, 'AM');

      final after = payload.at(at(12, 0));
      expect(after.current, isNull);
      expect(after.next, isNull);
      expect(after.day, isNull);
      expect(
        WatchLesson(
          start: at(8, 0),
          end: at(9, 0),
          subject: 'X',
        ).progressAt(at(10, 0)),
        1,
      );
    },
  );

  test('unknown versions and broken JSON are ignored', () {
    expect(WatchPayload.decode('{"v": 99, "days": []}'), isNull);
    expect(WatchPayload.decode('not json'), isNull);
    expect(WatchPayload.decode(null), isNull);
    expect(WatchPayload.fromContext({'other': 1}), isNull);
    final minimal = WatchPayload.decode(
      '{"v":1,"days":[{"date":"2026-12-07","lessons":[{"s":"2026-12-07T08:00","e":"2026-12-07T08:50","sub":"D","st":"weird"}]}]}',
    )!;
    expect(minimal.days.single.lessons.single.state, WatchLessonState.normal);
    expect(minimal.language, 'en');
    expect(minimal.absence, isNull);
  });

  test('absence level follows the limit', () {
    expect(const WatchAbsence(hours: 0, limit: 32).level, 0);
    expect(const WatchAbsence(hours: 16, limit: 32).level, 1);
    expect(const WatchAbsence(hours: 24, limit: 32).level, 2);
    expect(const WatchAbsence(hours: 32, limit: 32).level, 3);
  });

  test('watch sync is a no-op off Android/iOS', () async {
    // Tests run as Android by default; force desktop to check the guard.
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(WatchSyncService.isSupportedPlatform, isFalse);
    await WatchSyncService.send(WatchPayload(generatedAt: DateTime(2026)));
    expect(formatUntisDate(DateTime(2026, 12, 7)), 20261207);
  });
}
