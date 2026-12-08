import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/backup_codec.dart';
import 'package:units/core/services/csv_export.dart';
import 'package:units/core/services/grade_calculator.dart';
import 'package:units/core/services/search_index.dart';
import 'package:units/core/time/now_ticker.dart';

import 'support/harness.dart';

const _mayer = UntisEntity(id: 31, name: 'MAY', longName: 'Prof. Mag. Mayer', type: 2);
const _room = UntisEntity(id: 7, name: '2.14', longName: 'Physiksaal', type: 4);
const _math = UntisEntity(id: 3, name: 'AM', longName: 'Angewandte Mathematik', type: 3);

GradeEntry _entry(String id, String subject, GradeCategory category, {double? estimate, double? actual, String title = ''}) =>
    GradeEntry(
      id: id,
      subject: subject,
      date: DateTime(2026, 10, int.parse(id.replaceAll(RegExp('[^0-9]'), '').padLeft(1, '1'))),
      category: category,
      title: title,
      estimateGrade: estimate,
      actualGrade: actual,
    );

void main() {
  group('search index', () {
    test('normalizes umlauts and accents', () {
      expect(SearchIndex.normalize('Größe Übung Café'), 'grosse ubung cafe');
    });

    test('ranks exact > prefix > word start > substring and needs every word', () {
      expect(SearchIndex.score('am', ['AM']), greaterThan(SearchIndex.score('am', ['AMx'])));
      expect(SearchIndex.score('mat', ['Mathe']), greaterThan(SearchIndex.score('mat', ['Ang. Mathe'])));
      expect(SearchIndex.score('mat', ['Ang. Mathe']), greaterThan(SearchIndex.score('ath', ['Mathe'])));
      expect(SearchIndex.score('mathe hefte', ['Mathe-Hefte kaufen']), greaterThan(0));
      expect(SearchIndex.score('mathe deutsch', ['Mathe-Hefte kaufen']), 0);
      // The first field weighs more than later ones.
      expect(SearchIndex.score('mayer', ['Mayer', '']), greaterThan(SearchIndex.score('mayer', ['', 'Mayer'])));
    });

    final sources = SearchSources(
      master: const MasterData(teachers: [_mayer], rooms: [_room], subjects: [_math]),
      subjectNames: const {'AM': 'Angewandte Mathematik'},
      todos: [
        TodoItem(id: 't1', title: 'Mathe lernen', subject: 'AM', createdAt: DateTime(2026, 11, 1)),
        TodoItem(id: 't2', title: 'Mathe Hefte', createdAt: DateTime(2026, 11, 1), done: true),
      ],
      messages: [
        UntisMessage(id: 2, subject: 'Elternsprechtag', sender: 'Direktion', body: '<p>Am Freitag</p>', sentDateTime: DateTime(2026, 11, 1)),
      ],
      notes: const {'L:20261130:AM:800': 'Integrale wiederholen', 'S:AM': 'Formelheft mitnehmen'},
      grades: [_entry('g1', 'AM', GradeCategory.test, title: 'Integral-Test', actual: 2)],
      shortcuts: const [SearchShortcut(title: 'Darstellung', route: '/settings', keywords: 'theme dunkel hell')],
    );

    test('finds teachers, rooms, messages, notes, grades and settings with routes', () {
      final teacher = SearchIndex.search('mayer', sources).single;
      expect(teacher.kind, SearchKind.teacher);
      expect(teacher.route, '/filter');
      expect(teacher.entity?.id, 31);
      expect(teacher.title, 'Prof. Mag. Mayer (MAY)');

      expect(SearchIndex.search('physik', sources).single.entity?.type, 4);
      final message = SearchIndex.search('elternsprechtag', sources).single;
      expect(message.route, '/messages?id=2');
      // Message bodies are searched without their HTML tags.
      expect(SearchIndex.search('freitag', sources).single.kind, SearchKind.message);

      final note = SearchIndex.search('integrale', sources).firstWhere((h) => h.kind == SearchKind.note);
      expect(note.route, '/timetable?date=20261130');
      expect(SearchIndex.search('formelheft', sources).single.route, '/timetable');
      expect(SearchIndex.search('integral-test', sources).first.kind, SearchKind.grade);
      expect(SearchIndex.search('dunkel', sources).single.route, '/settings');
    });

    test('prefers open to-dos and caps every group', () {
      final hits = SearchIndex.search('mathe', sources);
      final todos = hits.where((h) => h.kind == SearchKind.todo).toList();
      expect(todos.first.id, 't1');
      // Subject long names are searchable too.
      expect(hits.any((h) => h.kind == SearchKind.subject), isTrue);

      final many = SearchSources(
        master: MasterData(teachers: [
          for (var i = 0; i < 20; i++) UntisEntity(id: i, name: 'T$i', longName: 'Prof. Muster $i', type: 2),
        ]),
      );
      expect(SearchIndex.search('muster', many, perKind: 6), hasLength(6));
      expect(SearchIndex.search('   ', sources), isEmpty);
    });

    test('finds Eduvidual assignments under the homework, with their subject', () {
      final hits = SearchIndex.search(
        'netzwerkplan',
        const SearchSources(
          subjectNames: {'NSCS': 'Netzwerksysteme'},
          assignments: [
            EduvidualAssignment(cmid: 9, courseId: 2, courseName: 'SJ 26/27 5B NSCS', name: 'Netzwerkplan zeichnen'),
          ],
        ),
      );
      expect(hits.single.kind, SearchKind.homework);
      expect(hits.single.route, '/tasks?tab=homework');
      expect(hits.single.subtitle, contains('Netzwerksysteme'));
      expect(
        SearchIndex.search('netzwerksysteme', const SearchSources(
          subjectNames: {'NSCS': 'Netzwerksysteme'},
          assignments: [EduvidualAssignment(cmid: 9, courseId: 2, courseName: 'SJ 26/27 5B NSCS', name: 'Plan')],
        )).where((h) => h.kind == SearchKind.homework),
        hasLength(1),
        reason: 'the subject name finds the assignment',
      );
    });

    test('a file name finds the materials of its subject', () {
      const sources = SearchSources(materials: [
        (title: 'Skriptum', fileName: 'normalformen.pdf', subject: 'Datenbanken (DBI)', route: '/tasks?tab=docs&subject=DBI'),
        (title: 'Laborblatt', fileName: 'labor.pdf', subject: 'Datenbanken (DBI)', route: '/tasks?tab=docs&subject=DBI'),
      ]);
      final hit = SearchIndex.search('normalform', sources).single;
      expect(hit.kind, SearchKind.material);
      expect(hit.title, 'Skriptum');
      expect(hit.subtitle, 'Datenbanken (DBI)');
      expect(hit.route, '/tasks?tab=docs&subject=DBI');
      expect(SearchIndex.search('laborblatt', sources).single.title, 'Laborblatt', reason: 'the title as well');
      expect(SearchIndex.search('datenbanken', sources), isEmpty, reason: 'not every file of a subject');
    });

    test('groups by best hit', () {
      final groups = SearchIndex.grouped(SearchIndex.search('am', sources));
      expect(groups.first.$1, SearchKind.subject);
      expect(groups.map((g) => g.$1).toSet(), hasLength(groups.length));
    });
  });

  group('home and start tab settings', () {
    test('home order keeps known ids, drops unknown and appends new cards', () {
      expect(
        UserSettings.homeOrder(['news', 'bogus', 'now', 'news']),
        ['news', 'now', ...UserSettings.homeCardIds.where((id) => id != 'news' && id != 'now')],
      );
      expect(UserSettings.homeOrder(null), UserSettings.homeCardIds);
    });

    test('round-trips order, hidden cards and new start tabs', () {
      final settings = const UserSettings().copyWith(
        homeCardOrder: ['holidays', 'now'],
        homeHiddenCards: ['messages', 'nope'],
        startTab: '/tasks',
      );
      final restored = UserSettings.fromJson(jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>);
      expect(restored.homeCardOrder.take(2), ['holidays', 'now']);
      expect(restored.homeCardOrder, hasLength(UserSettings.homeCardIds.length));
      expect(restored.homeHiddenCards, ['messages']);
      expect(restored.visibleHomeCards, isNot(contains('messages')));
      expect(restored.startTab, '/tasks');
      expect(UserSettings.startTabs, containsAll(['/tasks', '/messages', '/filter']));
    });
  });

  group('backup', () {
    final book = GradeBook(
      entries: [_entry('g1', 'AM', GradeCategory.test, estimate: 2, actual: 3)],
      targetGrades: const {'AM': 2},
    );
    final planner = PlannerData(
      todos: [TodoItem(id: 't1', title: 'Lernen', createdAt: DateTime(2026, 11, 1))],
      notes: const {'S:AM': 'Formelheft'},
      homeworkDone: const {5},
    );

    test('round-trips grade book and planner', () {
      final json = BackupCodec.encode(gradeBook: book, planner: planner, now: DateTime(2026, 12, 1));
      expect(jsonDecode(json)['format'], 'units-backup');
      final contents = BackupCodec.decode(json);
      expect(contents.gradeBook!.entries.single.actualGrade, 3);
      expect(contents.gradeBook!.targetGrades, {'AM': 2});
      expect(contents.planner!.todos.single.title, 'Lernen');
      expect(contents.planner!.notes, {'S:AM': 'Formelheft'});
      expect(contents.planner!.homeworkDone, {5});
      expect(contents.itemCount, 3);
    });

    test('reads the old grades export, a bare grade book and a BOM', () {
      final old = jsonEncode({'format': 'units-grades', 'version': 1, 'gradeBook': book.toJson()});
      expect(BackupCodec.decode(old).gradeBook!.entries, hasLength(1));
      expect(BackupCodec.decode(old).planner, isNull);
      expect(BackupCodec.decode('\uFEFF${jsonEncode(book.toJson())}').gradeBook!.entries, hasLength(1));
    });

    test('rejects anything else', () {
      expect(() => BackupCodec.decode('nope'), throwsFormatException);
      expect(() => BackupCodec.decode('[1,2]'), throwsFormatException);
      expect(() => BackupCodec.decode('{"foo":1}'), throwsFormatException);
      expect(() => BackupCodec.decode('{"gradeBook":{"x":1}}'), throwsFormatException);
    });

    test('merges: imported items win, local ones stay', () {
      final local = PlannerData(
        todos: [
          TodoItem(id: 't1', title: 'Alt', createdAt: DateTime(2026, 10, 1)),
          TodoItem(id: 't9', title: 'Nur lokal', createdAt: DateTime(2026, 10, 1)),
        ],
        notes: const {'S:AM': 'alt', 'S:D': 'Deutsch'},
        homeworkDone: const {1},
      );
      final merged = BackupCodec.mergePlanner(local, planner);
      expect({for (final t in merged.todos) t.id: t.title}, {'t1': 'Lernen', 't9': 'Nur lokal'});
      expect(merged.notes, {'S:AM': 'Formelheft', 'S:D': 'Deutsch'});
      expect(merged.homeworkDone, {1, 5});

      final localBook = GradeBook(
        entries: [_entry('g2', 'D', GradeCategory.oral, actual: 1)],
        targetGrades: const {'D': 1},
      );
      final mergedBook = BackupCodec.mergeGrades(localBook, book);
      expect(mergedBook.entries.map((e) => e.id).toSet(), {'g1', 'g2'});
      expect(mergedBook.targetGrades, {'D': 1, 'AM': 2});
    });
  });

  group('csv export', () {
    test('quotes cells, uses ; with BOM and a localized decimal mark', () {
      final csv = CsvExport.table(['A', 'B'], [
        ['x;y', 'he said "hi"'],
        [1, null],
      ]);
      expect(csv.startsWith('\uFEFF'), isTrue);
      final lines = csv.substring(1).trim().split('\n');
      expect(lines, ['A;B', '"x;y";"he said ""hi"""', '1;']);

      final grades = CsvExport.grades(
        GradeBook(entries: [_entry('g1', 'AM', GradeCategory.test, title: 'Test 1', estimate: 2, actual: 3)]),
        header: 'Datum;Fach;Kategorie;Titel;Einschätzung;Ergebnis;Status'.split(';'),
        category: (e) => e.category.name,
        status: (_) => '',
      );
      expect(grades, contains('2026-10-01;AM;test;Test 1;2,00;3,00;'));
    });

    test('absences use dates, times, hours and excuse state', () {
      const absence = UntisAbsence(
        id: 1,
        startDate: 20261130,
        endDate: 20261130,
        startTime: 800,
        endTime: 940,
        reason: 'Krank',
        text: 'Fieber',
        isExcused: true,
        excuseStatus: 'entsch.',
      );
      final csv = CsvExport.absences(
        const [absence],
        header: 'Datum;Von;Bis;Bis Datum;Stunden;Grund;Notiz;Entschuldigt'.split(';'),
        hours: (_) => 2,
        yes: 'Ja',
        no: 'Nein',
      );
      expect(csv, contains('2026-11-30;08:00;09:40;2026-11-30;2;Krank;Fieber;Ja'));
    });
  });

  test('category averages: only graded entries, best first', () {
    final book = GradeBook(entries: [
      _entry('g1', 'AM', GradeCategory.test, actual: 3),
      _entry('g2', 'AM', GradeCategory.test, actual: 4),
      _entry('g3', 'D', GradeCategory.oral, actual: 1),
      _entry('g4', 'D', GradeCategory.homework),
    ]);
    final averages = GradeCalculator.categoryAverages(book);
    expect(averages.map((a) => a.$1), [GradeCategory.oral, GradeCategory.test]);
    expect(averages.last.$2, 3.5);
    expect(averages.last.$3, 2);
  });

  group('search UI', () {
    testWidgets('Ctrl+K opens the search and a teacher hit opens the filter', (tester) async {
      setWindowSize(tester, const Size(1280, 900));
      final controller = await tester.runAsync(() => demoController(mondayMorning));
      addTearDown(controller!.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      final router = appRouter(controller);
      addTearDown(router.dispose);
      await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
      await tester.pumpAndSettle();

      // The demo asks about the graded exam first; shortcuts wait for it.
      if (find.byType(BottomSheet).evaluate().isNotEmpty) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(find.text('Schnellzugriff'), findsNothing);
        await tester.tapAt(const Offset(640, 20));
        await tester.pumpAndSettle();
      }
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('Schnellzugriff'), findsOneWidget);

      await tester.enterText(find.byType(TextField).last, 'mayer');
      await tester.pumpAndSettle();
      expect(find.text('Prof. Mag. Mayer (MAY)'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.path, '/filter');
    });
  });
}
