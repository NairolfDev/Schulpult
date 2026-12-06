import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/services/planner_logic.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/features/planner/todos_tab.dart';
import 'package:units/features/tasks/tasks_screen.dart';
import 'package:units/state/planner_store.dart';

import 'support/harness.dart';

const _holiday = UntisHoliday(id: 1, name: 'Weihnachtsferien', startDate: 20261224, endDate: 20270106);

void main() {
  group('planner models', () {
    test('to-dos and notes survive the JSON round trip', () {
      final data = PlannerData(
        todos: [
          TodoItem(
            id: 'a',
            title: 'Referat',
            subject: 'NVS',
            due: DateTime(2026, 12, 9),
            remindAt: DateTime(2026, 12, 8, 17),
            createdAt: DateTime(2026, 12, 1),
            checklist: const [ChecklistItem(text: 'Folien', done: true), ChecklistItem(text: 'Üben')],
            examId: 9,
          ),
        ],
        notes: const {'S:POS': 'Gruppe A'},
        homeworkDone: const {3, 1},
      );
      final back = PlannerData.fromJson(jsonDecode(jsonEncode(data.toJson())) as Map<String, dynamic>);
      final todo = back.todos.single;
      expect(todo.title, 'Referat');
      expect(todo.due, DateTime(2026, 12, 9));
      expect(todo.remindAt, DateTime(2026, 12, 8, 17));
      expect(todo.progress, (1, 2));
      expect(todo.examId, 9);
      expect(back.notes['S:POS'], 'Gruppe A');
      expect(back.homeworkDone, {1, 3});
    });

    test('overdue and due-today checks ignore the time of day', () {
      final todo = TodoItem(id: 'x', title: 't', due: DateTime(2026, 12, 4), createdAt: DateTime(2026, 12, 1));
      expect(todo.isOverdue(DateTime(2026, 12, 4, 23)), isFalse);
      expect(todo.isOverdue(DateTime(2026, 12, 5, 0, 1)), isTrue);
      expect(todo.isDueOn(DateTime(2026, 12, 4, 7)), isTrue);
      expect(todo.copyWith(done: true).isOverdue(DateTime(2026, 12, 9)), isFalse);
      expect(todo.copyWith(clearDue: true).due, isNull);
    });

    test('lesson note keys parse back', () {
      const lesson = UntisLesson(
        id: 1,
        date: 20261201,
        startTime: 955,
        endTime: 1045,
        subjects: [UntisEntity(id: 1, name: 'POS', type: 3)],
      );
      final key = NoteKeys.lesson(lesson);
      expect(NoteKeys.parseLesson(key), (20261201, 'POS', 955));
      expect(NoteKeys.parseLesson('S:POS'), isNull);
    });

    test('holidays parse from getHolidays and contain their end day', () {
      final h = UntisHoliday.fromJson(const {
        'id': 4,
        'name': 'WF',
        'longName': 'Weihnachtsferien',
        'startDate': 20261224,
        'endDate': 20270106,
      });
      expect(h.name, 'Weihnachtsferien');
      expect(h.contains(DateTime(2027, 1, 6)), isTrue);
      expect(h.contains(DateTime(2027, 1, 7)), isFalse);
    });
  });

  group('planner logic', () {
    test('study days are spread evenly and end the day before the exam', () {
      final days = PlannerLogic.studyDays(DateTime(2026, 12, 1, 15), DateTime(2026, 12, 9), sessions: 4);
      expect(days, [DateTime(2026, 12, 2), DateTime(2026, 12, 4), DateTime(2026, 12, 6), DateTime(2026, 12, 8)]);
      expect(PlannerLogic.studyDays(DateTime(2026, 12, 8), DateTime(2026, 12, 9)), [DateTime(2026, 12, 8)]);
      expect(PlannerLogic.studyDays(DateTime(2026, 12, 9), DateTime(2026, 12, 9)), isEmpty);
      // Never more sessions than days.
      expect(PlannerLogic.studyDays(DateTime(2026, 12, 7), DateTime(2026, 12, 9), sessions: 6), hasLength(2));
    });

    test('study plan links its steps to the exam', () {
      var n = 0;
      final plan = PlannerLogic.studyPlan(
        exam: const UntisExam(
            id: 77, name: 'SA', date: 20261209, startTime: 800, endTime: 950, subject: 'AM', text: 'Kap. 4'),
        today: DateTime(2026, 12, 1),
        sessions: 3,
        newId: () => 'id${n++}',
        title: (step, total) => '$step/$total',
      );
      expect(plan.map((t) => t.title), ['1/3', '2/3', '3/3']);
      expect(plan.every((t) => t.examId == 77 && t.subject == 'AM' && t.note == 'Kap. 4'), isTrue);
      expect(plan.last.due, DateTime(2026, 12, 8));
    });

    test('sorting: open by due date (undated last), then recently done', () {
      final c = DateTime(2026, 12, 1);
      final todos = [
        TodoItem(id: 'undated', title: '', createdAt: c),
        TodoItem(id: 'done-old', title: '', createdAt: c, done: true, doneAt: DateTime(2026, 12, 2)),
        TodoItem(id: 'late', title: '', createdAt: c, due: DateTime(2026, 12, 10)),
        TodoItem(id: 'done-new', title: '', createdAt: c, done: true, doneAt: DateTime(2026, 12, 3)),
        TodoItem(id: 'soon', title: '', createdAt: c, due: DateTime(2026, 12, 4)),
      ];
      expect(PlannerLogic.sortTodos(todos).map((t) => t.id), ['soon', 'late', 'undated', 'done-new', 'done-old']);
    });

    test('school days until the holidays skip weekends and holidays', () {
      // Mon 14 Dec → Thu 24 Dec: 14–18 and 21–23 = 8 school days.
      expect(PlannerLogic.schoolDaysBetween(DateTime(2026, 12, 14), _holiday.start, const [_holiday]), 8);
      expect(PlannerLogic.currentOrNextHoliday(DateTime(2026, 12, 30), const [_holiday]), _holiday);
      expect(PlannerLogic.currentOrNextHoliday(DateTime(2027, 1, 7), const [_holiday]), isNull);
      expect(PlannerLogic.holidayOn(DateTime(2026, 12, 28), const [_holiday]), _holiday);
    });

    test('absence hours skip holidays', () {
      const absence = UntisAbsence(id: 1, startDate: 20261221, endDate: 20261228, startTime: 0, endTime: 2359);
      final withHolidays = AbsenceStats.lessonUnits(absence, const [], holidays: const [_holiday]);
      final without = AbsenceStats.lessonUnits(absence, const []);
      // Mon 21 – Mon 28 Dec: 6 weekdays; only 21–23 Dec are school days.
      expect(withHolidays, lessThan(without));
      expect(withHolidays, without ~/ 2);
    });
  });

  group('grades from exams', () {
    test('parses marks with + and -', () {
      expect(UntisGrade.parseMark('2'), 2);
      expect(UntisGrade.parseMark('2,5'), 2.5);
      expect(UntisGrade.parseMark('2+'), 1.75);
      expect(UntisGrade.parseMark('3-'), 3.25);
      expect(UntisGrade.parseMark('nb'), isNull);
      expect(UntisGrade.parseMark('7'), isNull);
    });

    test('reads the exam grade from withGrades=true and keeps it in the cache', () {
      final exam = UntisExam.fromJson(const {
        'id': 5,
        'name': '1. SA',
        'examDate': 20261120,
        'subject': 'AM',
        'grade': {'mark': {'name': '2'}},
      });
      expect(exam.grade, '2');
      expect(UntisExam.fromJson(exam.toJson()).grade, '2');
      final grade = UntisGrade.fromExam(exam)!;
      expect(grade.subject, 'AM');
      expect(grade.grade, 2);
      expect(UntisExam.fromJson(const {'id': 6, 'grade': ''}).grade, '');
    });
  });

  group('client', () {
    WebUntisClient client(http.Client http) {
      final c = WebUntisClient(httpClient: http);
      c.session = const UntisSession(
        server: 'example.webuntis.com',
        school: 'demo',
        username: 'max',
        sessionId: 'sid',
        personId: 42,
        personType: 5,
        klasseId: 7,
      );
      return c;
    }

    test('homework keeps teacher, remark and attachments', () async {
      final api = client(MockClient((request) async {
        return http.Response(
          jsonEncode({
            'data': {
              'homeworks': [
                {
                  'id': 11,
                  'lessonId': 3,
                  'date': 20261201,
                  'dueDate': 20261203,
                  'text': 'Seite 12',
                  'remark': 'Heft mitnehmen',
                  'completed': false,
                  'attachments': [
                    {'id': 1, 'name': 'Blatt.pdf', 'src': 'https://example.org/blatt.pdf'},
                  ],
                },
              ],
              'lessons': [
                {'id': 3, 'subject': 'D'},
              ],
              'records': [
                {'homeworkId': 11, 'teacherId': 8},
              ],
              'teachers': [
                {'id': 8, 'name': 'HUB'},
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }));
      final hw = (await api.getHomeworks(DateTime(2026, 12, 1), DateTime(2026, 12, 5))).single;
      expect(hw.subject, 'D');
      expect(hw.teacher, 'HUB');
      expect(hw.remark, 'Heft mitnehmen');
      expect(hw.attachments.single.url, 'https://example.org/blatt.pdf');
      final back = UntisHomework.fromJson(hw.toJson());
      expect(back.teacher, 'HUB');
      expect(back.attachments.single.name, 'Blatt.pdf');
    });

    test('news of the day reads messagesOfDay', () async {
      late Uri seen;
      final api = client(MockClient((request) async {
        seen = request.url;
        return http.Response(
          jsonEncode({
            'data': {
              'messagesOfDay': [
                {'id': 1, 'subject': 'Info', 'text': '<p>Bibliothek zu</p>'},
                {'id': 2, 'subject': '', 'text': ''},
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }));
      final news = await api.getNews(DateTime(2026, 12, 1));
      expect(seen.path, '/WebUntis/api/public/news/newsWidgetData');
      expect(seen.queryParameters['date'], '20261201');
      expect(news.single.subject, 'Info');
    });

    test('lesson topic from the calendar API', () async {
      late Uri seen;
      final api = client(MockClient((request) async {
        seen = request.url;
        return http.Response(
          jsonEncode({
            'calendarEntries': [
              {
                'teachingContent': 'Integralrechnung',
                'homeworks': [
                  {'text': 'Bsp. 4', 'remark': 'bis Freitag'},
                ],
                'attachments': [],
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }));
      const lesson = UntisLesson(id: 1, date: 20261201, startTime: 800, endTime: 850);
      final info = await api.getLessonExtraInfo(lesson);
      expect(seen.queryParameters['elementId'], '42');
      expect(seen.queryParameters['startDateTime'], '2026-12-01T08:00:00');
      expect(info.topic, 'Integralrechnung');
      expect(info.homework.single, 'Bsp. 4 – bis Freitag');
    });
  });

  group('planner store', () {
    test('persists per profile and survives "clear cache"', () async {
      SharedPreferences.setMockInitialValues({});
      final cache = LocalCache();
      final store = PlannerStore(cache: cache, clock: () => DateTime(2026, 12, 1, 10));
      await store.load('p1', persist: true);
      await store.upsertTodo(TodoItem(id: store.newId(), title: 'A', createdAt: DateTime(2026, 12, 1)));
      await store.setHomeworkDone(5, true);
      await store.setNote('S:POS', '  Gruppe B  ');
      await cache.clearDataSnapshots('p1');

      final again = PlannerStore(cache: cache);
      await again.load('p1', persist: true);
      expect(again.todos.single.title, 'A');
      expect(again.isHomeworkDone(const UntisHomework(id: 5, date: 0, dueDate: 0)), isTrue);
      expect(again.note('S:POS'), 'Gruppe B');

      final other = PlannerStore(cache: cache);
      await other.load('p2', persist: true);
      expect(other.todos, isEmpty);
    });

    test('ticking every checklist item completes the task', () async {
      SharedPreferences.setMockInitialValues({});
      final store = PlannerStore(cache: LocalCache(), clock: () => DateTime(2026, 12, 1));
      await store.load('p', persist: false);
      await store.upsertTodo(TodoItem(
        id: 't',
        title: 'T',
        createdAt: DateTime(2026, 12, 1),
        checklist: const [ChecklistItem(text: 'a'), ChecklistItem(text: 'b', done: true)],
      ));
      await store.toggleChecklistItem('t', 0);
      expect(store.todos.single.done, isTrue);
      await store.toggleChecklistItem('t', 1);
      expect(store.todos.single.done, isFalse);
      await store.setNote('L:1:A:800', '   ');
      expect(store.data.notes, isEmpty);
    });
  });

  group('demo profile', () {
    test('has holidays, news, homework details, exam grades and sample to-dos', () async {
      final controller = await demoController(mondayMorning);
      addTearDown(controller.dispose);
      expect(controller.holidays, isNotEmpty);
      expect(controller.nextHoliday, isNotNull);
      expect(controller.todayNews, isNotEmpty);
      expect(controller.planner.todos, isNotEmpty);
      expect(controller.homeworks.any((h) => h.teacher.isNotEmpty), isTrue);
      // The graded demo exam fills the grade book.
      expect(
        controller.gradeBook.entries.any((e) => e.examId == 9001 && e.actualGrade == 2),
        isTrue,
      );
      // No lessons during the demo holiday.
      final holiday = controller.nextHoliday!;
      final monday = holiday.start.add(Duration(days: 8 - holiday.start.weekday));
      await controller.loadWeek(monday);
      expect(controller.lessonsForWeek(monday), isEmpty);
      final info = await controller.lessonExtraInfo(controller.todayLessons.firstWhere((l) => l.subjectKey == 'AM'));
      expect(info?.topic, contains('Integral'));
    });
  });

  group('planner UI', () {
    testWidgets('adds a task, ticks it off and creates a study plan', (tester) async {
      setWindowSize(tester, const Size(420, 900));
      final controller = await tester.runAsync(() => demoController(mondayMorning));
      addTearDown(controller!.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      await tester.pumpWidget(screenApp(controller, const TasksScreen(), ticker: ticker));
      await tester.pumpAndSettle();

      expect(find.text('Meine (2)'), findsOneWidget);
      await tester.tap(find.text('Neue Aufgabe').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Titel'), 'Mathe-Hefte kaufen');
      await tester.ensureVisible(find.text('Speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Mathe-Hefte kaufen'), findsOneWidget);
      expect(find.text('Meine (3)'), findsOneWidget);

      final tile = find.ancestor(of: find.text('Mathe-Hefte kaufen'), matching: find.byType(TodoTile));
      await tester.tap(find.descendant(of: tile, matching: find.byType(Checkbox)));
      await tester.pumpAndSettle();
      expect(controller.planner.todos.firstWhere((t) => t.title == 'Mathe-Hefte kaufen').done, isTrue);

      // Exams tab: study plan for the upcoming Schularbeit.
      await tester.tap(find.textContaining('Prüfungen ('));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lernplan erstellen').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Lernplan erstellen'));
      await tester.pumpAndSettle();
      expect(controller.planner.data.todos.where((t) => t.examId != null), isNotEmpty);
    });
  });
}
