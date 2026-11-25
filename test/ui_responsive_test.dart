import 'dart:convert';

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
import 'package:units/features/auth/login_screen.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/state/app_controller.dart';

http.Response _json(Object body, {int statusCode = 200}) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: const {'content-type': 'application/json'},
  );
}

AppController _createTestController({http.Client? httpClient}) {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final client = WebUntisClient(
    httpClient:
        httpClient ?? MockClient((_) async => http.Response('Not found', 404)),
  );
  return AppController(client: client, cache: LocalCache());
}

void main() {
  testWidgets(
    'LoginScreen renders Units, HTBLA Grieskirchen, fields, Anmelden, and no Demo button',
    (WidgetTester tester) async {
      final controller = _createTestController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light,
            home: const LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Units'), findsOneWidget);
      expect(find.text('HTBLA Grieskirchen'), findsOneWidget);
      expect(find.text('Benutzername'), findsOneWidget);
      expect(find.text('Passwort'), findsOneWidget);
      expect(find.text('Anmelden'), findsOneWidget);
      expect(find.textContaining('Demo'), findsNothing);
    },
  );

  testWidgets('AppShell renders NavigationBar at 400x800', (
    WidgetTester tester,
  ) async {
    final controller = _createTestController();
    addTearDown(controller.dispose);

    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AppShell(
            currentLocation: '/home',
            child: Center(child: Text('Home Content')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Plan'), findsOneWidget);
    expect(find.text('Filter'), findsOneWidget);
    expect(find.text('Fehlst.'), findsOneWidget);
    expect(find.text('Mehr'), findsOneWidget);
  });

  testWidgets('AppShell renders extended NavigationRail at 1200x800', (
    WidgetTester tester,
  ) async {
    final controller = _createTestController();
    addTearDown(controller.dispose);

    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      AppScope(
        controller: controller,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AppShell(
            currentLocation: '/home',
            child: Center(child: Text('Home Content')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.extended, isTrue);
    expect(find.text('Stundenplan'), findsOneWidget);
    expect(find.text('Abwesenheiten'), findsOneWidget);
    expect(find.text('Einstellungen'), findsOneWidget);
  });

  testWidgets(
    'GoRouter redirects unauthenticated and handles deep-link pendingAction',
    (WidgetTester tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/WebUntis/jsonrpc.do') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          switch (body['method']) {
            case 'authenticate':
              return _json({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': {
                  'sessionId': 'sid-1',
                  'personType': 5,
                  'personId': 101,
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
          }
        }
        if (request.url.path == '/WebUntis/api/token/new') {
          return http.Response('jwt-1', 200);
        }
        if (request.url.path == '/WebUntis/api/classreg/absences/students') {
          return http.Response('Forbidden', 403);
        }
        if (request.url.path == '/WebUntis/api/exams') {
          return _json({'data': {'exams': []}});
        }
        if (request.url.path == '/WebUntis/api/homeworks/lessons') {
          return _json({'data': {'homeworks': []}});
        }
        if (request.url.path == '/WebUntis/api/classreg/events') {
          return _json({'data': {'events': []}});
        }
        if (request.url.path == '/WebUntis/api/rest/view/v1/messages') {
          return _json({
            'incomingMessages': [
              {'id': 1, 'subject': 'Info', 'isRead': false},
            ],
          });
        }
        return http.Response('Not found', 404);
      });

      final controller = _createTestController(httpClient: mockClient);
      addTearDown(controller.dispose);

      var syncHookCalls = 0;
      controller.onDataSynced = () async {
        syncHookCalls++;
      };

      final router = createAppRouter(
        controller,
        absencesBuilder: (_) => const Center(child: Text('Custom Absences')),
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        AppScope(
          controller: controller,
          child: MaterialApp.router(
            theme: AppTheme.light,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Unauthenticated user is redirected to LoginScreen.
      expect(find.byType(LoginScreen), findsOneWidget);

      final ok = await controller.login(
        server: 'htbla-grieskirchen.webuntis.com',
        school: 'htbla-grieskirchen',
        username: 'student1',
        password: 'pw',
      );
      expect(ok, isTrue);
      expect(controller.classDisplayName, '5BHIF');
      expect(controller.permissionNotices.containsKey('absences'), isTrue);
      expect(controller.unreadMessageCount, 1);
      expect(syncHookCalls, 1);

      await tester.pumpAndSettle();
      expect(find.byType(AppShell), findsOneWidget);

      router.go('/absences?action=quickprint');
      await tester.pumpAndSettle();

      expect(find.text('Custom Absences'), findsOneWidget);
      expect(controller.consumePendingAction(), 'quickprint');
      expect(controller.pendingAction, isNull);
    },
  );

  test(
    'AppController.loadSchoolDaySnapshot bounds concurrency to 4 and tolerates 403',
    () async {
      var activeTimetableRequests = 0;
      var maxConcurrentRequests = 0;
      final todayInt = formatUntisDate(DateTime.now());

      final mockClient = MockClient((request) async {
        if (request.url.path == '/WebUntis/jsonrpc.do') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          switch (body['method']) {
            case 'authenticate':
              return _json({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': {
                  'sessionId': 'sid-1',
                  'personType': 5,
                  'personId': 1,
                  'klasseId': 1,
                },
              });
            case 'getKlassen':
              return _json({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': [
                  for (var i = 1; i <= 10; i++) {'id': i, 'name': 'K$i'},
                ],
              });
            case 'getTeachers':
            case 'getRooms':
            case 'getSubjects':
            case 'getTimegridUnits':
              return _json({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': [],
              });
            case 'getTimetable':
              final params = body['params'] as Map<String, dynamic>;
              final options = params['options'] as Map<String, dynamic>;
              final element = options['element'] as Map<String, dynamic>;
              final elementType = element['type'] as int;
              final elementId = element['id'] as int;

              if (elementType == 1) {
                activeTimetableRequests++;
                if (activeTimetableRequests > maxConcurrentRequests) {
                  maxConcurrentRequests = activeTimetableRequests;
                }
                await Future<void>.delayed(const Duration(milliseconds: 10));
                activeTimetableRequests--;

                if (elementId == 10) {
                  return _json({
                    'jsonrpc': '2.0',
                    'id': body['id'],
                    'error': {'code': -8509, 'message': 'no right'},
                  });
                }

                return _json({
                  'jsonrpc': '2.0',
                  'id': body['id'],
                  'result': [
                    {
                      'id': 100 + elementId,
                      'date': todayInt,
                      'startTime': 800,
                      'endTime': 850,
                    },
                  ],
                });
              }

              return _json({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': [],
              });
          }
        }
        if (request.url.path == '/WebUntis/api/token/new') {
          return http.Response('jwt-1', 200);
        }
        return _json({'data': {}});
      });

      final controller = _createTestController(httpClient: mockClient);
      addTearDown(controller.dispose);

      await controller.login(
        server: 'htbla-grieskirchen.webuntis.com',
        school: 'htbla-grieskirchen',
        username: 'u',
        password: 'p',
      );

      await controller.loadSchoolDaySnapshot(DateTime.now());

      expect(maxConcurrentRequests, lessThanOrEqualTo(4));
      expect(maxConcurrentRequests, greaterThan(1));
      expect(controller.schoolDayLessons, hasLength(9));
    },
  );
}
