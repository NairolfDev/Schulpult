import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/state/app_controller.dart';

import 'support/harness.dart';

const _profile = SchoolProfile(
  id: 'p1',
  server: 'htbla-grieskirchen.webuntis.com',
  schoolLoginName: 'htbla-grieskirchen',
  username: 'max',
  schoolDisplayName: 'HTBLA Grieskirchen',
);

/// WebUntis whose timetable answers only after [release].
class _GatedUntis extends DemoUntisClient {
  _GatedUntis({super.clock});

  final started = Completer<void>();
  final release = Completer<void>();

  @override
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) async {
    if (!started.isCompleted) started.complete();
    await release.future;
    return super.getTimetable(elementId: elementId, elementType: elementType, start: start, end: end);
  }
}

/// WebUntis without lessons that counts its logins.
class _EmptyUntis extends DemoUntisClient {
  _EmptyUntis({super.clock});

  int logins = 0;

  @override
  Future<UntisSession> loginWithCredentials(SavedCredentials creds, {String? corsProxyUrl}) {
    logins++;
    return super.loginWithCredentials(creds, corsProxyUrl: corsProxyUrl);
  }

  @override
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) async =>
      const [];
}

/// WebUntis that is never reachable.
class _OfflineUntis extends DemoUntisClient {
  @override
  Future<UntisSession> loginWithCredentials(SavedCredentials creds, {String? corsProxyUrl}) =>
      throw const UntisNetworkException('no route to host');
}

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// A school where login and the timetable work, but every optional module
/// (class register, absences, exams, messages, grades, …) answers 404 or
/// "method not found" – the situation behind the old red
/// `UntisApiException(404) … /api/classreg/events` banner.
MockClient _schoolWithoutOptionalModules(List<String> requestedPaths) {
  return MockClient((request) async {
    requestedPaths.add(request.url.path);
    if (request.url.path == '/WebUntis/jsonrpc.do') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final id = body['id'];
      switch (body['method']) {
        case 'authenticate':
          return _json({
            'jsonrpc': '2.0',
            'id': id,
            'result': {
              'sessionId': 'sid',
              'personType': 5,
              'personId': 4242,
              'klasseId': 18,
            },
          });
        case 'getTimetable':
          return _json({
            'jsonrpc': '2.0',
            'id': id,
            'result': [
              {
                'id': 1,
                'date': 20261130,
                'startTime': 800,
                'endTime': 850,
                'su': [
                  {'id': 1, 'name': 'AM', 'longname': 'Angewandte Mathematik'},
                ],
                'te': [
                  {'id': 2, 'name': 'MAY'},
                ],
                'ro': [
                  {'id': 3, 'name': '112'},
                ],
                'kl': [
                  {'id': 18, 'name': '4AHIF'},
                ],
              },
            ],
          });
        case 'getTeachers' ||
            'getKlassen' ||
            'getRooms' ||
            'getSubjects' ||
            'getTimegridUnits':
          return _json({'jsonrpc': '2.0', 'id': id, 'result': <Object>[]});
        case 'logout':
          return _json({'jsonrpc': '2.0', 'id': id, 'result': null});
        default:
          return _json({
            'jsonrpc': '2.0',
            'id': id,
            'error': {'code': -32601, 'message': 'Method not found'},
          });
      }
    }
    if (request.url.path == '/WebUntis/api/token/new') {
      return http.Response('eyJhbGciOiJIUzI1NiJ9.payload.sig', 200);
    }
    return http.Response('Not found', 404);
  });
}

void main() {
  test(
    'missing optional WebUntis modules never raise the global error banner',
    () async {
      seedStorage(profiles: const [_profile]);
      await LocalCache().saveCredentials(
        _profile.id,
        const SavedCredentials(
          server: 'htbla-grieskirchen.webuntis.com',
          school: 'htbla-grieskirchen',
          username: 'max',
          password: 'secret',
        ),
      );
      final paths = <String>[];
      final controller = controllerWith(
        () => WebUntisClient(httpClient: _schoolWithoutOptionalModules(paths)),
        now: mondayMorning,
      );
      addTearDown(controller.dispose);

      // One profile with stored credentials: signs in and syncs right away.
      await controller.initialize();
      await controller.refreshAll();

      expect(paths, contains('/WebUntis/api/classreg/events'));
      expect(controller.phase, AppPhase.ready);
      expect(controller.error, isNull);
      expect(controller.lastSyncedAt, isNotNull);
      expect(controller.weekLessons.single.subjectLabel, 'AM');
      expect(
        controller.moduleIssues[AppModules.classreg]?.kind,
        ModuleIssueKind.unavailable,
      );
      expect(
        controller.moduleIssues.containsKey(AppModules.timetable),
        isFalse,
      );
    },
  );

  test('switching profiles mid-sync: the new one signs in and keeps its own weeks', () async {
    const a = SchoolProfile(
      id: 'a',
      server: 'a.webuntis.com',
      schoolLoginName: 'a',
      username: 'max',
      schoolDisplayName: 'Schule A',
    );
    const b = SchoolProfile(
      id: 'b',
      server: 'b.webuntis.com',
      schoolLoginName: 'b',
      username: 'eva',
      schoolDisplayName: 'Schule B',
    );
    seedStorage(profiles: const [a, b]);
    for (final p in const [a, b]) {
      await LocalCache().saveCredentials(
        p.id,
        SavedCredentials(server: p.server, school: p.schoolLoginName, username: p.username, password: 'secret'),
      );
    }
    final gated = _GatedUntis(clock: () => mondayMorning);
    final empty = _EmptyUntis(clock: () => mondayMorning);
    // The first client is the constructor's.
    final clients = <WebUntisClient>[DemoUntisClient(), gated, empty];
    final controller = controllerWith(() => clients.removeAt(0), now: mondayMorning);
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(controller.phase, AppPhase.choosingProfile);

    final first = controller.activateProfile('a');
    await gated.started.future; // A's sync hangs in the timetable
    final second = controller.activateProfile('b');
    await pumpEventQueue(); // let B get as far as it can while A hangs
    gated.release.complete();
    await Future.wait([first, second]);

    expect(controller.activeProfile?.id, 'b');
    expect(empty.logins, 1, reason: 'B must sign in itself');
    final week = AppController.currentSchoolWeek(mondayMorning);
    for (final monday in [week, week.add(const Duration(days: 7))]) {
      expect(controller.lessonsForWeek(monday), isEmpty, reason: 'no lessons of A in B ($monday)');
    }
    expect(controller.isSyncing, isFalse);
  });

  test('saved weeks are the ones closest in days, not in yyyymmdd numbers', () async {
    final dec21 = DateTime(2026, 12, 21, 8);
    seedStorage();
    final online = controllerWith(() => DemoUntisClient(clock: () => dec21), now: dec21);
    await online.initialize();
    expect(
      await online.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
      isTrue,
    );
    // 16.11. … 25.01.: across the year boundary.
    for (var monday = DateTime(2026, 11, 16); !monday.isAfter(DateTime(2027, 1, 25)); monday = DateTime(monday.year, monday.month, monday.day + 7)) {
      await online.loadWeek(monday);
    }
    await pumpEventQueue();
    online.dispose();

    final offline = controllerWith(_OfflineUntis.new, now: dec21);
    addTearDown(offline.dispose);
    await offline.initialize();
    expect(offline.isWeekCached(DateTime(2027, 1, 4)), isTrue, reason: '2 weeks ahead');
    expect(offline.isWeekCached(DateTime(2026, 11, 16)), isFalse, reason: '5 weeks back');
  });
}
