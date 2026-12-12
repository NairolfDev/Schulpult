import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/models/grades.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/core/sync/device_sync.dart';
import 'package:units/core/sync/sync_merge.dart';
import 'package:units/state/app_controller.dart';

import 'support/harness.dart';

/// Sync login and state in memory: each "device" its own.
class _DeviceCache extends LocalCache {
  Map<String, dynamic>? account;
  final states = <String, Map<String, dynamic>>{};

  @override
  Future<Map<String, dynamic>?> loadSyncAccount() async => account;
  @override
  Future<void> saveSyncAccount(Map<String, dynamic>? a) async => account = a;
  @override
  Future<Map<String, dynamic>?> loadSyncState(String key) async => states[key];
  @override
  Future<void> saveSyncState(String key, Map<String, dynamic>? data) async =>
      data == null ? states.remove(key) : states[key] = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
  @override
  Future<void> clearSyncStates() async => states.clear();
}

/// Just enough of Firebase Auth and Firestore REST, with update-time
/// preconditions like the real thing.
class _FakeFirebase {
  final docs = <String, Map<String, dynamic>>{}; // name → fields
  final times = <String, String>{};
  var _clock = 0;
  var commits = 0;

  late final client = MockClient((req) async {
    final url = req.url.toString();
    if (url.contains('accounts:signInWithPassword') || url.contains('accounts:signUp')) {
      return http.Response(jsonEncode({'idToken': 'tok', 'localId': 'uid1', 'refreshToken': 'r', 'expiresIn': '3600', 'email': 'a@b.at'}), 200);
    }
    if (req.headers['Authorization'] != 'Bearer tok') return http.Response('{"error":{"status":"UNAUTHENTICATED"}}', 401);
    if (req.method == 'GET') {
      final name = req.url.path.replaceFirst('/v1/', '');
      final fields = docs[name];
      if (fields == null) return http.Response('{"error":{"status":"NOT_FOUND"}}', 404);
      return http.Response(jsonEncode({'name': name, 'fields': fields, 'updateTime': times[name]}), 200);
    }
    final write = (jsonDecode(req.body)['writes'] as List).single as Map;
    final name = write['update']['name'] as String;
    final pre = write['currentDocument'] as Map;
    if (pre['exists'] == false && docs.containsKey(name) || pre['updateTime'] != null && pre['updateTime'] != times[name]) {
      return http.Response('{"error":{"status":"FAILED_PRECONDITION","message":"stale"}}', 400);
    }
    final fields = docs.putIfAbsent(name, () => {});
    final update = write['update']['fields'] as Map;
    for (final path in (write['updateMask']['fieldPaths'] as List).cast<String>()) {
      final key = path.substring(1, path.length - 1);
      fields[key] = update[key];
    }
    times[name] = 't${++_clock}';
    commits++;
    return http.Response('{"writeResults":[{}]}', 200);
  });
}

const _profile = SchoolProfile(id: 'x', server: 'mese.webuntis.com', schoolLoginName: 'htl', username: 'max');

void main() {
  group('SyncMerge', () {
    test('first sync of a device counts everything as old; the cloud wins ties', () {
      final mine = SyncMerge.stamp(local: {'a': '1', 'b': '2'}, shadow: null, now: 99);
      expect(mine, {'a': const SyncEntry(0, '1'), 'b': const SyncEntry(0, '2')});
      final merged = SyncMerge.merge(mine, {'a': const SyncEntry(0, '9')});
      expect(SyncMerge.values(merged), {'a': '9', 'b': '2'});
    });

    test('edits and deletions get the current time; untouched keys keep theirs', () {
      final shadow = {'a': const SyncEntry(5, '1'), 'b': const SyncEntry(5, '2'), 'c': const SyncEntry(5, '3')};
      final stamped = SyncMerge.stamp(local: {'a': '1', 'b': 'x', 'd': '4'}, shadow: shadow, now: 50);
      expect(stamped, {
        'a': const SyncEntry(5, '1'),
        'b': const SyncEntry(50, 'x'),
        'c': const SyncEntry(50, null),
        'd': const SyncEntry(50, '4'),
      });
    });

    test('a later delete beats an earlier edit and the other way round', () {
      expect(SyncMerge.merge({'a': const SyncEntry(20, null)}, {'a': const SyncEntry(10, '"x"')})['a']!.v, isNull);
      expect(SyncMerge.merge({'a': const SyncEntry(10, null)}, {'a': const SyncEntry(20, '"x"')})['a']!.v, '"x"');
    });

    test('newer value wins per key, not per document', () {
      final merged = SyncMerge.merge(
        {'a': const SyncEntry(30, 'mine'), 'b': const SyncEntry(10, 'mine')},
        {'a': const SyncEntry(20, 'cloud'), 'b': const SyncEntry(40, 'cloud')},
      );
      expect(SyncMerge.values(merged), {'a': 'mine', 'b': 'cloud'});
      expect(SyncMerge.changes(merged, {'a': const SyncEntry(20, 'cloud'), 'b': const SyncEntry(40, 'cloud')}).keys, ['a']);
    });

    test('auto entries made on a second device do not beat a grade entered elsewhere', () {
      final auto = jsonEncode({'id': 'exam-5', 'source': 'exam', 'actualGrade': null});
      final stamped = SyncMerge.stamp(local: {'g:exam-5': auto}, shadow: {}, now: 900, isAuto: SyncShape.isAuto);
      expect(stamped['g:exam-5']!.t, 0);
      final entered = jsonEncode({'id': 'exam-5', 'source': 'exam', 'actualGrade': 2});
      expect(SyncMerge.merge(stamped, {'g:exam-5': SyncEntry(100, entered)})['g:exam-5']!.v, entered);
    });

    test('profile shape survives a round trip; device settings stay out', () {
      final book = GradeBook(
        entries: [GradeEntry(id: 'g1', subject: 'M', title: 'SA', date: DateTime(2026, 11, 2), actualGrade: 2)],
        subjectWeights: const {'M': CategoryWeights.defaults},
        dismissedExamIds: const {7},
        targetGrades: const {'M': 1},
      );
      final planner = PlannerData(
        todos: [TodoItem(id: 't1', title: 'Lernen', createdAt: DateTime(2026, 11, 1))],
        notes: const {'S:POS': 'Gruppe'},
        homeworkDone: const {42},
      );
      final flat = SyncShape.profile(book.toJson(), planner.toJson());
      final back = SyncShape.applyProfile(flat, const GradeBook().toJson());
      expect(jsonEncode(GradeBook.fromJson(back.gradeBook).toJson()), jsonEncode(book.toJson()));
      expect(jsonEncode(PlannerData.fromJson(back.planner).toJson()), jsonEncode(planner.toJson()));

      final settings = SyncShape.settings(const UserSettings(appLock: true, themeMode: 'dark').toJson());
      expect(settings.containsKey('appLock'), isFalse);
      expect(settings['themeMode'], '"dark"');
      final applied = SyncShape.applySettings(const UserSettings(appLock: true).toJson(), {'appLock': 'false', 'themeMode': '"dark"'});
      expect(applied['appLock'], isTrue);
      expect(applied['themeMode'], 'dark');
    });

    test('keys of newer app versions are never deleted', () {
      final stamped = SyncMerge.stamp(
        local: {'t:a': '1'},
        shadow: {'t:a': const SyncEntry(1, '1'), 'x:future': const SyncEntry(1, '2'), 't:b': const SyncEntry(1, '3')},
        now: 9,
        canDelete: SyncShape.isProfileKey,
      );
      expect(stamped['x:future'], const SyncEntry(1, '2'));
      expect(stamped['t:b'], const SyncEntry(9, null));
    });

    test('the school account id ignores case, spaces and the URL scheme', () {
      const a = SchoolProfile(id: '1', server: 'https://Mese.webuntis.com/', schoolLoginName: ' HTL ', username: 'Max');
      const b = SchoolProfile(id: '2', server: 'mese.webuntis.com', schoolLoginName: 'htl', username: 'max ');
      expect(DeviceSync.profileDocId(a), DeviceSync.profileDocId(b));
      expect(DeviceSync.profileDocId(a), matches(RegExp(r'^p_[0-9a-f]{20}$')));
    });

    test('field paths quote any key', () {
      expect(DeviceSync.fieldPath('n:S:POS'), '`n:S:POS`');
      expect(DeviceSync.fieldPath(r'a`b\c'), r'`a\`b\\c`');
    });
  });

  group('DeviceSync between two devices', () {
    late _FakeFirebase firebase;
    late DateTime now;

    Future<AppController> device(String profileId) async {
      final controller = AppController(cache: _DeviceCache(), clock: () => now, client: DemoUntisClient(clock: () => now));
      await controller.initialize();
      await controller.activateProfile(profileId);
      return controller;
    }

    DeviceSync sync(AppController c) => c.sync..httpForTest = firebase.client;

    setUp(() {
      // Each device has its own local id for the same school account.
      seedStorage(profiles: [
        for (final id in ['p-phone', 'p-pc'])
          SchoolProfile(id: id, server: _profile.server, schoolLoginName: _profile.schoolLoginName, username: _profile.username),
      ]);
      firebase = _FakeFirebase();
      now = DateTime(2026, 12, 12, 10);
    });

    testWidgets('a grade, a setting and a homework tick show up on the other device', (tester) async {
      await tester.runAsync(() async {
        final phone = await device('p-phone');
        final pc = await device('p-pc');
        await sync(phone).signIn('a@b.at', 'pw');
        await sync(pc).signIn('a@b.at', 'pw');

        now = now.add(const Duration(minutes: 1));
        await phone.saveGradeEntry(GradeEntry(id: 'g1', subject: 'AM', title: 'SA 1', date: DateTime(2026, 12, 1), actualGrade: 2));
        await phone.updateSettings(phone.settings.copyWith(themeMode: 'dark'));
        await phone.planner.setHomeworkDone(42, true);
        await phone.sync.syncNow();
        await pc.sync.syncNow();

        expect(pc.gradeBook.entries.single.actualGrade, 2);
        expect(pc.settings.themeMode, 'dark');
        expect(pc.planner.data.homeworkDone, {42});
        expect(firebase.docs.keys, hasLength(2)); // settings + one school account

        // Untick on the PC, delete the grade: both reach the phone.
        now = now.add(const Duration(minutes: 1));
        await pc.planner.setHomeworkDone(42, false);
        await pc.deleteGradeEntry('g1');
        await pc.sync.syncNow();
        await phone.sync.syncNow();
        expect(phone.planner.data.homeworkDone, isEmpty);
        expect(phone.gradeBook.entries, isEmpty);
      });
    });

    testWidgets('offline edits on both sides merge per entry by time', (tester) async {
      await tester.runAsync(() async {
        final phone = await device('p-phone');
        final pc = await device('p-pc');
        await sync(phone).signIn('a@b.at', 'pw');
        await sync(pc).signIn('a@b.at', 'pw');

        // Both offline: the phone notes first, the PC later on the same lesson;
        // each also adds its own to-do.
        final offline = MockClient((_) async => throw Exception('offline'));
        phone.sync.httpForTest = offline;
        pc.sync.httpForTest = offline;
        now = now.add(const Duration(minutes: 1));
        await phone.planner.setNote('S:POS', 'Handy');
        await phone.planner.upsertTodo(TodoItem(id: 'a', title: 'Handy', createdAt: now));
        await phone.sync.syncNow();
        expect(phone.sync.error, 'network');
        now = now.add(const Duration(minutes: 1));
        await pc.planner.setNote('S:POS', 'PC');
        await pc.planner.upsertTodo(TodoItem(id: 'b', title: 'PC', createdAt: now));
        await pc.sync.syncNow();

        // Back online, the phone (older note) syncs first anyway.
        now = now.add(const Duration(hours: 1));
        phone.sync.httpForTest = firebase.client;
        pc.sync.httpForTest = firebase.client;
        await phone.sync.syncNow();
        await pc.sync.syncNow();
        await phone.sync.syncNow();
        for (final c in [phone, pc]) {
          expect(c.planner.note('S:POS'), 'PC');
          expect(c.planner.data.todos.map((t) => t.id).toSet(), {'a', 'b'});
          expect(c.sync.error, isNull);
        }
      });
    });

    testWidgets('a profile that is still loading neither stamps nor deletes', (tester) async {
      await tester.runAsync(() async {
        final phone = await device('p-phone');
        await phone.planner.upsertTodo(TodoItem(id: 'a', title: 'Alt', createdAt: now));
        await sync(phone).signIn('a@b.at', 'pw');
        final pc = await device('p-pc');
        pc.planner.reset(); // mid-switch: looks empty
        await sync(pc).signIn('a@b.at', 'pw');
        await pc.sync.syncNow();
        expect(pc.planner.data.todos, isEmpty);
        await pc.activateProfile('p-pc');
        await pc.sync.syncNow();
        await phone.sync.syncNow();
        expect(pc.planner.data.todos.single.id, 'a');
        expect(phone.planner.data.todos.single.id, 'a');
      });
    });

    testWidgets('a new empty device takes the cloud data and wipes nothing', (tester) async {
      await tester.runAsync(() async {
        final phone = await device('p-phone');
        await phone.planner.upsertTodo(TodoItem(id: 'a', title: 'Alt', createdAt: now));
        await sync(phone).signIn('a@b.at', 'pw');
        final pc = await device('p-pc');
        await sync(pc).signIn('a@b.at', 'pw');
        await phone.sync.syncNow();
        expect(pc.planner.data.todos.single.id, 'a');
        expect(phone.planner.data.todos.single.id, 'a');
      });
    });
  });

  // Real wire format against the Auth + Firestore emulators with the deployed
  // rules: SCHULPULT_EMULATOR=1 firebase emulators:exec --only auth,firestore
  //   --project tradinggame-austria-prod "flutter test test/device_sync_test.dart"
  group('DeviceSync against the emulators', () {
    testWidgets('two devices sync through REST and the rules', (tester) async {
      await tester.runAsync(() async {
        HttpOverrides.global = null; // real sockets to localhost
        FirebaseConfig.authHost = 'http://127.0.0.1:9099';
        FirebaseConfig.firestoreHost = 'http://127.0.0.1:8181';
        seedStorage(profiles: [
          for (final id in ['p-phone', 'p-pc'])
            SchoolProfile(id: id, server: _profile.server, schoolLoginName: _profile.schoolLoginName, username: _profile.username),
        ]);
        var now = DateTime.now();
        Future<AppController> device(String id) async {
          final c = AppController(cache: _DeviceCache(), clock: () => now, client: DemoUntisClient(clock: () => now));
          await c.initialize();
          await c.activateProfile(id);
          return c;
        }

        final email = 'e2e${DateTime.now().microsecondsSinceEpoch}@example.com';
        final phone = await device('p-phone');
        final pc = await device('p-pc');
        await phone.sync.signIn(email, 'secret123', create: true);
        await pc.sync.signIn(email, 'secret123');
        expect(phone.sync.error, isNull);

        now = now.add(const Duration(seconds: 5));
        await phone.saveGradeEntry(GradeEntry(id: 'g`1', subject: 'AM', title: 'SA', date: DateTime(2026, 12, 1), actualGrade: 2));
        await phone.planner.setNote('S:POS', 'Gruppe');
        await phone.updateSettings(phone.settings.copyWith(themeMode: 'dark'));
        await phone.sync.syncNow();
        await pc.sync.syncNow();
        expect(phone.sync.error, isNull);
        expect(pc.sync.error, isNull);
        expect(pc.gradeBook.entries.single.actualGrade, 2);
        expect(pc.planner.note('S:POS'), 'Gruppe');
        expect(pc.settings.themeMode, 'dark');

        now = now.add(const Duration(seconds: 5));
        await pc.planner.setNote('S:POS', ''); // delete -> nullValue
        await pc.sync.syncNow();
        await phone.sync.syncNow();
        expect(phone.planner.note('S:POS'), '');
        expect(phone.sync.error, isNull);
      });
    }, skip: Platform.environment['SCHULPULT_EMULATOR'] == null);
  });
}
