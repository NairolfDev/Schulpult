import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/school_search_client.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/services/background_sync.dart';
import 'package:units/core/services/grade_calculator.dart';
import 'package:units/core/services/ics_export_service.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/services/widget_sync_service.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

const _am = UntisEntity(
  id: 11,
  name: 'AM',
  longName: 'Angewandte Mathematik',
  type: 3,
);
const _d = UntisEntity(id: 12, name: 'D', longName: 'Deutsch', type: 3);
const _may = UntisEntity(id: 31, name: 'MAY', longName: 'Prof. Mayer', type: 2);
const _r112 = UntisEntity(id: 51, name: '112', type: 4);
const _r204 = UntisEntity(id: 56, name: '204', type: 4);
const _klasse = UntisEntity(id: 7, name: '4AHIF', type: 1);

UntisLesson _lesson(
  int id,
  int date,
  int start,
  int end, {
  UntisEntity subject = _am,
  UntisEntity room = _r112,
  String? code,
  String? lstype,
}) {
  return UntisLesson(
    id: id,
    date: date,
    startTime: start,
    endTime: end,
    subjects: [subject],
    teachers: const [_may],
    rooms: [room],
    classes: const [_klasse],
    code: code,
    lstype: lstype,
  );
}

const _grid = [
  TimegridSlot(name: '1', startTime: 800, endTime: 850),
  TimegridSlot(name: '2', startTime: 850, endTime: 940),
  TimegridSlot(name: '3', startTime: 955, endTime: 1045),
  TimegridSlot(name: '4', startTime: 1045, endTime: 1135),
];

const _year = SchoolYear(
  id: 1,
  name: '2026/27',
  startDate: 20260914,
  endDate: 20270702,
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('de');
    await initializeDateFormatting('en');
  });

  group('Double lessons', () {
    test('joins back-to-back periods of the same lesson', () {
      final merged = TimetableAnalyzer.mergeConsecutiveLessons([
        _lesson(2, 20261130, 850, 940),
        _lesson(1, 20261130, 800, 850),
        _lesson(3, 20261130, 955, 1045, subject: _d),
      ]);
      expect(merged, hasLength(2));
      expect(merged.first.startTime, 800);
      expect(merged.first.endTime, 940);
      expect(merged.first.partIds, [1, 2]);
      expect(merged.last.subjectLabel, 'D');
    });

    test('keeps periods apart when room, status or gap differ', () {
      expect(
        TimetableAnalyzer.mergeConsecutiveLessons([
          _lesson(1, 20261130, 800, 850),
          _lesson(2, 20261130, 850, 940, room: _r204),
        ]),
        hasLength(2),
      );
      expect(
        TimetableAnalyzer.mergeConsecutiveLessons([
          _lesson(1, 20261130, 800, 850),
          _lesson(2, 20261130, 850, 940, code: 'cancelled'),
        ]),
        hasLength(2),
      );
      expect(
        TimetableAnalyzer.mergeConsecutiveLessons([
          _lesson(1, 20261130, 800, 850),
          _lesson(2, 20261130, 1045, 1135),
        ]),
        hasLength(2),
      );
      expect(
        TimetableAnalyzer.mergeConsecutiveLessons([
          _lesson(1, 20261130, 800, 850),
          _lesson(2, 20261201, 850, 940),
        ]),
        hasLength(2),
      );
    });
  });

  group('Current school week', () {
    test('weekdays show their own week, weekends the next one', () {
      expect(
        AppController.currentSchoolWeek(DateTime(2026, 11, 30, 7)),
        DateTime(2026, 11, 30),
      );
      expect(
        AppController.currentSchoolWeek(DateTime(2026, 12, 2, 13)),
        DateTime(2026, 11, 30),
      );
      expect(
        AppController.currentSchoolWeek(DateTime(2026, 12, 4, 18)),
        DateTime(2026, 11, 30),
      );
      expect(
        AppController.currentSchoolWeek(DateTime(2026, 12, 5, 10)),
        DateTime(2026, 12, 7),
      );
      expect(
        AppController.currentSchoolWeek(DateTime(2026, 12, 6, 23, 59)),
        DateTime(2026, 12, 7),
      );
    });
  });

  group('Absence severity', () {
    test('levels follow the 32 h threshold', () {
      expect(AbsenceSeverity.of(0, 32).level, AbsenceSeverityLevel.none);
      expect(AbsenceSeverity.of(10, 32).level, AbsenceSeverityLevel.low);
      expect(AbsenceSeverity.of(13, 32).level, AbsenceSeverityLevel.elevated);
      final high = AbsenceSeverity.of(24, 32);
      expect(high.level, AbsenceSeverityLevel.high);
      expect(high.isWarning, isTrue);
      expect(high.isCritical, isFalse);
      final critical = AbsenceSeverity.of(32, 32);
      expect(critical.isCritical, isTrue);
      expect(AbsenceSeverity.of(45, 32).ratio, 1.0);
    });

    test('color gets redder with more hours', () {
      double redShare(Color c) => c.r / (c.r + c.g + c.b);
      final shares = [
        0,
        8,
        16,
        24,
        31,
        32,
      ].map((h) => redShare(AbsenceSeverity.of(h, 32).color)).toList();
      for (var i = 1; i < shares.length - 1; i++) {
        expect(
          shares[i],
          greaterThanOrEqualTo(shares[i - 1]),
          reason: 'hours index $i',
        );
      }
      expect(AbsenceSeverity.of(32, 32).color, const Color(0xFFB91C1C));
    });

    test(
      'counts unexcused lesson hours via the timegrid within the school year',
      () {
        final summary = AbsenceStats.summarize(
          absences: const [
            UntisAbsence(
              id: 1,
              startDate: 20261123,
              endDate: 20261123,
              startTime: 800,
              endTime: 940,
            ),
            UntisAbsence(
              id: 2,
              startDate: 20261124,
              endDate: 20261124,
              startTime: 955,
              endTime: 1135,
              isExcused: true,
            ),
            UntisAbsence(
              id: 3,
              startDate: 20260601,
              endDate: 20260601,
              startTime: 800,
              endTime: 1135,
            ),
          ],
          timegrid: _grid,
          schoolYear: _year,
          threshold: 32,
        );
        expect(summary.unexcusedHours, 2);
        expect(summary.excusedHours, 2);
        expect(summary.openEntries, 1);
        expect(summary.severity.level, AbsenceSeverityLevel.low);
      },
    );
  });

  group('Grades', () {
    GradeEntry entry(
      String id,
      GradeCategory category, {
      double? actual,
      double? actualPercent,
      double? estimate,
      String subject = 'AM',
      GradeEntryStatus status = GradeEntryStatus.done,
      DateTime? date,
    }) => GradeEntry(
      id: id,
      subject: subject,
      category: category,
      date: date ?? DateTime(2026, 11, 10),
      actualGrade: actual,
      actualPercent: actualPercent,
      estimateGrade: estimate,
      status: status,
    );

    test('grade key converts percent to grades', () {
      const key = GradeKey();
      expect(key.gradeFor(95), 1);
      expect(key.gradeFor(87.5), 1);
      expect(key.gradeFor(80), 2);
      expect(key.gradeFor(50), 4);
      expect(key.gradeFor(49.9), 5);
      expect(key.minPercentFor(2), 75);
    });

    test('weighted average uses category weights', () {
      final book = const GradeBook()
          .upsert(entry('a', GradeCategory.schoolwork, actual: 2))
          .upsert(entry('b', GradeCategory.test, actualPercent: 90));
      final avg = GradeCalculator.subjectAverage(book, 'AM').average!;
      // (2 × 50 + 1 × 20) / 70
      expect(avg, closeTo(1.714, 0.01));
    });

    test('"what do I need" solves for the next assessment', () {
      final book = const GradeBook().upsert(
        entry('a', GradeCategory.schoolwork, actual: 3),
      );
      final result = GradeCalculator.requiredGrade(
        book,
        'AM',
        target: 2,
        category: GradeCategory.schoolwork,
      );
      expect(result.alreadySafe, isFalse);
      expect(result.unreachable, isFalse);
      expect(result.requiredGrade, closeTo(2.0, 0.01));

      final hopeless = GradeCalculator.requiredGrade(
        const GradeBook()
            .upsert(entry('a', GradeCategory.schoolwork, actual: 5))
            .upsert(entry('b', GradeCategory.schoolwork, actual: 5))
            .upsert(entry('c', GradeCategory.schoolwork, actual: 5)),
        'AM',
        target: 1,
        category: GradeCategory.schoolwork,
      );
      expect(hopeless.unreachable, isTrue);
    });

    test('self-assessment statistics show bias and hit rate', () {
      final book = const GradeBook()
          .upsert(entry('a', GradeCategory.test, estimate: 2, actual: 3))
          .upsert(entry('b', GradeCategory.test, estimate: 3, actual: 3))
          .upsert(
            entry(
              'c',
              GradeCategory.test,
              estimate: 4,
              actual: 2,
              subject: 'D',
            ),
          );
      final stats = GradeCalculator.selfAssessment(book);
      expect(stats.pairs, hasLength(3));
      // (2-3) + (3-3) + (4-2) = 1 → +0.33 (too pessimistic on average).
      expect(stats.meanError, closeTo(1 / 3, 0.001));
      expect(stats.meanAbsoluteError, closeTo(1.0, 0.001));
      expect(stats.hitRate, closeTo(1 / 3, 0.001));
      expect(stats.perSubjectMeanAbsoluteError['D'], 2);
    });

    test('prompts: estimate after the exam, result after the next lesson', () {
      final now = DateTime(2026, 12, 2, 12);
      final book = const GradeBook()
          .upsert(
            entry(
              'exam',
              GradeCategory.schoolwork,
              status: GradeEntryStatus.awaitingEstimate,
              date: DateTime(2026, 12, 1, 8),
            ),
          )
          .upsert(
            entry(
              'waiting',
              GradeCategory.test,
              subject: 'D',
              estimate: 2,
              status: GradeEntryStatus.awaitingResult,
              date: DateTime(2026, 11, 30, 8),
            ),
          );

      // No D lesson after the test yet → only the estimate question.
      var prompts = GradeCalculator.pendingPrompts(book, const [], now);
      expect(prompts.map((p) => p.entry.id), ['exam']);
      expect(prompts.single.isResult, isFalse);

      // A D lesson on Tuesday → the "how did it really go" question appears.
      prompts = GradeCalculator.pendingPrompts(book, [
        _lesson(9, 20261201, 955, 1045, subject: _d),
      ], now);
      expect(prompts.map((p) => p.entry.id), ['waiting', 'exam']);
      expect(prompts.first.isResult, isTrue);
    });

    test('grade book survives a JSON round-trip', () {
      final book = const GradeBook()
          .upsert(entry('a', GradeCategory.oral, actual: 1.5, estimate: 2))
          .copyWith(targetGrades: {'AM': 2});
      final restored = GradeBook.fromJson(
        jsonDecode(jsonEncode(book.toJson())) as Map<String, dynamic>,
      );
      expect(restored.entries.single.actualGrade, 1.5);
      expect(restored.entries.single.category, GradeCategory.oral);
      expect(restored.targetGrades['AM'], 2);
    });
  });

  group('Calendar export', () {
    test(
      'writes a VCALENDAR with Vienna times and skips cancelled lessons',
      () {
        final ics = IcsExportService.build(
          lessons: [
            _lesson(1, 20261130, 800, 940),
            _lesson(2, 20261130, 955, 1045, subject: _d, code: 'cancelled'),
          ],
          exams: const [
            UntisExam(
              id: 5,
              name: '2. Schularbeit',
              date: 20261208,
              startTime: 800,
              endTime: 940,
              subject: 'AM',
            ),
          ],
          stamp: DateTime.utc(2026, 11, 29),
        );
        expect(ics, startsWith('BEGIN:VCALENDAR'));
        expect(ics.trim(), endsWith('END:VCALENDAR'));
        expect(ics, contains('DTSTART;TZID=Europe/Vienna:20261130T080000'));
        expect(ics, contains('DTEND;TZID=Europe/Vienna:20261130T094000'));
        expect(ics, contains('Angewandte Mathematik'));
        expect(ics, isNot(contains('Deutsch')));
        expect(ics, contains('2. Schularbeit'));
        expect('BEGIN:VEVENT'.allMatches(ics).length, 2);
      },
    );
  });

  group('School search', () {
    test('returns schools and maps -6003 to "too many results"', () async {
      final client = SchoolSearchClient(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final search =
              ((body['params'] as List).first as Map)['search'] as String;
          if (search == 'schule') {
            return http.Response(
              jsonEncode({
                'jsonrpc': '2.0',
                'id': body['id'],
                'error': {'code': -6003, 'message': 'too many'},
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              'jsonrpc': '2.0',
              'id': body['id'],
              'result': {
                'schools': [
                  {
                    'displayName': 'HTBLA Grieskirchen',
                    'loginName': 'htbla-grieskirchen',
                    'server': 'htbla-grieskirchen.webuntis.com',
                    'address': 'Parzer Schulstraße 1, 4710 Grieskirchen',
                    'schoolId': 4242,
                  },
                ],
              },
            }),
            200,
          );
        }),
      );

      expect(await client.search('ht'), isEmpty);
      final results = await client.search('grieskirchen');
      expect(results.single.loginName, 'htbla-grieskirchen');
      expect(results.single.server, 'htbla-grieskirchen.webuntis.com');
      expect(
        () => client.search('schule'),
        throwsA(isA<SchoolSearchTooManyResults>()),
      );
    });
  });

  group('Home screen widgets', () {
    test('payload greys past lessons, highlights the current block and colors absences', () {
      final l10n = lookupAppLocalizations(const Locale('de'));
      final now = DateTime(2026, 11, 30, 10, 0);
      final today = [
        _lesson(1, 20261130, 800, 850),
        _lesson(2, 20261130, 850, 940),
        _lesson(3, 20261130, 955, 1045, subject: _d),
        _lesson(
          4,
          20261130,
          1045,
          1135,
          subject: _d,
          room: _r204,
          code: 'cancelled',
        ),
      ];
      final payload = WidgetSyncService.buildPayload(
        WidgetInput(
          now: now,
          todayLessons: today,
          weekMonday: DateTime(2026, 11, 30),
          weekLessons: today,
          absences: const AbsenceSummary(
            unexcusedHours: 32,
            excusedHours: 4,
            openEntries: 6,
            unexcusedMinutes: 1600,
            threshold: 32,
          ),
          settings: const UserSettings(),
        ),
        l10n,
      );

      // Merged double lesson = one row, already over → past.
      expect(payload['tt_row_1'], startsWith('08:00–09:40'));
      expect(payload['tt_row_1_state'], HomeWidgetState.past);
      expect(payload['tt_row_2_state'], HomeWidgetState.current);
      expect(payload['tt_row_3_state'], HomeWidgetState.cancelled);
      expect(payload['tt_row_4'], '');
      expect(payload['tt_subtitle'], contains('Jetzt'));

      expect(payload['wk_today_index'], 0);
      expect(payload['wk_hdr_0_state'], HomeWidgetState.today);
      expect(payload['wk_d0_s0_state'], HomeWidgetState.past);
      expect(payload['wk_d0_s2'], startsWith('×'));

      expect(payload['abs_hours'], '32');
      expect(payload['abs_threshold'], 32);
      expect(payload['abs_level'], AbsenceSeverityLevel.critical.index);
      expect(payload['abs_color'], const Color(0xFFB91C1C).toARGB32());
    });

    test('payload carries epochs, kinds and templates so widgets update themselves', () {
      final l10n = lookupAppLocalizations(const Locale('de'));
      final now = DateTime(2026, 11, 30, 10, 0);
      final today = [
        _lesson(1, 20261130, 800, 850),
        _lesson(3, 20261130, 955, 1045, subject: _d),
        _lesson(4, 20261130, 1045, 1135, subject: _d, room: _r204, code: 'cancelled'),
      ];
      int epoch(int h, int m) => DateTime(2026, 11, 30, h, m).millisecondsSinceEpoch ~/ 1000;
      final payload = WidgetSyncService.buildPayload(
        WidgetInput(
          now: now,
          todayLessons: today,
          weekMonday: DateTime(2026, 11, 30),
          weekLessons: today,
          absences: const AbsenceSummary(
            unexcusedHours: 0,
            excusedHours: 0,
            openEntries: 0,
            unexcusedMinutes: 0,
            threshold: 32,
          ),
          settings: const UserSettings(),
          exams: [(DateTime(2026, 12, 1), 'Mathematik · Schularbeit')],
          homework: [(DateTime(2026, 11, 30), 'Deutsch: Aufsatz'), (DateTime(2026, 12, 3), 'Englisch: Vokabeln')],
        ),
        l10n,
      );

      expect(payload['tt_row_2_start'], '${epoch(9, 55)}');
      expect(payload['tt_row_2_end'], '${epoch(10, 45)}');
      // The kind stays time-independent; past/current is worked out natively.
      expect(payload['tt_row_1_kind'], HomeWidgetState.normal);
      expect(payload['tt_row_3_kind'], HomeWidgetState.cancelled);
      expect(payload['tt_row_3_room'], l10n.widgetCancelled);
      expect(payload['tt_row_2_time'], '09:55–10:45');
      expect(payload['tt_row_4_start'], '');
      expect(payload['tt_is_today'], '1');
      expect(payload['tt_dim_past'], '1');
      expect(payload['tt_tpl_now'], contains(WidgetSyncService.subjectMarker));
      expect(payload['tt_tpl_now'], contains('${WidgetSyncService.minutesMarker}'));
      expect(payload['tt_tpl_left'], 'noch ${WidgetSyncService.minutesMarker} min');
      expect(payload['wk_d0_s1_start'], '${epoch(9, 55)}');
      expect(payload['wk_d0_s2_kind'], HomeWidgetState.cancelled);

      expect(payload['ag_title'], 'Prüfungen & HÜ');
      expect(payload['ag_exam_1'], 'Morgen · Mathematik · Schularbeit');
      expect(payload['ag_exam_2'], '');
      expect(payload['ag_hw_1'], 'Heute · Deutsch: Aufsatz');
      expect(payload['ag_hw_2'], startsWith('Do'));
      expect(payload['ag_hw_2'], endsWith('3.12. · Englisch: Vokabeln'));
    });

    test('after school the day widget shows the next school day, not live today', () {
      final l10n = lookupAppLocalizations(const Locale('de'));
      final now = DateTime(2026, 11, 30, 18, 0);
      final payload = WidgetSyncService.buildPayload(
        WidgetInput(
          now: now,
          todayLessons: [_lesson(1, 20261130, 800, 850)],
          weekMonday: DateTime(2026, 11, 30),
          weekLessons: const [],
          absences: const AbsenceSummary(
            unexcusedHours: 0,
            excusedHours: 0,
            openEntries: 0,
            unexcusedMinutes: 0,
            threshold: 32,
          ),
          settings: const UserSettings(),
          nextSchoolDay: (DateTime(2026, 12, 1), [_lesson(9, 20261201, 800, 850, subject: _d)]),
        ),
        l10n,
      );
      expect(payload['tt_is_today'], '0');
      expect(payload['tt_row_1_start'], '${DateTime(2026, 12, 1, 8).millisecondsSinceEpoch ~/ 1000}');
    });
  });

  group('Change notifications', () {
    test('respect the per-type toggles and are localized', () {
      final lesson = _lesson(1, 20261201, 800, 850, code: 'cancelled');
      final changes = [
        TimetableChange(
          lesson: lesson,
          type: TimetableChangeType.cancelled,
          summary: '',
        ),
        TimetableChange(
          lesson: lesson,
          type: TimetableChangeType.roomChanged,
          summary: '',
        ),
      ];
      final de = lookupAppLocalizations(const Locale('de'));
      final en = lookupAppLocalizations(const Locale('en'));

      final all = BackgroundSync.describeChanges(
        changes,
        const UserSettings(),
        de,
      );
      expect(all.map((n) => n.kind), ['cancelled', 'room']);
      expect(all.first.text, contains('AM'));

      final onlyRooms = BackgroundSync.describeChanges(
        changes,
        const UserSettings().copyWith(notifyCancellations: false),
        en,
      );
      expect(onlyRooms.map((n) => n.kind), ['room']);
      expect(onlyRooms.single.text, isNot(equals(all.last.text)));
    });
  });

  group('Localization', () {
    test('German and English strings differ and cover the same keys', () {
      final de = lookupAppLocalizations(const Locale('de'));
      final en = lookupAppLocalizations(const Locale('en'));
      expect(de.navTimetable, isNot(en.navTimetable));
      expect(de.settingsTitle, 'Einstellungen');
      expect(en.settingsTitle, 'Settings');
      expect(de.homeExamIn(3), isNot(en.homeExamIn(3)));
    });
  });
}
