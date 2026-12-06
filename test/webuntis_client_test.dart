import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/storage/local_cache.dart';

http.Response _jsonResponse(
  Object body, {
  int statusCode = 200,
  Map<String, String>? headers,
}) {
  return http.Response(
    jsonEncode(body),
    statusCode,
    headers: {'content-type': 'application/json', ...?headers},
  );
}

void main() {
  group('WebUntisClient authentication and cookies', () {
    test('login extracts cookies, personId, klasseId, and JWT token', () async {
      final requests = <http.Request>[];
      final mockClient = MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/WebUntis/jsonrpc.do') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['method'], 'authenticate');
          expect(request.url.queryParameters['school'], 'htbla-grieskirchen');
          return _jsonResponse(
            {
              'jsonrpc': '2.0',
              'id': body['id'],
              'result': {
                'sessionId': 'sid-xyz',
                'personType': 5,
                'personId': 4242,
                'klasseId': 18,
              },
            },
            headers: {
              'set-cookie':
                  'JSESSIONID=cookie-jsid; Path=/; HttpOnly, '
                  'schoolname="_aHRibGEtZ3JpZXNraXJjaGVu"; Path=/; Expires=Wed, 21 Oct 2026 07:28:00 GMT, '
                  'Tenant-Id=tenant-99; Path=/; Secure',
            },
          );
        }
        if (request.url.path == '/WebUntis/api/token/new') {
          expect(request.headers['Cookie'], contains('JSESSIONID=cookie-jsid'));
          expect(request.headers['Cookie'], contains('Tenant-Id=tenant-99'));
          return http.Response('eyJhbGciOiJIUzI1NiJ9.payload.sig', 200);
        }
        return http.Response('Not found', 404);
      });

      final client = WebUntisClient(httpClient: mockClient);
      final session = await client.login(
        server: 'htbla-grieskirchen.webuntis.com',
        school: 'htbla-grieskirchen',
        username: 'student1',
        password: 'secret',
      );

      expect(session.sessionId, 'sid-xyz');
      expect(session.personId, 4242);
      expect(session.personType, 5);
      expect(session.klasseId, 18);
      expect(session.jwtToken, 'eyJhbGciOiJIUzI1NiJ9.payload.sig');
      expect(session.cookies['JSESSIONID'], 'cookie-jsid');
      expect(session.cookies['schoolname'], '_aHRibGEtZ3JpZXNraXJjaGVu');
      expect(session.cookies['Tenant-Id'], 'tenant-99');
      expect(client.session, same(session));
      expect(requests.length, 2);
      expect(requests.first.url.host, 'htbla-grieskirchen.webuntis.com');
    });

    test(
      'login succeeds with null jwtToken when token endpoint fails',
      () async {
        final mockClient = MockClient((request) async {
          if (request.url.path == '/WebUntis/jsonrpc.do') {
            return _jsonResponse(
              {
                'jsonrpc': '2.0',
                'id': '1',
                'result': {
                  'sessionId': 'sid-1',
                  'personType': 5,
                  'personId': 10,
                  'klasseId': 2,
                },
              },
              headers: {'set-cookie': 'JSESSIONID=sid-1; Path=/'},
            );
          }
          return http.Response('Server Error', 500);
        });

        final client = WebUntisClient(httpClient: mockClient);
        final session = await client.login(
          server: 'mese.webuntis.com',
          school: 'demo',
          username: 'u',
          password: 'p',
        );

        expect(session.jwtToken, isNull);
        expect(session.sessionId, 'sid-1');
      },
    );

    test('login throws UntisAuthException on JSON-RPC error', () async {
      final mockClient = MockClient((request) async {
        return _jsonResponse({
          'jsonrpc': '2.0',
          'id': '1',
          'error': {'code': -8504, 'message': 'bad credentials'},
        });
      });

      final client = WebUntisClient(httpClient: mockClient);
      expect(
        () => client.login(
          server: 'mese.webuntis.com',
          school: 'demo',
          username: 'u',
          password: 'wrong',
        ),
        throwsA(isA<UntisAuthException>()),
      );
    });
  });

  group('WebUntisClient auto-reauth and permission handling', () {
    test('auto-reauthenticates once when getTimetable returns -8520', () async {
      var authCalls = 0;
      var timetableCalls = 0;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/WebUntis/jsonrpc.do') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final method = body['method'];
          if (method == 'authenticate') {
            authCalls++;
            return _jsonResponse(
              {
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': {
                  'sessionId': 'sid-$authCalls',
                  'personType': 5,
                  'personId': 77,
                  'klasseId': 9,
                },
              },
              headers: {'set-cookie': 'JSESSIONID=sid-$authCalls; Path=/'},
            );
          }
          if (method == 'getTimetable') {
            timetableCalls++;
            if (timetableCalls == 1) {
              return _jsonResponse({
                'jsonrpc': '2.0',
                'id': body['id'],
                'error': {'code': -8520, 'message': 'not authenticated'},
              });
            }
            expect(request.headers['Cookie'], contains('JSESSIONID=sid-2'));
            return _jsonResponse({
              'jsonrpc': '2.0',
              'id': body['id'],
              'result': [
                {
                  'id': 555,
                  'date': 20261125,
                  'startTime': 800,
                  'endTime': 850,
                  'su': [
                    {'id': 1, 'name': 'POS', 'longname': 'Programmieren'},
                  ],
                  'te': [
                    {'id': 2, 'name': 'MUE', 'longname': 'Müller'},
                  ],
                  'ro': [
                    {'id': 3, 'name': 'EDV1'},
                  ],
                },
              ],
            });
          }
        }
        if (request.url.path == '/WebUntis/api/token/new') {
          return http.Response('jwt-$authCalls', 200);
        }
        return http.Response('Not found', 404);
      });

      final client = WebUntisClient(httpClient: mockClient);
      await client.login(
        server: 'mese.webuntis.com',
        school: 'demo',
        username: 'u',
        password: 'p',
      );

      final lessons = await client.getTimetable(
        elementId: 77,
        elementType: 5,
        start: DateTime(2026, 11, 25),
        end: DateTime(2026, 11, 25),
      );

      expect(authCalls, 2);
      expect(timetableCalls, 2);
      expect(lessons, hasLength(1));
      expect(lessons.single.id, 555);
      expect(lessons.single.subjects.single.name, 'POS');
    });

    test(
      'REST 401 triggers single re-authentication and retries getAbsences',
      () async {
        var authCalls = 0;
        var absenceCalls = 0;

        final mockClient = MockClient((request) async {
          if (request.url.path == '/WebUntis/jsonrpc.do') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            if (body['method'] == 'authenticate') {
              authCalls++;
              return _jsonResponse(
                {
                  'jsonrpc': '2.0',
                  'id': body['id'],
                  'result': {
                    'sessionId': 'sid-$authCalls',
                    'personType': 5,
                    'personId': 42,
                    'klasseId': 3,
                  },
                },
                headers: {'set-cookie': 'JSESSIONID=sid-$authCalls; Path=/'},
              );
            }
          }
          if (request.url.path == '/WebUntis/api/token/new') {
            return http.Response('jwt-$authCalls', 200);
          }
          if (request.url.path == '/WebUntis/api/classreg/absences/students') {
            absenceCalls++;
            if (absenceCalls == 1) {
              return http.Response('Unauthorized', 401);
            }
            expect(request.headers['Authorization'], 'Bearer jwt-2');
            expect(request.url.queryParameters['studentId'], '42');
            return _jsonResponse({
              'data': {
                'absences': [
                  {
                    'id': 901,
                    'startDate': 20261124,
                    'endDate': 20261124,
                    'startTime': 800,
                    'endTime': 1300,
                    'reason': 'Krank',
                    'isExcused': false,
                  },
                ],
              },
            });
          }
          return http.Response('Not found', 404);
        });

        final client = WebUntisClient(httpClient: mockClient);
        await client.login(
          server: 'mese.webuntis.com',
          school: 'demo',
          username: 'u',
          password: 'p',
        );

        final absences = await client.getAbsences(
          DateTime(2026, 11, 20),
          DateTime(2026, 11, 25),
        );

        expect(authCalls, 2);
        expect(absenceCalls, 2);
        expect(absences, hasLength(1));
        expect(absences.single.id, 901);
        expect(absences.single.reason, 'Krank');
      },
    );

    test(
      'throws UntisPermissionException on HTTP 403/405 and RPC -8509',
      () async {
        final mockClient = MockClient((request) async {
          if (request.url.path == '/WebUntis/jsonrpc.do') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            if (body['method'] == 'authenticate') {
              return _jsonResponse({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': {
                  'sessionId': 'sid-1',
                  'personType': 5,
                  'personId': 42,
                  'klasseId': 3,
                },
              });
            }
            if (body['method'] == 'getTimetable') {
              return _jsonResponse({
                'jsonrpc': '2.0',
                'id': body['id'],
                'error': {
                  'code': -8509,
                  'message': 'no right for getTimetable',
                },
              });
            }
          }
          if (request.url.path == '/WebUntis/api/token/new') {
            return http.Response('jwt-1', 200);
          }
          if (request.url.path == '/WebUntis/api/classreg/absences/students' &&
              request.method == 'POST') {
            return http.Response('Forbidden', 403);
          }
          return http.Response('Not found', 404);
        });

        final client = WebUntisClient(httpClient: mockClient);
        await client.login(
          server: 'mese.webuntis.com',
          school: 'demo',
          username: 'u',
          password: 'p',
        );

        await expectLater(
          () => client.reportAbsence(
            start: DateTime(2026, 11, 25),
            end: DateTime(2026, 11, 25),
            reason: 'Krankheit',
          ),
          throwsA(isA<UntisPermissionException>()),
        );

        await expectLater(
          () => client.getTimetable(
            elementId: 42,
            elementType: 5,
            start: DateTime(2026, 11, 25),
            end: DateTime(2026, 11, 25),
          ),
          throwsA(isA<UntisPermissionException>()),
        );
      },
    );

    test(
      'getMasterData tolerates UntisPermissionException on individual entities',
      () async {
        final mockClient = MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          switch (body['method']) {
            case 'authenticate':
              return _jsonResponse({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': {
                  'sessionId': 'sid-1',
                  'personType': 5,
                  'personId': 1,
                  'klasseId': 1,
                },
              });
            case 'getTeachers':
              return _jsonResponse({
                'jsonrpc': '2.0',
                'id': body['id'],
                'error': {'code': -8509, 'message': 'no right'},
              });
            case 'getKlassen':
              return _jsonResponse({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': [
                  {'id': 1, 'name': '5BHIF', 'longName': '5B Informatik'},
                ],
              });
            case 'getRooms':
            case 'getSubjects':
              return _jsonResponse({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': [],
              });
            case 'getTimegridUnits':
              return _jsonResponse({
                'jsonrpc': '2.0',
                'id': body['id'],
                'result': [
                  {
                    'day': 2,
                    'timeUnits': [
                      {'name': '1', 'startTime': 750, 'endTime': 840},
                    ],
                  },
                ],
              });
            default:
              return http.Response('Not found', 404);
          }
        });

        final client = WebUntisClient(httpClient: mockClient);
        await client.login(
          server: 'mese.webuntis.com',
          school: 'demo',
          username: 'u',
          password: 'p',
        );

        final master = await client.getMasterData();
        expect(master.teachers, isEmpty);
        expect(master.klassen.single.name, '5BHIF');
        expect(master.timegrid.single.name, '1');
        expect(master.timegrid.single.startTime, 750);
      },
    );
  });

  group('WebUntisClient CORS proxy and REST endpoints', () {
    test('routes requests through corsProxyUrl when provided', () async {
      final capturedUris = <Uri>[];
      final mockClient = MockClient((request) async {
        capturedUris.add(request.url);
        if (request.url.path == '/WebUntis/jsonrpc.do') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['method'] == 'authenticate') {
            return _jsonResponse({
              'jsonrpc': '2.0',
              'id': body['id'],
              'result': {
                'sessionId': 'sid-proxy',
                'personType': 5,
                'personId': 12,
                'klasseId': 4,
              },
            });
          }
          if (body['method'] == 'logout') {
            return _jsonResponse({
              'jsonrpc': '2.0',
              'id': body['id'],
              'result': null,
            });
          }
        }
        if (request.url.path == '/WebUntis/api/token/new') {
          return http.Response('jwt-proxy', 200);
        }
        if (request.url.path == '/WebUntis/api/exams') {
          return _jsonResponse({
            'data': {
              'exams': [
                {
                  'id': 1,
                  'name': 'Mathe SA',
                  'examDate': 20261202,
                  'startTime': 800,
                  'endTime': 945,
                  'subject': 'AM',
                },
              ],
            },
          });
        }
        if (request.url.path == '/WebUntis/api/homeworks/lessons') {
          return _jsonResponse({
            'data': {
              'homeworks': [
                {
                  'id': 2,
                  'date': 20261125,
                  'dueDate': 20261128,
                  'lessonId': 99,
                  'text': 'S. 42 Nr. 3',
                  'completed': false,
                },
              ],
              'lessons': [
                {'id': 99, 'subject': 'D'},
              ],
            },
          });
        }
        if (request.url.path == '/WebUntis/api/classreg/events') {
          return _jsonResponse({
            'data': {
              'events': [
                {
                  'id': 3,
                  'date': 20261125,
                  'subject': 'E',
                  'category': {'name': 'Hinweis'},
                  'text': 'Buch mitbringen',
                },
              ],
            },
          });
        }
        if (request.url.path == '/WebUntis/api/rest/view/v1/messages') {
          return _jsonResponse({
            'incomingMessages': [
              {
                'id': 4,
                'subject': 'Stundenplan',
                'sender': {'displayName': 'Direktion'},
                'contentPreview': 'Update verfügbar',
                'isRead': true,
              },
            ],
          });
        }
        return http.Response('Not found', 404);
      });

      final client = WebUntisClient(httpClient: mockClient);
      await client.login(
        server: 'htbla-grieskirchen.webuntis.com',
        school: 'htbla-grieskirchen',
        username: 'u',
        password: 'p',
        corsProxyUrl: 'http://localhost:8085',
      );

      final exams = await client.getExams(
        DateTime(2026, 12, 1),
        DateTime(2026, 12, 5),
      );
      final homeworks = await client.getHomeworks(
        DateTime(2026, 11, 25),
        DateTime(2026, 11, 30),
      );
      final events = await client.getClassRegEvents(
        DateTime(2026, 11, 25),
        DateTime(2026, 11, 30),
      );
      final messages = await client.getMessages();
      await client.logout();

      expect(capturedUris, isNotEmpty);
      for (final uri in capturedUris) {
        expect(uri.scheme, 'http');
        expect(uri.host, 'localhost');
        expect(uri.port, 8085);
        expect(uri.path, startsWith('/WebUntis/'));
      }
      expect(exams.single.name, 'Mathe SA');
      expect(homeworks.single.subject, 'D');
      expect(events.single.category, 'Hinweis');
      expect(messages.single.sender, 'Direktion');
      expect(client.session, isNull);
    });
  });

  group('LocalCache round-trip', () {
    test(
      'saves profile-scoped snapshots, settings, profiles and credentials',
      () async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});

        final cache = LocalCache();

        await cache.saveSnapshot('p1', 'weeks', {
          'lessons': [
            {'id': 1, 'subject': 'POS'},
          ],
        });
        final loadedSnapshot = await cache.loadSnapshot('p1', 'weeks');
        expect(loadedSnapshot, isNotNull);
        expect((loadedSnapshot!['lessons'] as List).single['subject'], 'POS');
        // Snapshots are isolated per profile.
        expect(await cache.loadSnapshot('p2', 'weeks'), isNull);

        const settings = UserSettings(
          themeMode: 'dark',
          excuseDeadlineDays: 14,
          absenceThresholdHours: 30,
          backgroundSyncEnabled: false,
          syncIntervalMinutes: 60,
          corsProxyUrl: 'http://localhost:8085',
        );
        await cache.saveSettings(settings);
        final loadedSettings = await cache.loadSettings();
        expect(loadedSettings.themeMode, 'dark');
        expect(loadedSettings.excuseDeadlineDays, 14);
        expect(loadedSettings.absenceThresholdHours, 30);
        expect(loadedSettings.backgroundSyncEnabled, isFalse);
        expect(loadedSettings.syncIntervalMinutes, 60);
        expect(loadedSettings.corsProxyUrl, 'http://localhost:8085');

        const profile = SchoolProfile(
          id: 'p1',
          server: 'htbla-grieskirchen.webuntis.com',
          schoolLoginName: 'htbla-grieskirchen',
          username: 'student1',
          schoolDisplayName: 'HTBLA Grieskirchen',
          classTeacherOverride: 'Prof. Hubner',
          isSelfAuthorized: true,
        );
        await cache.saveProfiles(const [profile]);
        await cache.saveLastProfileId('p1');
        final profiles = await cache.loadProfiles();
        expect(profiles.single.effectiveClassTeacher, 'Prof. Hubner');
        expect(profiles.single.isSelfAuthorized, isTrue);
        expect(await cache.loadLastProfileId(), 'p1');

        const creds = SavedCredentials(
          server: 'htbla-grieskirchen.webuntis.com',
          school: 'htbla-grieskirchen',
          username: 'student1',
          password: 'pw',
          corsProxyUrl: 'http://localhost:8085',
        );
        await cache.saveCredentials('p1', creds);
        final loadedCreds = await cache.loadCredentials('p1');
        expect(loadedCreds, isNotNull);
        expect(loadedCreds!.username, 'student1');
        expect(loadedCreds.password, 'pw');
        expect(await cache.loadCredentials('p2'), isNull);

        await cache.clearCredentials('p1');
        expect(await cache.loadCredentials('p1'), isNull);
      },
    );

    test('migrates the single 1.x account into a profile', () async {
      SharedPreferences.setMockInitialValues({
        'units_snapshot_absences': jsonEncode({'items': <Object>[]}),
      });
      FlutterSecureStorage.setMockInitialValues({
        LocalCache.legacyCredentialsKey: jsonEncode(
          const SavedCredentials(
            server: 'htbla-grieskirchen.webuntis.com',
            school: 'htbla-grieskirchen',
            username: 'student1',
            password: 'pw',
          ).toJson(),
        ),
      });

      final cache = LocalCache();
      final migrated = await cache.migrateLegacyAccount();
      expect(migrated, isNotNull);
      expect(migrated!.username, 'student1');
      expect((await cache.loadProfiles()).single.id, migrated.id);
      expect((await cache.loadCredentials(migrated.id))?.password, 'pw');
      expect(await cache.loadSnapshot(migrated.id, 'absences'), isNotNull);
    });
  });
}
