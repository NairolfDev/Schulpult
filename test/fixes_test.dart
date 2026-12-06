import 'package:flutter_test/flutter_test.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/schedule_utils.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/widgets/linkified_text.dart';

const _m = UntisEntity(id: 1, name: 'M', longName: 'Mathematik', type: 3);

UntisLesson _lesson(int id, int date, int start, int end, {String? code}) =>
    UntisLesson(id: id, date: date, startTime: start, endTime: end, subjects: const [_m], code: code);

UntisExam _exam(int id, int date) =>
    UntisExam(id: id, name: 'SA', date: date, startTime: 800, endTime: 950, subject: 'M');

void main() {
  group('messages', () {
    test('reads isMessageRead from the v1 API and keeps the preview', () {
      final m = UntisMessage.fromJson({
        'id': 5,
        'subject': 'Info',
        'contentPreview': 'Kurz…',
        'isMessageRead': true,
        'hasAttachments': true,
        'sender': {'displayName': 'Direktion'},
      });
      expect(m.isRead, isTrue);
      expect(m.fullLoaded, isFalse);
      expect(m.hasAttachments, isTrue);
      expect(m.body, 'Kurz…');
      expect(m.sender, 'Direktion');
    });

    test('full content and attachments survive the cache round trip', () {
      final m = UntisMessage.fromJson({
        'id': 7,
        'content': '<p>Hallo</p>',
        'attachments': [
          {'id': 3, 'name': 'Plan.pdf', 'src': 'https://example.org/plan.pdf'},
        ],
      });
      expect(m.fullLoaded, isTrue);
      final back = UntisMessage.fromJson(m.toJson());
      expect(back.fullLoaded, isTrue);
      expect(back.attachments.single.name, 'Plan.pdf');
      expect(back.attachments.single.url, 'https://example.org/plan.pdf');
    });

    test('htmlToPlainText keeps link targets and list items', () {
      final text = htmlToPlainText(
        '<p>Infos: <a href="https://units.example/info">hier</a></p><ul><li>A</li><li>B</li></ul>&amp; mehr',
      );
      expect(text, contains('hier (https://units.example/info)'));
      expect(text, contains('• A'));
      expect(text, contains('& mehr'));
    });

    test('linkifySegments finds URLs without trailing punctuation', () {
      final parts = linkifySegments('Siehe www.schule.at, oder https://a.b/c.');
      final links = parts.where((p) => p.uri != null).toList();
      expect(links.map((l) => l.text), ['www.schule.at', 'https://a.b/c']);
      expect(links.first.uri.toString(), 'https://www.schule.at');
      expect(parts.map((p) => p.text).join(), 'Siehe www.schule.at, oder https://a.b/c.');
    });
  });

  group('absence deadline', () {
    test('uses the server deadline when present', () {
      final group = TimetableAnalyzer.groupAbsencesByDay([
        UntisAbsence(
          id: 1,
          startDate: 20261201,
          endDate: 20261201,
          startTime: 800,
          endTime: 1200,
          deadline: DateTime(2026, 12, 4, 23, 59),
        ),
      ]).single;
      expect(group.openDeadline(defaultDays: 14), DateTime(2026, 12, 4));
    });

    test('falls back to the configured number of days', () {
      final group = TimetableAnalyzer.groupAbsencesByDay([
        const UntisAbsence(id: 1, startDate: 20261201, endDate: 20261201, startTime: 800, endTime: 1200),
      ]).single;
      expect(group.openDeadline(defaultDays: 7), DateTime(2026, 12, 8));
    });

    test('no deadline once everything is excused', () {
      final group = TimetableAnalyzer.groupAbsencesByDay([
        const UntisAbsence(
            id: 1, startDate: 20261201, endDate: 20261201, startTime: 800, endTime: 1200, isExcused: true),
      ]).single;
      expect(group.openDeadline(), isNull);
    });
  });

  group('schedule utils', () {
    test('mergeExams keeps past exams and replaces the refreshed window', () {
      final cached = [_exam(1, 20261010), _exam(2, 20261210), _exam(3, 20261215)];
      final fresh = [_exam(2, 20261211), _exam(4, 20270110)];
      final merged = ScheduleUtils.mergeExams(cached, fresh, DateTime(2026, 12, 5));
      expect(merged.map((e) => e.id), [1, 2, 4]);
      expect(merged[1].date, 20261211);
    });

    test('nextSchoolDay skips finished today and fully cancelled days', () {
      final now = DateTime(2026, 12, 7, 14, 0); // Monday afternoon
      final lessons = [
        _lesson(1, 20261207, 800, 850),
        _lesson(2, 20261208, 800, 850, code: 'cancelled'),
        _lesson(3, 20261209, 950, 1040),
        _lesson(4, 20261209, 800, 850),
      ];
      final next = ScheduleUtils.nextSchoolDay(lessons, now)!;
      expect(next.$1, DateTime(2026, 12, 9));
      expect(next.$2.map((l) => l.id), [4, 3]);
    });

    test('yearFetchStart uses the last 180 days before the year starts', () {
      const year = SchoolYear(id: 1, name: '26/27', startDate: 20270901, endDate: 20280710);
      expect(ScheduleUtils.yearFetchStart(year, DateTime(2027, 8, 1)), DateTime(2027, 2, 2));
      expect(ScheduleUtils.yearFetchStart(year, DateTime(2027, 10, 1)), DateTime(2027, 9, 1));
    });
  });
}
