import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/background_sync.dart';
import 'package:units/core/services/material_files.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/eduvidual_store.dart';

import 'support/harness.dart';

const _profile = SchoolProfile(
  id: 'p1',
  server: 'htbla-grieskirchen.webuntis.com',
  schoolLoginName: 'htbla-grieskirchen',
  username: 'max',
  schoolDisplayName: 'HTBLA Grieskirchen',
);

/// WebUntis whose timetable (or, with [gateExams], exams) answers only
/// after [release].
class _GatedUntis extends DemoUntisClient {
  _GatedUntis({super.clock, this.gateExams = false});

  final bool gateExams;
  final started = Completer<void>();
  final release = Completer<void>();

  Future<void> _gate() async {
    if (!started.isCompleted) started.complete();
    await release.future;
  }

  @override
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) async {
    if (!gateExams) await _gate();
    return super.getTimetable(elementId: elementId, elementType: elementType, start: start, end: end);
  }

  @override
  Future<List<UntisExam>> getExams(DateTime start, DateTime end) async {
    if (gateExams) await _gate();
    return super.getExams(start, end);
  }
}

/// WebUntis without lessons and exams.
class _NoExamsUntis extends _EmptyUntis {
  _NoExamsUntis({super.clock});

  @override
  Future<List<UntisExam>> getExams(DateTime start, DateTime end) async => const [];
}

/// Runs [afterClear] once a profile's storage is cleared.
class _HookedCache extends LocalCache {
  Future<void> Function()? afterClear;
  Future<void> Function()? afterLastProfile;

  @override
  Future<void> clearScope(String scope) async {
    await super.clearScope(scope);
    await afterClear?.call();
  }

  @override
  Future<void> saveLastProfileId(String? id) async {
    await super.saveLastProfileId(id);
    await afterLastProfile?.call();
  }
}

/// WebUntis without lessons that counts its logins.
class _EmptyUntis extends DemoUntisClient {
  _EmptyUntis({super.clock});

  int logins = 0;
  final fetched = <DateTime>[];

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
  }) async {
    fetched.add(start);
    return const [];
  }
}

/// [_EmptyUntis] whose [slow] week waits for [release].
class _SlowWeekUntis extends _EmptyUntis {
  _SlowWeekUntis({super.clock});

  DateTime? slow;
  final release = Completer<void>();

  /// Every other week fails.
  bool offline = false;

  @override
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) async {
    if (start == slow) {
      await release.future;
    } else if (offline) {
      throw const UntisNetworkException('no route to host');
    }
    return super.getTimetable(elementId: elementId, elementType: elementType, start: start, end: end);
  }
}

/// WebUntis that is never reachable.
/// A school that does not let students list teachers (getTeachers: no right).
class _NoTeachersUntis extends DemoUntisClient {
  _NoTeachersUntis({super.clock});

  @override
  Future<MasterData> getMasterData() async {
    final all = await super.getMasterData();
    return MasterData(klassen: all.klassen, rooms: all.rooms, subjects: all.subjects, timegrid: all.timegrid);
  }

  /// Class timetables get a guest teacher the own timetable never has.
  @override
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) async {
    final lessons = await super.getTimetable(elementId: elementId, elementType: elementType, start: start, end: end);
    if (elementType != 1) return lessons;
    return [
      for (final l in lessons)
        UntisLesson.fromJson({
          ...l.toJson(),
          'id': l.id + 100000,
          'teachers': [const UntisEntity(id: 9999, name: 'GASTX', type: 2).toJson()],
        }),
    ];
  }
}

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

  group('during a running sync of school A', () {
    const a = SchoolProfile(id: 'a', server: 'a.webuntis.com', schoolLoginName: 'a', username: 'max', schoolDisplayName: 'Schule A');
    const b = SchoolProfile(id: 'b', server: 'b.webuntis.com', schoolLoginName: 'b', username: 'eva', schoolDisplayName: 'Schule B');
    late _GatedUntis gated;
    late _EmptyUntis other;
    late _HookedCache cache;
    late AppController controller;
    late Future<void> syncingA;

    /// Activates A, whose sync then hangs in the timetable or the exams.
    Future<void> startA({bool gateExams = false}) async {
      seedStorage(profiles: const [a, b]);
      for (final p in const [a, b]) {
        await LocalCache().saveCredentials(
          p.id,
          SavedCredentials(server: p.server, school: p.schoolLoginName, username: p.username, password: 'secret'),
        );
      }
      gated = _GatedUntis(clock: () => mondayMorning, gateExams: gateExams);
      other = _NoExamsUntis(clock: () => mondayMorning);
      // The first client is the constructor's.
      final clients = <WebUntisClient>[DemoUntisClient(), gated, other];
      cache = _HookedCache();
      controller = AppController(cache: cache, clock: () => mondayMorning, clientFactory: () => clients.removeAt(0));
      addTearDown(controller.dispose);
      await controller.initialize();
      syncingA = controller.activateProfile('a');
      await gated.started.future;
    }

    Future<void> settle() async {
      for (var i = 0; i < 100 && controller.isSyncing; i++) {
        await pumpEventQueue();
      }
      expect(controller.isSyncing, isFalse);
    }

    test('signing in to another school: it syncs itself, nothing of A in it', () async {
      // A's exams are on their way (with A's client) when C signs in.
      await startA(gateExams: true);
      final signIn = controller.login(server: 'c.webuntis.com', school: 'c', username: 'lea', password: 'secret');
      await pumpEventQueue(); // let the sign-in get as far as it can while A hangs
      gated.release.complete();
      expect(await signIn, isTrue);
      await syncingA;
      await settle();

      expect(controller.activeProfile?.schoolLoginName, 'c');
      expect(controller.exams, isEmpty, reason: 'C has no exams: these would be A\'s');
      final week = AppController.currentSchoolWeek(mondayMorning);
      // Only C's own sync loads this week; A's leftover prefetch (through
      // the new client) loads the weeks around it.
      expect(other.fetched, contains(week), reason: 'C syncs its timetable');
      for (final monday in [week, week.add(const Duration(days: 7))]) {
        expect(controller.lessonsForWeek(monday), isEmpty, reason: 'no lessons of A in C ($monday)');
      }
    });

    test('removing A: nothing of it is saved again once its storage is gone', () async {
      await startA();
      // A's sync runs to its end right after A's storage was cleared.
      cache.afterClear = () async {
        gated.release.complete();
        await syncingA;
      };
      await controller.removeProfile('a');
      await settle();

      expect(controller.activeProfile?.id, 'b');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().where((k) => k.startsWith('units_p_a_')), isEmpty);
      expect(controller.profiles.map((p) => p.id), ['b']);
    });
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

  test('a sync keeps a month of timetable offline and refetches it after 6 h', () async {
    var clock = mondayMorning;
    seedStorage();
    final client = _EmptyUntis(clock: () => clock);
    final controller = AppController(cache: LocalCache(), clock: () => clock, clientFactory: () => client);
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(
      await controller.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
      isTrue,
    );
    await controller.refreshAll();
    await pumpEventQueue();

    final week = AppController.currentSchoolWeek(clock);
    DateTime plus(int weeks) => DateTime(week.year, week.month, week.day + 7 * weeks);
    for (var w = -1; w <= 4; w++) {
      expect(controller.isWeekCached(plus(w)), isTrue, reason: 'week $w');
    }

    int fetchesOf(DateTime monday) => client.fetched.where((d) => d == monday).length;
    expect(fetchesOf(plus(2)), 1);
    clock = clock.add(const Duration(hours: 1));
    await controller.refreshAll();
    await pumpEventQueue();
    expect(fetchesOf(plus(2)), 1, reason: 'still fresh after 1 h');
    clock = clock.add(const Duration(hours: 6));
    await controller.refreshAll();
    await pumpEventQueue();
    expect(fetchesOf(plus(2)), 2, reason: 'refetched after 7 h');

    // Browsing ahead adds weeks +6 and +7: eight in all, every one stored.
    await controller.loadWeek(plus(6));
    await pumpEventQueue();
    final offline = AppController(cache: LocalCache(), clock: () => clock, clientFactory: _OfflineUntis.new);
    addTearDown(offline.dispose);
    await offline.initialize();
    for (final w in [-1, 0, 1, 2, 3, 4, 6, 7]) {
      expect(offline.isWeekCached(plus(w)), isTrue, reason: 'stored week $w');
    }
  });

  test('a week loading while WebUntis signs in again is kept', () async {
    seedStorage();
    final client = _SlowWeekUntis(clock: () => mondayMorning);
    final controller = AppController(cache: LocalCache(), clock: () => mondayMorning, clientFactory: () => client);
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(
      await controller.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
      isTrue,
    );
    await controller.refreshAll();
    await pumpEventQueue();

    final far = DateTime(2027, 2, 1); // beyond the month the sync keeps
    client.slow = far;
    final loading = controller.prefetchWeek(far);
    await pumpEventQueue();
    // The session expired: the client signed in again, a sync takes the new one.
    final old = client.session!;
    client.session = UntisSession(
      server: old.server,
      school: old.school,
      username: old.username,
      sessionId: 'renewed',
      personId: old.personId,
      personType: old.personType,
      klasseId: old.klasseId,
    );
    await controller.refreshAll();
    client.release.complete();
    await loading;
    expect(controller.isWeekCached(far), isTrue);
  });

  test('a week of an earlier activation of the profile never overwrites its stored month', () async {
    seedStorage(profiles: const [_profile]);
    final cache = _HookedCache();
    await cache.saveCredentials(
      _profile.id,
      SavedCredentials(server: _profile.server, school: _profile.schoolLoginName, username: _profile.username, password: 'secret'),
    );
    final client = _SlowWeekUntis(clock: () => mondayMorning);
    final controller = AppController(cache: cache, clock: () => mondayMorning, clientFactory: () => client);
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.activateProfile(_profile.id);
    await pumpEventQueue(); // the month is stored
    final week = AppController.currentSchoolWeek(mondayMorning);
    DateTime plus(int weeks) => DateTime(week.year, week.month, week.day + 7 * weeks);

    final far = DateTime(2027, 2, 1);
    client.slow = far;
    final loading = controller.prefetchWeek(far);
    await pumpEventQueue();
    // Tapped again in the profile picker, offline: the old fetch ends while
    // the profile is reset and its stored weeks are not read yet.
    client.offline = true;
    cache.afterLastProfile = () async {
      cache.afterLastProfile = null;
      client.release.complete();
      await loading;
    };
    await controller.activateProfile(_profile.id);
    await pumpEventQueue();
    for (var w = -1; w <= 4; w++) {
      expect(controller.isWeekCached(plus(w)), isTrue, reason: 'stored week $w');
    }
  });

  test('on a weekend the stored month is the one around the coming school week', () async {
    final saturday = DateTime(2026, 12, 5, 10);
    seedStorage();
    final client = _EmptyUntis(clock: () => saturday);
    final online = AppController(cache: LocalCache(), clock: () => saturday, clientFactory: () => client);
    await online.initialize();
    expect(
      await online.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
      isTrue,
    );
    await online.refreshAll();
    await pumpEventQueue();
    final week = AppController.currentSchoolWeek(saturday); // Monday 7 December
    DateTime plus(int weeks) => DateTime(week.year, week.month, week.day + 7 * weeks);
    // Earlier weeks, as the snapshot of the week before holds them: nine in all.
    for (final w in [-2, -3, -4]) {
      await online.loadWeek(plus(w));
    }
    await pumpEventQueue();
    online.dispose();

    final offline = AppController(cache: LocalCache(), clock: () => saturday, clientFactory: _OfflineUntis.new);
    addTearDown(offline.dispose);
    await offline.initialize();
    for (var w = -1; w <= 4; w++) {
      expect(offline.isWeekCached(plus(w)), isTrue, reason: 'school week $w');
    }
  });

  test('a background sync stamps lastSyncedAt and keeps the school year', () async {
    seedStorage(profiles: const [_profile]);
    final cache = LocalCache();
    await cache.saveCredentials(
      _profile.id,
      const SavedCredentials(
        server: 'htbla-grieskirchen.webuntis.com',
        school: 'htbla-grieskirchen',
        username: 'max',
        password: 'secret',
      ),
    );
    const year = SchoolYear(id: 7, name: '2026/2027', startDate: 20260907, endDate: 20270702);
    await cache.saveSnapshot(_profile.id, 'meta', {'schoolYear': year.toJson()});

    final later = mondayMorning.add(const Duration(hours: 30));
    await BackgroundSync.runSyncJob(cache: cache, clock: later, untis: DemoUntisClient(clock: () => later));

    final meta = await cache.loadSnapshot(_profile.id, 'meta');
    expect(meta?['lastSyncedAt'], later.toIso8601String());
    expect(meta?['schoolYear'], year.toJson());
  });

  test('course downloads go with "clear cache" and with a removed profile', () async {
    final base = Directory.systemTemp.createTempSync('schulpult_files_');
    addTearDown(() => base.deleteSync(recursive: true));
    final platformBase = MaterialFiles.base;
    MaterialFiles.base = () async => base;
    addTearDown(() => MaterialFiles.base = platformBase);
    const a = SchoolProfile(id: 'a', server: 'a.webuntis.com', schoolLoginName: 'a', username: 'max', schoolDisplayName: 'A');
    const b = SchoolProfile(id: 'b', server: 'b.webuntis.com', schoolLoginName: 'b', username: 'eva', schoolDisplayName: 'B');
    seedStorage(profiles: const [a, b]);
    for (final p in const [a, b]) {
      await LocalCache().saveCredentials(
        p.id,
        SavedCredentials(server: p.server, school: p.schoolLoginName, username: p.username, password: 'secret'),
      );
    }
    File kept(String profile) => File('${base.path}/eduvidual/$profile/11/1-3/skript.pdf')
      ..createSync(recursive: true)
      ..writeAsStringSync('pdf');
    final ofA = kept('a');
    final ofB = kept('b');
    final controller = controllerWith(() => _EmptyUntis(clock: () => mondayMorning), now: mondayMorning);
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.activateProfile('a');

    await controller.removeProfile('b');
    expect(ofB.existsSync(), isFalse, reason: 'removed profile');
    expect(ofA.existsSync(), isTrue);
    await controller.clearCache();
    expect(ofA.existsSync(), isFalse, reason: 'clear cache');
  });

  test('a removed profile gives back its Android folder, unless another profile syncs there', () async {
    const tree = 'content://com.android.externalstorage.documents/tree/primary%3ASchule';
    const other = 'content://com.android.externalstorage.documents/tree/primary%3AEva';
    final released = <String>[];
    final platformRelease = EduvidualStore.releaseGrant;
    EduvidualStore.releaseGrant = (folder) async => released.add(folder);
    addTearDown(() => EduvidualStore.releaseGrant = platformRelease);
    const a = SchoolProfile(id: 'a', server: 'a.webuntis.com', schoolLoginName: 'a', username: 'max', schoolDisplayName: 'A');
    const b = SchoolProfile(id: 'b', server: 'b.webuntis.com', schoolLoginName: 'b', username: 'eva', schoolDisplayName: 'B');
    const c = SchoolProfile(id: 'c', server: 'c.webuntis.com', schoolLoginName: 'c', username: 'tom', schoolDisplayName: 'C');
    seedStorage(profiles: const [a, b, c]);
    for (final p in const [a, b, c]) {
      await LocalCache().saveCredentials(
        p.id,
        SavedCredentials(server: p.server, school: p.schoolLoginName, username: p.username, password: 'secret'),
      );
    }
    await LocalCache().saveSnapshot('b', EduvidualStore.doneKey, {'docsFolder': tree});
    await LocalCache().saveSnapshot('c', EduvidualStore.doneKey, {'docsFolder': other});
    final controller = controllerWith(() => _EmptyUntis(clock: () => mondayMorning), now: mondayMorning);
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.activateProfile('a');
    await controller.eduvidual.setDocsFolder(tree);

    await controller.removeProfile('b');
    expect(released, isEmpty, reason: 'a, the active profile, syncs there too');
    await controller.removeProfile('c');
    expect(released, [other]);

    await controller.eduvidual.setDocsFolder(null);
    await controller.eduvidual.releaseDocsFolder(tree);
    expect(released, [other, tree], reason: 'no profile uses it any more');
    await controller.eduvidual.releaseDocsFolder('/home/max/Schule');
    expect(released, hasLength(2), reason: 'only Android folders have a permission');
  });

  test('teacher filter: without master data teachers, the ones from the timetable', () async {
    seedStorage();
    final controller = AppController(
      cache: LocalCache(),
      clock: () => mondayMorning,
      clientFactory: () => _NoTeachersUntis(clock: () => mondayMorning),
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(
      await controller.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
      isTrue,
    );
    await controller.refreshAll();
    await pumpEventQueue();

    expect(controller.masterData.teachers, isEmpty);
    final seen = {for (final l in controller.knownLessons) for (final t in l.teachers) t.id};
    expect(seen, isNotEmpty);
    expect(controller.teachers.map((t) => t.id).toSet(), seen);
    expect(controller.teachers.every((t) => t.name.isNotEmpty), isTrue);

    // The filter loads the day of all classes: their teachers join the list.
    await controller.loadSchoolDaySnapshot(mondayMorning);
    final school = {for (final l in controller.schoolDayLessons) for (final t in l.teachers) t.id};
    expect(school.difference(seen), isNotEmpty, reason: 'other classes have other teachers');
    expect(controller.teachers.map((t) => t.id).toSet(), {...seen, ...school});
  });
}
