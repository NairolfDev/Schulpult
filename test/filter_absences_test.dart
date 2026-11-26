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
import 'package:units/features/absences/absences_screen.dart';
import 'package:units/features/filter/filter_screen.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/state/app_controller.dart';

http.Response _json(Object body, {int statusCode = 200}) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: const {'content-type': 'application/json'},
  );
}

Future<AppController> _createSeededController({
  MasterData? masterData,
  List<UntisLesson> schoolDayLessons = const [],
  List<UntisAbsence> absences = const [],
  Map<String, String> permissionNotices = const {},
  http.Client? httpClient,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});

  const session = UntisSession(
    server: 'htbla-grieskirchen.webuntis.com',
    school: 'htbla-grieskirchen',
    username: 'max.mustermann',
    sessionId: 'sess-123',
    personId: 42,
    personType: 5,
    klasseId: 10,
  );

  final cache = LocalCache();
  await cache.saveSnapshot('session', session.toJson());
  await cache.saveSnapshot(
    'master_data',
    (masterData ?? const MasterData()).toJson(),
  );
  if (schoolDayLessons.isNotEmpty) {
    await cache.saveSnapshot('school_day_lessons', {
      'date': 20261125,
      'items': schoolDayLessons.map((e) => e.toJson()).toList(growable: false),
    });
  }
  await cache.saveSnapshot('absences', {
    'items': absences.map((e) => e.toJson()).toList(growable: false),
  });
  if (permissionNotices.isNotEmpty) {
    await cache.saveSnapshot('meta', {
      'permissionNotices': permissionNotices,
    });
  }

  final client = WebUntisClient(
    httpClient: httpClient ?? MockClient((_) async => _json({'result': []})),
  );
  client.restoreSession(session);

  final controller = AppController(client: client, cache: cache);
  await controller.initialize();
  return controller;
}

void main() {
  group('FilterScreen', () {
    final sampleMasterData = MasterData(
      teachers: const [
        UntisEntity(id: 1, name: 'GRU', longName: 'Mag. Gruber', type: 2),
        UntisEntity(id: 2, name: 'MEY', longName: 'DI Meyer', type: 2),
      ],
      klassen: const [
        UntisEntity(id: 10, name: '4AHIF', longName: '4AHIF Informatik', type: 1),
      ],
      rooms: const [
        UntisEntity(id: 100, name: 'E04', longName: 'EDV-Saal 04', type: 4),
        UntisEntity(id: 101, name: 'B12', longName: 'Klassenraum B12', type: 4),
        UntisEntity(id: 102, name: 'LAB1', longName: 'Labor 1', type: 4),
      ],
      subjects: const [
        UntisEntity(id: 200, name: 'POS', longName: 'Programmieren', type: 3),
      ],
      timegrid: const [
        TimegridSlot(name: '1', startTime: 800, endTime: 850),
        TimegridSlot(name: '2', startTime: 855, endTime: 945),
        TimegridSlot(name: '3', startTime: 1000, endTime: 1050),
      ],
    );

    final sampleDayLessons = [
      const UntisLesson(
        id: 500,
        date: 20261125,
        startTime: 800,
        endTime: 850,
        subjects: [UntisEntity(id: 200, name: 'POS', type: 3)],
        teachers: [UntisEntity(id: 1, name: 'GRU', type: 2)],
        rooms: [UntisEntity(id: 100, name: 'E04', type: 4)],
        classes: [UntisEntity(id: 10, name: '4AHIF', type: 1)],
      ),
      const UntisLesson(
        id: 501,
        date: 20261125,
        startTime: 1000,
        endTime: 1050,
        subjects: [UntisEntity(id: 200, name: 'POS', type: 3)],
        teachers: [UntisEntity(id: 2, name: 'MEY', type: 2)],
        rooms: [UntisEntity(id: 101, name: 'B12', type: 4)],
        classes: [UntisEntity(id: 10, name: '4AHIF', type: 1)],
      ),
    ];

    testWidgets(
      'switches between Stundenplan-Filter, Freie Räume, and Lehrer-Finder and filters free rooms',
      (WidgetTester tester) async {
        final mockClient = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final method = body['method'] as String?;
          if (method == 'getTimetable') {
            return _json({
              'jsonrpc': '2.0',
              'id': body['id'],
              'result': [
                {
                  'id': 901,
                  'date': 20261125,
                  'startTime': 800,
                  'endTime': 850,
                  'su': [
                    {'id': 200, 'name': 'POS'},
                  ],
                  'te': [
                    {'id': 1, 'name': 'GRU'},
                  ],
                  'ro': [
                    {'id': 100, 'name': 'E04'},
                  ],
                  'kl': [
                    {'id': 10, 'name': '4AHIF'},
                  ],
                  'code': 'cancelled',
                },
              ],
            });
          }
          return _json({'jsonrpc': '2.0', 'id': body['id'], 'result': []});
        });

        final controller = await _createSeededController(
          masterData: sampleMasterData,
          schoolDayLessons: sampleDayLessons,
          httpClient: mockClient,
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          AppScope(
            controller: controller,
            child: MaterialApp(
              theme: AppTheme.light,
              home: FilterScreen(
                nowOverride: DateTime(2026, 11, 25, 8, 20),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Mode 1: Stundenplan-Filter shows entity chips and teachers.
        expect(find.text('Stundenplan-Filter'), findsOneWidget);
        expect(find.text('Freie Räume'), findsOneWidget);
        expect(find.text('Lehrer-Finder'), findsOneWidget);
        expect(find.text('GRU'), findsOneWidget);

        // Selecting a teacher loads its filtered timetable with status glyph.
        await tester.tap(find.text('GRU'));
        await tester.pumpAndSettle();
        expect(find.text('× Entfall'), findsOneWidget);

        // Switch to Freie Räume (E04 is occupied at 08:20; B12 free until 10:00; LAB1 free rest of day).
        await tester.tap(find.text('Freie Räume'));
        await tester.pumpAndSettle();

        expect(find.text('E04'), findsNothing);
        expect(find.text('B12'), findsOneWidget);
        expect(find.text('LAB1'), findsOneWidget);
        expect(find.text('✓ Frei'), findsNWidgets(2));
        expect(find.text('bis 10:00'), findsOneWidget);
        expect(find.text('Rest des Tages frei'), findsOneWidget);

        // Filter free rooms by search query.
        await tester.enterText(find.byType(TextField), 'LAB');
        await tester.pumpAndSettle();

        expect(find.text('LAB1'), findsOneWidget);
        expect(find.text('B12'), findsNothing);

        // Switch to Lehrer-Finder.
        await tester.tap(find.text('Lehrer-Finder'));
        await tester.pumpAndSettle();

        expect(find.text('GRU'), findsOneWidget);
        expect(find.text('MEY'), findsOneWidget);
        expect(find.textContaining('Raum E04 · 4AHIF'), findsOneWidget);
        expect(find.text('Aktuell nicht im Unterricht'), findsOneWidget);
      },
    );

    testWidgets('displays permission notice banner when filter permission is restricted', (
      WidgetTester tester,
    ) async {
      final controller = await _createSeededController(
        masterData: sampleMasterData,
        permissionNotices: const {
          'filter': 'Kein Zugriff auf fremde Stundenpläne.',
        },
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: FilterScreen(
              nowOverride: DateTime(2026, 11, 25, 8, 20),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kein Zugriff auf fremde Stundenpläne.'), findsOneWidget);
    });
  });

  group('AbsencesScreen', () {
    testWidgets(
      'displays day-by-day grouped absences with Schulstd./H:MM and prints valid PDF via 1-click reason sheet',
      (WidgetTester tester) async {
        final controller = await _createSeededController(
          absences: const [
            UntisAbsence(
              id: 1,
              startDate: 20261120,
              endDate: 20261120,
              startTime: 800,
              endTime: 1030, // 2:30 -> 3 Schulstd.
              reason: 'Krankheit',
              isExcused: false,
            ),
            UntisAbsence(
              id: 3,
              startDate: 20261120,
              endDate: 20261120,
              startTime: 1050,
              endTime: 1230, // 1:40 -> 2 Schulstd. (day total: 5 Schulstd., 4:10)
              reason: 'Krankheit',
              isExcused: false,
            ),
            UntisAbsence(
              id: 2,
              startDate: 20261110,
              endDate: 20261110,
              startTime: 800,
              endTime: 950,
              reason: 'Arzttermin',
              isExcused: true,
            ),
          ],
        );
        addTearDown(controller.dispose);

        Uint8List? printedBytes;

        await tester.pumpWidget(
          AppScope(
            controller: controller,
            child: MaterialApp(
              theme: AppTheme.light,
              home: AbsencesScreen(
                nowOverride: DateTime(2026, 11, 25),
                onPrintOverride: (bytes) async {
                  printedBytes = bytes;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Summary strip: 1 Tag open, 5 Schulstd., 4:10 Fehlstd.
        expect(find.text('1 Tag'), findsOneWidget);
        expect(find.text('5'), findsOneWidget);
        expect(find.text('4:10'), findsOneWidget);
        expect(find.text('Offen'), findsNWidgets(2));
        expect(find.text('Schulstd.'), findsOneWidget);
        expect(find.text('Fehlstd.'), findsOneWidget);

        // Day-by-day grouped row + deadline badge (20.11.2026 + 7 days = 27.11.2026).
        expect(find.text('20.11.2026'), findsOneWidget);
        expect(find.text('5 Schulstd. · 4:10'), findsOneWidget);
        expect(find.text('Krankheit'), findsOneWidget);
        expect(find.text('× Offen'), findsOneWidget);
        expect(find.text('Frist: 27.11.2026'), findsOneWidget);

        // Tap Schnelldruck -> opens 1-click reason quick-print sheet.
        await tester.tap(find.text('Schnelldruck'));
        await tester.pumpAndSettle();

        expect(find.text('Entschuldigung drucken'), findsNWidgets(2));
        expect(find.text('1 Tag · 5 Schulstd. · 4:10'), findsOneWidget);
        expect(find.text('Arzttermin'), findsOneWidget);

        // Select 1-click reason and print.
        await tester.tap(find.text('Arzttermin'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(FilledButton, 'Entschuldigung drucken'),
        );
        await tester.pumpAndSettle();

        expect(printedBytes, isNotNull);
        expect(printedBytes!.length, greaterThan(1000));
        expect(ascii.decode(printedBytes!.sublist(0, 5)), '%PDF-');
      },
    );

    testWidgets(
      'Review Focus #4: 0 open absences shows inline prompt offering print-all or blank form instead of throwing',
      (WidgetTester tester) async {
        final controller = await _createSeededController(
          absences: const [
            UntisAbsence(
              id: 2,
              startDate: 20261110,
              endDate: 20261110,
              startTime: 800,
              endTime: 950,
              reason: 'Arzttermin',
              isExcused: true,
            ),
          ],
        );
        addTearDown(controller.dispose);

        Uint8List? printedBytes;

        await tester.pumpWidget(
          AppScope(
            controller: controller,
            child: MaterialApp(
              theme: AppTheme.light,
              home: AbsencesScreen(
                nowOverride: DateTime(2026, 11, 25),
                onPrintOverride: (bytes) async {
                  printedBytes = bytes;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Schnelldruck with 0 open absences.
        await tester.tap(find.text('Schnelldruck'));
        await tester.pumpAndSettle();

        expect(printedBytes, isNull);
        expect(find.text('Keine offenen Abwesenheiten vorhanden'), findsOneWidget);
        expect(find.text('Alle Abwesenheiten drucken'), findsOneWidget);
        expect(find.text('Leeres Formular drucken'), findsOneWidget);

        // Tapping "Leeres Formular drucken" generates a valid blank excuse PDF.
        await tester.tap(find.text('Leeres Formular drucken'));
        await tester.pumpAndSettle();

        expect(printedBytes, isNotNull);
        expect(printedBytes!.length, greaterThan(1000));
        expect(ascii.decode(printedBytes!.sublist(0, 5)), '%PDF-');
      },
    );

    testWidgets(
      'Melden modal handles UntisPermissionException with 1-tap Als Entschuldigung drucken',
      (WidgetTester tester) async {
        final mockClient = MockClient((request) async {
          if (request.method == 'POST' &&
              request.url.path.contains('/classreg/absences/students')) {
            return http.Response('Forbidden', 403);
          }
          return _json({'result': []});
        });

        final controller = await _createSeededController(
          httpClient: mockClient,
        );
        addTearDown(controller.dispose);

        Uint8List? printedBytes;

        await tester.pumpWidget(
          AppScope(
            controller: controller,
            child: MaterialApp(
              theme: AppTheme.light,
              home: AbsencesScreen(
                nowOverride: DateTime(2026, 11, 25),
                onPrintOverride: (bytes) async {
                  printedBytes = bytes;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Melden'));
        await tester.pumpAndSettle();

        expect(find.text('Abwesenheit melden'), findsOneWidget);

        await tester.tap(find.text('Meldung absenden'));
        await tester.pumpAndSettle();

        expect(
          find.text('Selbst-Krankmeldung ist an dieser Schule deaktiviert'),
          findsOneWidget,
        );
        expect(find.text('Als Entschuldigung drucken'), findsOneWidget);

        await tester.tap(find.text('Als Entschuldigung drucken'));
        await tester.pumpAndSettle();

        expect(printedBytes, isNotNull);
        expect(printedBytes!.length, greaterThan(1000));
        expect(ascii.decode(printedBytes!.sublist(0, 5)), '%PDF-');
      },
    );

    testWidgets(
      'consumes pendingAction quickprint and report automatically after first frame',
      (WidgetTester tester) async {
        final controller = await _createSeededController(
          absences: const [
            UntisAbsence(
              id: 10,
              startDate: 20261124,
              endDate: 20261124,
              startTime: 800,
              endTime: 1200,
              reason: 'Krankheit',
              isExcused: false,
            ),
          ],
        );
        addTearDown(controller.dispose);

        controller.setPendingAction('quickprint');
        Uint8List? printedBytes;

        await tester.pumpWidget(
          AppScope(
            controller: controller,
            child: MaterialApp(
              theme: AppTheme.light,
              home: AbsencesScreen(
                nowOverride: DateTime(2026, 11, 25),
                onPrintOverride: (bytes) async {
                  printedBytes = bytes;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(controller.pendingAction, isNull);
        expect(find.text('Entschuldigung drucken'), findsNWidgets(2));
        await tester.tap(
          find.widgetWithText(FilledButton, 'Entschuldigung drucken'),
        );
        await tester.pumpAndSettle();

        expect(printedBytes, isNotNull);
        expect(ascii.decode(printedBytes!.sublist(0, 5)), '%PDF-');

        // Trigger 'report' pending action while mounted.
        controller.setPendingAction('report');
        await tester.pumpAndSettle();

        expect(controller.pendingAction, isNull);
        expect(find.text('Abwesenheit melden'), findsOneWidget);
      },
    );
  });
}
