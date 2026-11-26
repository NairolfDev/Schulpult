import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/home/bento_home_screen.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/features/timetable/timetable_screen.dart';
import 'package:units/state/app_controller.dart';

Future<AppController> _createSeededController({
  List<UntisLesson>? todayLessons,
  List<UntisLesson>? weekLessons,
  List<UntisAbsence>? absences,
  List<UntisExam>? exams,
  List<UntisHomework>? homeworks,
  List<UntisMessage>? messages,
}) async {
  final sampleToday = todayLessons ??
      [
        const UntisLesson(
          id: 1,
          date: 20261125,
          startTime: 800,
          endTime: 850,
          subjects: [
            UntisEntity(id: 10, name: 'D', longName: 'Deutsch', type: 3),
          ],
          teachers: [
            UntisEntity(id: 20, name: 'HUB', longName: 'Prof. Huber', type: 2),
          ],
          rooms: [
            UntisEntity(id: 30, name: '204', longName: 'Raum 204', type: 4),
          ],
          classes: [UntisEntity(id: 10, name: '4AHIF', type: 1)],
          code: 'cancelled',
          substText: 'Entfällt wegen Exkursion',
          info: 'Selbststudium',
        ),
        const UntisLesson(
          id: 2,
          date: 20261125,
          startTime: 855,
          endTime: 945,
          subjects: [
            UntisEntity(
              id: 11,
              name: 'AM',
              longName: 'Angewandte Mathematik',
              type: 3,
            ),
          ],
          teachers: [
            UntisEntity(id: 21, name: 'MAY', longName: 'Prof. Mayer', type: 2),
          ],
          rooms: [
            UntisEntity(id: 31, name: '112', longName: 'Raum 112', type: 4),
          ],
          classes: [UntisEntity(id: 10, name: '4AHIF', type: 1)],
        ),
        const UntisLesson(
          id: 3,
          date: 20261125,
          startTime: 1000,
          endTime: 1050,
          subjects: [
            UntisEntity(
              id: 12,
              name: 'POS',
              longName: 'Programmieren & Software Engineering',
              type: 3,
            ),
          ],
          teachers: [
            UntisEntity(id: 22, name: 'GRU', longName: 'Prof. Gruber', type: 2),
          ],
          rooms: [
            UntisEntity(id: 32, name: 'EDV1', longName: 'EDV-Saal 1', type: 4),
          ],
          classes: [UntisEntity(id: 10, name: '4AHIF', type: 1)],
          code: 'irregular',
          substText: 'Vertretung durch GRU',
          lessonText: 'REST APIs',
          info: 'Laptop mitnehmen',
        ),
        const UntisLesson(
          id: 4,
          date: 20261125,
          startTime: 1055,
          endTime: 1145,
          subjects: [
            UntisEntity(id: 13, name: 'E', longName: 'Englisch', type: 3),
          ],
          teachers: [
            UntisEntity(id: 23, name: 'SMI', longName: 'Prof. Smith', type: 2),
          ],
          rooms: [
            UntisEntity(id: 33, name: '301', longName: 'Raum 301', type: 4),
          ],
          classes: [UntisEntity(id: 10, name: '4AHIF', type: 1)],
          lstype: 'exam',
        ),
      ];

  final sampleWeek = weekLessons ??
      [
        const UntisLesson(
          id: 101,
          date: 20261123,
          startTime: 800,
          endTime: 850,
          subjects: [UntisEntity(id: 14, name: 'DBI', type: 3)],
          teachers: [UntisEntity(id: 24, name: 'WEB', type: 2)],
          rooms: [UntisEntity(id: 34, name: 'EDV2', type: 4)],
          classes: [UntisEntity(id: 10, name: '4AHIF', type: 1)],
        ),
        ...sampleToday,
      ];

  final sampleAbsences = absences ??
      [
        UntisAbsence(
          id: 1,
          startDate: 20261123,
          endDate: 20261123,
          startTime: 800,
          endTime: 1050,
          reason: 'Krankheit',
          isExcused: false,
          deadline: DateTime(2026, 11, 28),
        ),
        UntisAbsence(
          id: 2,
          startDate: 20261124,
          endDate: 20261124,
          startTime: 800,
          endTime: 850,
          reason: 'Verspätung',
          isExcused: false,
          deadline: DateTime(2026, 12, 1),
        ),
        const UntisAbsence(
          id: 3,
          startDate: 20261118,
          endDate: 20261118,
          startTime: 800,
          endTime: 945,
          reason: 'Arzttermin',
          isExcused: true,
        ),
      ];

  final sampleExams = exams ??
      const [
        UntisExam(
          id: 1,
          name: '2. Schularbeit',
          date: 20261127,
          startTime: 800,
          endTime: 945,
          subject: 'AM',
        ),
      ];

  final sampleHomeworks = homeworks ??
      const [
        UntisHomework(
          id: 1,
          date: 20261124,
          dueDate: 20261126,
          subject: 'POS',
          text: 'Async Client fertigstellen',
        ),
        UntisHomework(
          id: 2,
          date: 20261125,
          dueDate: 20261130,
          subject: 'DBI',
          text: 'ER-Diagramm abgeben',
        ),
      ];

  final sampleMessages = messages ??
      [
        UntisMessage(
          id: 1,
          subject: 'Exkursion nächste Woche',
          sender: 'Direktion',
          sentDateTime: DateTime(2026, 11, 25, 8, 15),
          body: 'Treffpunkt um 07:45 Uhr vor dem Haupteingang.',
          isRead: false,
        ),
      ];

  final session = const UntisSession(
    server: 'htbla-grieskirchen.webuntis.com',
    school: 'htbla-grieskirchen',
    username: 'max.mustermann',
    sessionId: 'sid-test',
    personId: 101,
    personType: 5,
    klasseId: 10,
  );

  final masterData = const MasterData(
    klassen: [UntisEntity(id: 10, name: '4AHIF', type: 1)],
  );

  SharedPreferences.setMockInitialValues({
    'units_snapshot_session': jsonEncode(session.toJson()),
    'units_snapshot_master_data': jsonEncode(masterData.toJson()),
    'units_snapshot_week_lessons': jsonEncode({
      'weekStart': DateTime(2026, 11, 23).toIso8601String(),
      'items': sampleWeek.map((e) => e.toJson()).toList(),
    }),
    'units_snapshot_today_lessons': jsonEncode({
      'date': 20261125,
      'items': sampleToday.map((e) => e.toJson()).toList(),
    }),
    'units_snapshot_absences': jsonEncode({
      'items': sampleAbsences.map((e) => e.toJson()).toList(),
    }),
    'units_snapshot_exams': jsonEncode({
      'items': sampleExams.map((e) => e.toJson()).toList(),
    }),
    'units_snapshot_homeworks': jsonEncode({
      'items': sampleHomeworks.map((e) => e.toJson()).toList(),
    }),
    'units_snapshot_messages': jsonEncode({
      'items': sampleMessages.map((e) => e.toJson()).toList(),
    }),
    'units_snapshot_meta': jsonEncode({
      'lastSyncedAt': DateTime(2026, 11, 25, 9, 10).toIso8601String(),
      'permissionNotices': <String, String>{},
    }),
  });
  FlutterSecureStorage.setMockInitialValues({});

  final client = WebUntisClient(
    httpClient: MockClient((_) async => http.Response('Not found', 404)),
  );
  final controller = AppController(client: client, cache: LocalCache());
  await controller.initialize();
  return controller;
}

void main() {
  testWidgets(
    'BentoHomeScreen renders current lesson, open absences count, Schnelldruck, and no Guten Morgen',
    (WidgetTester tester) async {
      final controller = await _createSeededController();
      addTearDown(controller.dispose);

      final now = DateTime(2026, 11, 25, 9, 15);
      Uint8List? printedBytes;

      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: BentoHomeScreen(
                nowOverride: now,
                onPrintOverride: (bytes) async {
                  printedBytes = bytes;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Functional header without decorative greetings
      expect(find.text('Mi, 25. Nov · 4AHIF'), findsOneWidget);
      expect(find.text('Stand 09:10'), findsOneWidget);
      expect(find.textContaining('Guten Morgen'), findsNothing);

      // Hero card: live lesson + remaining time + progress bar
      expect(find.text('Jetzt'), findsOneWidget);
      expect(find.text('noch 30 min'), findsOneWidget);
      expect(find.text('AM'), findsWidgets);
      expect(find.text('Angewandte Mathematik'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      // Abwesenheiten card: open count, excused count, deadline, Schnelldruck & Melden
      expect(find.text('2 offen'), findsOneWidget);
      expect(find.text('Entschuldigt: 1'), findsOneWidget);
      expect(find.textContaining('Frist 28.11.'), findsOneWidget);
      expect(find.text('Schnelldruck'), findsOneWidget);
      expect(find.text('Melden'), findsOneWidget);

      // Today's lessons status glyphs
      expect(find.text('× Entfall'), findsOneWidget);
      expect(find.text('↕ Vertretung'), findsOneWidget);
      expect(find.text('★ Prüfung'), findsNWidgets(2));

      // Upcoming tasks & inbox preview
      expect(find.text('Prüfungen & Aufgaben'), findsOneWidget);
      expect(find.text('2. Schularbeit'), findsOneWidget);
      expect(find.text('1 ungelesen'), findsOneWidget);
      expect(find.text('Exkursion nächste Woche'), findsOneWidget);

      // Tap Schnelldruck -> opens 1-click reason quick-print sheet
      await tester.tap(find.text('Schnelldruck'));
      await tester.pumpAndSettle();

      expect(find.text('Entschuldigung drucken'), findsNWidgets(2));
      expect(find.text('Krankheit'), findsOneWidget);
      expect(find.text('Arzttermin'), findsOneWidget);
      expect(find.text('Privater Grund'), findsOneWidget);
      expect(find.text('Leer (gestrichelte Linie)'), findsOneWidget);

      await tester.tap(find.text('Arzttermin'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Entschuldigung drucken'));
      await tester.pumpAndSettle();

      expect(printedBytes, isNotNull);
      expect(printedBytes!.length, greaterThan(1000));
      expect(ascii.decode(printedBytes!.sublist(0, 5)), '%PDF-');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'BentoHomeScreen shows break countdown and school-over state accurately',
    (WidgetTester tester) async {
      final controller = await _createSeededController();
      addTearDown(controller.dispose);

      // Break at 09:50 (between AM ending 09:45 and POS starting 10:00)
      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: BentoHomeScreen(nowOverride: DateTime(2026, 11, 25, 9, 50)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nächste Stunde'), findsOneWidget);
      expect(find.text('Pause · noch 10 min'), findsOneWidget);

      // School over at 13:00
      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: BentoHomeScreen(nowOverride: DateTime(2026, 11, 25, 13, 0)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Keine weiteren Stunden heute'), findsOneWidget);
    },
  );

  testWidgets(
    'Review Focus #5: BentoHomeScreen and TimetableScreen have zero overflow at 360x740 with TextScaler.linear(1.6)',
    (WidgetTester tester) async {
      final controller = await _createSeededController();
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 11, 25, 9, 15);

      // 1) BentoHomeScreen at 360x740, TextScaler 1.6
      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 740),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Scaffold(
                body: BentoHomeScreen(nowOverride: now),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      // 2) TimetableScreen (Day mode default < 700px) at 360x740, TextScaler 1.6
      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 740),
                textScaler: TextScaler.linear(1.6),
              ),
              child: Scaffold(
                body: TimetableScreen(nowOverride: now),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      // 3) Toggle to Week mode on 360x740 at TextScaler 1.6
      await tester.tap(find.text('Woche'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TimetableScreen displays cancelled lesson with × / Entfall, live time-rail, and opens lesson detail on tap',
    (WidgetTester tester) async {
      final controller = await _createSeededController();
      addTearDown(controller.dispose);

      // Mobile width (< 700px) so Day mode & ModalBottomSheet are exercised directly.
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 11, 25, 9, 15);
      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: TimetableScreen(nowOverride: now),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify status glyphs/labels and live time-rail
      expect(find.text('Tag'), findsOneWidget);
      expect(find.text('Woche'), findsOneWidget);
      expect(find.text('Heute'), findsOneWidget);
      expect(find.byKey(const Key('live_time_rail')), findsOneWidget);

      expect(find.text('D'), findsOneWidget);
      expect(find.textContaining('×'), findsWidgets);
      expect(find.text('× Entfall'), findsOneWidget);

      final cancelledText = tester.widget<Text>(find.text('D'));
      expect(cancelledText.style?.decoration, TextDecoration.lineThrough);

      // Tap POS irregular lesson to open detail modal bottom sheet
      await tester.tap(find.text('POS'));
      await tester.pumpAndSettle();

      expect(
        find.text('Programmieren & Software Engineering'),
        findsOneWidget,
      );
      expect(find.text('Prof. Gruber'), findsOneWidget);
      expect(find.text('EDV-Saal 1'), findsOneWidget);
      expect(find.text('4AHIF'), findsOneWidget);
      expect(find.text('Vertretung durch GRU'), findsOneWidget);
      expect(find.text('REST APIs'), findsOneWidget);
      expect(find.text('Laptop mitnehmen'), findsOneWidget);
    },
  );
}
