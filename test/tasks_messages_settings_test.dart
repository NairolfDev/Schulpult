import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/messages/messages_screen.dart';
import 'package:units/features/settings/settings_screen.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/features/tasks/tasks_screen.dart';
import 'package:units/state/app_controller.dart';

http.Response _json(Object body, {int statusCode = 200}) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: const {'content-type': 'application/json'},
  );
}

Future<AppController> _createLoggedInController({
  List<Map<String, dynamic>> exams = const [],
  List<Map<String, dynamic>> homeworks = const [],
  List<Map<String, dynamic>> classRegEvents = const [],
  List<Map<String, dynamic>> messages = const [],
  bool denyClassReg = false,
  bool denyMessages = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});

  final mockClient = MockClient((request) async {
    if (request.url.path == '/WebUntis/jsonrpc.do') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      switch (body['method']) {
        case 'authenticate':
          return _json({
            'jsonrpc': '2.0',
            'id': body['id'],
            'result': {
              'sessionId': 'sid-test',
              'personType': 5,
              'personId': 42,
              'klasseId': 10,
            },
          });
        case 'getKlassen':
          return _json({
            'jsonrpc': '2.0',
            'id': body['id'],
            'result': [
              {'id': 10, 'name': '5BHIF'},
            ],
          });
        case 'getTeachers':
        case 'getRooms':
        case 'getSubjects':
        case 'getTimegridUnits':
        case 'getTimetable':
          return _json({
            'jsonrpc': '2.0',
            'id': body['id'],
            'result': [],
          });
        case 'logout':
          return _json({'jsonrpc': '2.0', 'id': body['id'], 'result': null});
      }
    }
    if (request.url.path == '/WebUntis/api/token/new') {
      return http.Response('jwt-test', 200);
    }
    if (request.url.path == '/WebUntis/api/classreg/absences/students') {
      return _json({'data': {'absences': []}});
    }
    if (request.url.path == '/WebUntis/api/exams') {
      return _json({'data': {'exams': exams}});
    }
    if (request.url.path == '/WebUntis/api/homeworks/lessons') {
      return _json({'data': {'homeworks': homeworks}});
    }
    if (request.url.path == '/WebUntis/api/classreg/events') {
      if (denyClassReg) return http.Response('Forbidden', 403);
      return _json({'data': {'events': classRegEvents}});
    }
    if (request.url.path == '/WebUntis/api/rest/view/v1/messages') {
      if (denyMessages) return http.Response('Forbidden', 403);
      return _json({'incomingMessages': messages});
    }
    return http.Response('Not found', 404);
  });

  final controller = AppController(
    client: WebUntisClient(httpClient: mockClient),
    cache: LocalCache(),
  );

  final ok = await controller.login(
    server: 'htbla-grieskirchen.webuntis.com',
    school: 'htbla-grieskirchen',
    username: 'max.mustermann',
    password: 'secret',
  );
  expect(ok, isTrue);
  return controller;
}

void main() {
  testWidgets(
    'TasksScreen switches cleanly across Prüfungen, Hausübungen, and Klassenbuch',
    (WidgetTester tester) async {
      final controller = await _createLoggedInController(
        exams: [
          {
            'id': 1,
            'name': 'Mathematik Schularbeit',
            'examType': 'Schularbeit',
            'date': 20261130,
            'startTime': 800,
            'endTime': 950,
            'subject': 'AM',
            'teachers': ['Prof. Maier'],
            'rooms': ['E12'],
            'text': 'Analysis und Stochastik',
          },
        ],
        homeworks: [
          {
            'id': 2,
            'date': 20261124,
            'dueDate': 20261127,
            'subject': 'POS',
            'text': 'REST API Endpunkte dokumentieren',
            'completed': false,
          },
          {
            'id': 3,
            'date': 20261120,
            'dueDate': 20261125,
            'subject': 'DBI',
            'text': 'Normalformen üben',
            'completed': true,
          },
        ],
        classRegEvents: [
          {
            'id': 4,
            'date': 20261125,
            'subject': 'SEW',
            'category': 'Hinweis',
            'text': 'Laborbericht abgegeben',
          },
        ],
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: TasksScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default tab: Prüfungen.
      expect(find.text('AM'), findsOneWidget);
      expect(find.text('Schularbeit'), findsOneWidget);
      expect(find.text('Analysis und Stochastik'), findsOneWidget);
      expect(find.text('E12'), findsOneWidget);
      expect(find.text('Prof. Maier'), findsOneWidget);

      // Switch to Hausübungen.
      await tester.tap(find.text('Hausübungen'));
      await tester.pumpAndSettle();

      expect(find.text('POS'), findsOneWidget);
      expect(find.text('REST API Endpunkte dokumentieren'), findsOneWidget);
      expect(find.text('Offen'), findsOneWidget);
      expect(find.text('DBI'), findsOneWidget);
      expect(find.text('✓ Erledigt'), findsOneWidget);
      expect(find.text('Analysis und Stochastik'), findsNothing);

      // Switch to Klassenbuch.
      await tester.tap(find.text('Klassenbuch'));
      await tester.pumpAndSettle();

      expect(find.text('SEW'), findsOneWidget);
      expect(find.text('Hinweis'), findsOneWidget);
      expect(find.text('Laborbericht abgegeben'), findsOneWidget);
      expect(find.text('REST API Endpunkte dokumentieren'), findsNothing);
    },
  );

  testWidgets(
    'TasksScreen shows inline permission notice when module access is denied',
    (WidgetTester tester) async {
      final controller = await _createLoggedInController(denyClassReg: true);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: TasksScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Klassenbuch'));
      await tester.pumpAndSettle();

      expect(
        find.text(controller.permissionNotices['classreg']!),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'MessagesScreen renders split pane at 1000x800 and displays selected message body',
    (WidgetTester tester) async {
      final controller = await _createLoggedInController(
        messages: [
          {
            'id': 11,
            'subject': 'Stundenplanänderung Freitag',
            'sender': 'Direktion',
            'sentDateTime': '2026-11-25T09:15:00.000Z',
            'body': 'Die sechste Stunde entfällt am Freitag.',
            'isRead': false,
          },
          {
            'id': 12,
            'subject': 'Exkursion Linz',
            'sender': 'Prof. Gruber',
            'sentDateTime': '2026-11-24T12:00:00.000Z',
            'body': 'Treffpunkt um 08:15 Uhr beim Haupteingang.',
            'isRead': true,
          },
        ],
      );
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: MessagesScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Split pane renders both list and detail simultaneously.
      expect(find.byType(VerticalDivider), findsOneWidget);
      expect(find.text('Neu'), findsAtLeastNWidgets(1));
      expect(
        find.text('Die sechste Stunde entfällt am Freitag.'),
        findsAtLeastNWidgets(1),
      );

      // Select second message and verify detail pane updates to its body.
      await tester.tap(find.text('Exkursion Linz').first);
      await tester.pumpAndSettle();

      expect(
        find.text('Treffpunkt um 08:15 Uhr beim Haupteingang.'),
        findsAtLeastNWidgets(1),
      );
    },
  );

  testWidgets(
    'SettingsScreen updates themeMode to dark and excuseDeadlineDays in AppController',
    (WidgetTester tester) async {
      final controller = await _createLoggedInController();
      addTearDown(controller.dispose);

      tester.view.physicalSize = const Size(1000, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: SettingsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.settings.themeMode, 'system');
      expect(controller.settings.excuseDeadlineDays, 7);

      // Switch themeMode to dark.
      await tester.tap(find.text('Dunkel'));
      await tester.pumpAndSettle();
      expect(controller.settings.themeMode, 'dark');
      expect(controller.themeMode, ThemeMode.dark);

      // Increment excuseDeadlineDays from 7 to 8.
      await tester.tap(find.byTooltip('Frist erhöhen'));
      await tester.pumpAndSettle();
      expect(controller.settings.excuseDeadlineDays, 8);
      expect(find.text('8 Tage'), findsOneWidget);

      // Verify Vollständiger Name (PDF) and Klassenlehrkraft (PDF) persist.
      expect(find.text('Vollständiger Name (PDF)'), findsOneWidget);
      expect(find.text('Klassenlehrkraft (PDF)'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextField, 'Vollständiger Name (PDF)'),
        'Max Mustermann',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Klassenlehrkraft (PDF)'),
        'Mag. Gruber',
      );
      await tester.pumpAndSettle();

      expect(controller.settings.studentFullName, 'Max Mustermann');
      expect(controller.settings.classTeacherName, 'Mag. Gruber');

      // Verify active connection details and user info are shown.
      expect(find.text('htbla-grieskirchen.webuntis.com'), findsOneWidget);
      expect(find.text('htbla-grieskirchen'), findsOneWidget);
      expect(find.text('max.mustermann'), findsOneWidget);
      expect(find.text('Klasse 5BHIF'), findsOneWidget);
    },
  );
}
