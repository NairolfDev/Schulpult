import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/models/course_materials.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/eduvidual_documents.dart';
import 'package:units/core/services/files_bridge.dart';
import 'package:units/core/services/file_download.dart';
import 'package:units/core/services/material_files.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/state/eduvidual_store.dart';
import 'package:units/core/api/demo_untis_client.dart';
import 'package:units/core/api/webuntis_client.dart';
import 'package:units/features/timetable/timetable_screen.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/eduvidual/eduvidual_ui.dart';
import 'package:units/features/tasks/tasks_screen.dart';
import 'package:units/features/timetable/lesson_details.dart';
import 'package:units/features/eduvidual/materials_ui.dart';
import 'package:units/features/grades/grades_screen.dart';
import 'package:units/features/search/global_search.dart';
import 'package:units/core/services/search_index.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

// Synthetic fixtures from SchulSync (tests/fixtures/eduvidual), shaped like
// the documented Moodle answers. No real Eduvidual response was recorded.
String _fixture(String name) => File('test/fixtures/eduvidual/$name.json').readAsStringSync();

http.Response _ok(String body) => http.Response.bytes(utf8.encode(body), 200, headers: {'content-type': 'application/json'});

/// Fake Eduvidual: answers token.php and the REST functions; records requests.
/// [contents] answers `core_course_get_contents` per course id; while
/// [offline] says so, nothing gets through. [allCourses] answers the course
/// list with `classification: all`. [answer] can answer a REST call first
/// (a server error).
MockClient _server(
  List<http.Request> requests, {
  String token = 'token_ok',
  Map<String, String> functions = const {},
  String Function(String courseId)? contents,
  String? allCourses,
  bool Function()? offline,
  http.Response? Function(Map<String, String> call)? answer,
}) {
  return MockClient((request) async {
    if (offline?.call() ?? false) throw http.ClientException('no route to host', request.url);
    requests.add(request);
    final special = request.method == 'POST' ? answer?.call(request.bodyFields) : null;
    if (special != null) return special;
    if (request.method == 'GET') {
      return http.Response.bytes(utf8.encode('pdf'), 200, headers: {'content-type': 'application/pdf'});
    }
    if (request.url.path.endsWith('/login/token.php')) return _ok(_fixture(token));
    final fn = request.bodyFields['wsfunction'];
    if (fn == EduvidualClient.fnCourses && allCourses != null && request.bodyFields['classification'] == 'all') {
      return _ok(allCourses);
    }
    if (functions.containsKey(fn)) return _ok(functions[fn]!);
    if (fn == EduvidualClient.fnContents && contents != null) return _ok(contents(request.bodyFields['courseid']!));
    return switch (fn) {
      EduvidualClient.fnSiteInfo => _ok(_fixture('site_info')),
      EduvidualClient.fnCourses => switch (request.bodyFields['offset']) {
          '0' => _ok(_fixture('courses_page1')),
          '2' => _ok(_fixture('courses_page2')),
          _ => _ok(_fixture('courses_last_empty')),
        },
      EduvidualClient.fnAssignments => _ok(_fixture('assignments')),
      _ => http.Response('{"exception":"x","errorcode":"invalidparameter"}', 200),
    };
  });
}

/// WebUntis that is never reachable (counts the login attempts).
class _OfflineUntis extends DemoUntisClient {
  _OfflineUntis({super.clock});

  int logins = 0;

  @override
  Future<UntisSession> loginWithCredentials(SavedCredentials creds, {String? corsProxyUrl}) {
    logins++;
    throw const UntisNetworkException('no route to host');
  }
}

/// WebUntis whose timetable waits for [gate] while one is set.
class _GatedUntis extends DemoUntisClient {
  _GatedUntis({super.clock});

  Completer<void>? gate;

  @override
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) async {
    await gate?.future;
    return super.getTimetable(elementId: elementId, elementType: elementType, start: start, end: end);
  }
}

/// WebUntis that answers until [offline] is set.
class _FlakyUntis extends DemoUntisClient {
  _FlakyUntis({super.clock});

  bool offline = false;

  @override
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) {
    if (offline) throw const UntisNetworkException('no route to host');
    return super.getTimetable(elementId: elementId, elementType: elementType, start: start, end: end);
  }
}

/// Documents target in memory; records what was written.
class _MemoryTarget implements DocsTarget {
  final files = <String, List<int>>{};
  final modified = <String, DateTime>{};
  final writes = <String>[];

  /// Sizes to report instead of the bytes held (large files).
  final sizes = <String, int>{};

  /// Reports no change times, like some Android folders.
  bool unknownTimes = false;

  /// Time of the next write.
  DateTime now = DateTime(2030);

  /// Writes to these paths throw.
  final failing = <String, Object>{};

  /// Downloaded temp files still on disk when each file was written.
  final leftovers = <int>[];
  final _sources = <File>[];

  @override
  Future<Map<String, ({int size, DateTime? modified})>> list() async =>
      {
        for (final e in files.entries)
          e.key: (size: sizes[e.key] ?? e.value.length, modified: unknownTimes ? null : modified[e.key] ?? now),
      };

  @override
  Future<String?> read(String rel) async => files[rel] == null ? null : utf8.decode(files[rel]!);

  @override
  Future<void> writeFile(String rel, File src) async {
    if (failing[rel] case final e?) throw e;
    leftovers.add(_sources.where((f) => f.existsSync()).length);
    _sources.add(src);
    files[rel] = src.readAsBytesSync();
    modified[rel] = now;
    writes.add(rel);
  }

  @override
  Future<void> writeText(String rel, String text) async {
    if (failing[rel] case final e?) throw e;
    files[rel] = utf8.encode(text);
    modified[rel] = now;
    writes.add(rel);
  }

  @override
  Future<void> delete(String rel) async => files.remove(rel);
}

/// Waits for an Eduvidual sync that is already running. Never starts one
/// (`refresh()` would), so a test cannot pass by syncing itself.
Future<void> _eduvidualIdle(AppController controller) async {
  for (var i = 0; i < 500 && controller.eduvidual.isSyncing; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(controller.eduvidual.isSyncing, isFalse, reason: 'Eduvidual sync did not finish');
}

void main() {
  group('EduvidualClient login', () {
    test('token login sends credentials only in the POST body and reads the account', () async {
      final requests = <http.Request>[];
      final client = EduvidualClient(httpClient: _server(requests));
      final account = await client.login(username: 'max.mustermann', password: 'geheim');

      expect(client.token, 'dummy-wstoken-0001');
      expect(account.fullName, 'Max Mustermann');
      expect(account.userId, 90210);
      final tokenRequest = requests.first;
      expect(tokenRequest.method, 'POST');
      expect(tokenRequest.url.query, isEmpty);
      expect(tokenRequest.bodyFields, {'username': 'max.mustermann', 'password': 'geheim', 'service': 'moodle_mobile_app'});
      for (final r in requests) {
        expect(r.url.toString(), isNot(contains('geheim')));
      }
    });

    test('rejected credentials are an auth error with the Moodle code', () async {
      final client = EduvidualClient(httpClient: _server([], token: 'token_invalid_login'));
      await expectLater(
        client.login(username: 'max', password: 'falsch'),
        throwsA(isA<EduvidualException>()
            .having((e) => e.kind, 'kind', EduvidualErrorKind.auth)
            .having((e) => e.code, 'code', 'invalidlogin')),
      );
    });

    test('disabled web services are reported as unavailable', () async {
      final client = EduvidualClient(httpClient: _server([], token: 'token_service_disabled'));
      await expectLater(
        client.login(username: 'max', password: 'x'),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.unavailable)),
      );
    });

    test('a token without the needed functions is unavailable', () async {
      final client = EduvidualClient(
        httpClient: _server([], functions: {EduvidualClient.fnSiteInfo: _fixture('site_info_missing_functions')}),
      );
      await expectLater(
        client.login(username: 'max', password: 'x'),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.unavailable)),
      );
    });

    test('an expired token is an auth error', () async {
      final client = EduvidualClient(httpClient: _server([], functions: {EduvidualClient.fnSiteInfo: _fixture('invalidtoken')}))
        ..restore('old');
      await expectLater(
        client.siteInfo(),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.auth)),
      );
    });

    test('a login page instead of JSON is never treated as empty data', () async {
      final client = EduvidualClient(
        httpClient: MockClient((_) async => http.Response('<form id="login"><input name="logintoken" value="a"></form>', 200)),
      )..restore('t');
      await expectLater(
        client.courses(),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.auth)),
      );
    });

    test('offline is a network error', () async {
      final client = EduvidualClient(httpClient: MockClient((_) async => throw http.ClientException('no route')))..restore('t');
      await expectLater(
        client.courses(),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.network)),
      );
    });
  });

  group('browser (SSO) login', () {
    test('accepts a correctly signed redirect and extracts the token', () {
      const passport = 'abc123';
      final sig = md5.convert(utf8.encode('https://www.eduvidual.at$passport')).toString();
      final link = 'moodlemobile://token=${base64.encode(utf8.encode('$sig:::secret-token:::private'))}';
      expect(EduvidualClient.tokenFromSsoLink(link, passport: passport), 'secret-token');
    });

    test('rejects a redirect signed for another passport', () {
      final sig = md5.convert(utf8.encode('https://www.eduvidual.atOTHER')).toString();
      final link = 'moodlemobile://token=${base64.encode(utf8.encode('$sig:::t'))}';
      expect(
        () => EduvidualClient.tokenFromSsoLink(link, passport: 'mine'),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.auth)),
      );
    });

    test('launch URL asks for the Moodle app service and our passport', () {
      final uri = EduvidualClient().ssoLaunchUri('p1');
      expect(uri.path, '/admin/tool/mobile/launch.php');
      expect(uri.queryParameters, {'service': 'moodle_mobile_app', 'passport': 'p1', 'urlscheme': 'moodlemobile'});
    });
  });

  group('data', () {
    test('reads all course pages, even when a page is shorter than the limit', () async {
      final requests = <http.Request>[];
      final client = EduvidualClient(httpClient: _server(requests))..restore('t');
      final courses = await client.courses();
      expect(courses.map((c) => c.id), [7001, 7002, 7003, 7004]);
      expect(requests.map((r) => r.bodyFields['offset']), ['0', '2', '4']);
      expect(requests.first.bodyFields['classification'], 'inprogress');
    });

    test('all courses: also past and future ones', () async {
      final requests = <http.Request>[];
      final client = EduvidualClient(httpClient: _server(requests))..restore('t');
      await client.courses(classification: 'all');
      expect(requests.map((r) => r.bodyFields['classification']).toSet(), {'all'});
    });

    test('assignments: course ids as PHP array, due dates, no deadline as null', () async {
      final requests = <http.Request>[];
      final client = EduvidualClient(httpClient: _server(requests))..restore('t');
      final courses = await client.courses();
      requests.clear();
      final assignments = await client.assignments(courses);
      final body = requests.single.bodyFields;
      expect(body['courseids[0]'], '7001');
      expect(body['courseids[3]'], '7004');
      expect(assignments.length, 9);
      final first = assignments.firstWhere((a) => a.cmid == 4101);
      expect(first.courseId, 7001);
      expect(first.due, DateTime.fromMillisecondsSinceEpoch(1792187940 * 1000));
      expect(first.assignId, 301);
    });

    test('never asks for all courses with an empty id list', () async {
      final requests = <http.Request>[];
      final client = EduvidualClient(httpClient: _server(requests))..restore('t');
      expect(await client.assignments(const []), isEmpty);
      expect(requests, isEmpty);
    });

    test('only read-only functions are ever sent', () async {
      final requests = <http.Request>[];
      final client = EduvidualClient(httpClient: _server(requests));
      await client.login(username: 'a', password: 'b');
      await client.assignments(await client.courses());
      await client.submissionStatus(301);
      await client.courseGrades();
      for (final r in requests.where((r) => r.url.path.endsWith('server.php'))) {
        expect(EduvidualClient.readOnlyFunctions, contains(r.bodyFields['wsfunction']));
      }
    });

    test('submission status: submitted, graded with feedback, reopened', () async {
      final graded = EduvidualSubmission.fromJson({
        'lastattempt': {
          'submission': {'status': 'submitted', 'attemptnumber': 0, 'timemodified': 1792000000},
          'gradingstatus': 'graded',
        },
        'feedback': {
          'gradefordisplay': '<span>8,00&nbsp;/ 10,00</span>',
          'plugins': [
            {
              'type': 'comments',
              'editorfields': [
                {'text': '<p>Gut gemacht</p>'},
              ],
            },
          ],
        },
      });
      expect(graded.isSubmitted, isTrue);
      expect(graded.graded, isTrue);
      expect(graded.grade, contains('8,00'));
      expect(graded.feedback, contains('Gut gemacht'));

      final reopened = EduvidualSubmission.fromJson({
        'lastattempt': {
          'submission': {'status': 'reopened', 'attemptnumber': 1},
        },
      });
      expect(reopened.state, EduvidualSubmissionState.reopened);
      final a = const EduvidualAssignment(cmid: 5, courseId: 1, courseName: 'C', name: 'N');
      expect(a.withSubmission(reopened).key, isNot(a.withSubmission(graded).key),
          reason: 'a returned assignment must show up as a new open task');
    });

    test('submission status is null (not a crash) when Moodle refuses it', () async {
      final client = EduvidualClient(
        httpClient: _server([], functions: {EduvidualClient.fnSubmission: '{"exception":"x","errorcode":"nopermissions"}'}),
      )..restore('t');
      expect(await client.submissionStatus(1), isNull);
    });

    test('models survive a JSON round trip (offline cache)', () {
      final a = EduvidualAssignment(
        cmid: 9,
        courseId: 2,
        courseName: 'Mathe',
        name: 'Übung',
        assignId: 3,
        due: DateTime.fromMillisecondsSinceEpoch(1792000000 * 1000),
        intro: '<p>x</p>',
        submission: const EduvidualSubmission(state: EduvidualSubmissionState.submitted, attempt: 0, graded: true, grade: '1'),
      );
      final back = EduvidualAssignment.fromJson(jsonDecode(jsonEncode(a.toJson())) as Map<String, dynamic>);
      expect(back.toJson(), a.toJson());
      final e = EduvidualEvent.fromJson({
        'id': 1,
        'name': 'Quiz fällig',
        'activityname': 'Quiz 3',
        'modulename': 'quiz',
        'timesort': 1792000000,
        'course': {'id': 7, 'fullname': 'Physik'},
        'action': {'url': 'https://www.eduvidual.at/mod/quiz/view.php?id=1', 'actionable': true},
      });
      expect(EduvidualEvent.fromJson(jsonDecode(jsonEncode(e.toJson())) as Map<String, dynamic>).toJson(), e.toJson());
      expect(e.name, 'Quiz 3');
      expect(e.courseName, 'Physik');
    });

    test('task attachments: read, cached and kept with a new submission state', () async {
      final client = EduvidualClient(httpClient: _server([]))..restore('tok');
      final tasks = await client.assignments(const [
        EduvidualCourse(id: 7001, fullName: 'Softwareentwicklung 4AHITN 2026/27'),
        EduvidualCourse(id: 7002, fullName: 'Mathematik 4AHITN 2026/27'),
      ]);
      final task = tasks.singleWhere((a) => a.cmid == 4107);
      final sheet = task.attachments.single;
      expect(sheet.name, 'angabe.pdf');
      expect(sheet.size, 4096);
      expect(sheet.modified, DateTime.fromMillisecondsSinceEpoch(1789887600 * 1000));
      expect(tasks.where((a) => a.attachments.isNotEmpty), hasLength(1));

      final cached = EduvidualAssignment.fromJson(jsonDecode(jsonEncode(task.toJson())) as Map<String, dynamic>);
      expect(cached.attachments.single.url, sheet.url);
      expect(cached.attachments.single.modified, sheet.modified);
      final graded = cached.withSubmission(const EduvidualSubmission(state: EduvidualSubmissionState.submitted));
      expect(graded.attachments.single.name, 'angabe.pdf');
    });

    test('file links get the token and the web service path', () {
      final client = EduvidualClient()..restore('tok');
      final uri = client.fileUri('https://www.eduvidual.at/pluginfile.php/12/mod_resource/content/1/a.pdf');
      expect(uri.path, '/webservice/pluginfile.php/12/mod_resource/content/1/a.pdf');
      expect(uri.queryParameters['token'], 'tok');
    });

    test('flatten encodes nested params like PHP', () {
      expect(EduvidualClient.flatten({'a': [1, 2], 'b': {'c': true}}), {'a[0]': '1', 'a[1]': '2', 'b[c]': '1'});
    });
  });

  group('EduvidualStore', () {
    // 14 Oct 2026, 10:00: 4107 is one day overdue, 4108 due at midnight today.
    final now = DateTime(2026, 10, 14, 10);

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
    });

    test('stores only the token, caches everything and works offline', () async {
      final cache = LocalCache();
      final store = EduvidualStore(cache: cache, clock: () => now, clientFactory: () => EduvidualClient(httpClient: _server([])));
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');

      expect(await cache.loadEduvidualToken('p1'), 'dummy-wstoken-0001');
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains('geheim')));
      }
      expect(store.courses.length, 4);
      expect(store.open.map((a) => a.cmid).take(2), [4107, 4108]);
      expect(store.open.any((a) => a.cmid == 4104), isFalse, reason: 'no deadline');

      // New start without network: the cached data shows right away.
      final offline = EduvidualStore(
        cache: cache,
        clock: () => now,
        clientFactory: () => EduvidualClient(httpClient: MockClient((_) async => throw http.ClientException('offline'))),
      );
      await offline.load('p1');
      expect(offline.isConnected, isTrue);
      expect(offline.open.length, store.open.length);
      await offline.refresh();
      expect(offline.error?.kind, EduvidualErrorKind.network);
      expect(offline.open.length, store.open.length, reason: 'a failed sync keeps the cache');
    });

    test('a broken extra (grades/events: HTTP 500) does not break the sync', () async {
      final site = jsonDecode(_fixture('site_info')) as Map<String, dynamic>;
      site['functions'] = [
        ...site['functions'] as List,
        {'name': EduvidualClient.fnCourseGrades, 'version': '1'},
        {'name': EduvidualClient.fnActionEvents, 'version': '1'},
      ];
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () => EduvidualClient(
          httpClient: _server(
            [],
            functions: {EduvidualClient.fnSiteInfo: jsonEncode(site)},
            answer: (call) => {EduvidualClient.fnCourseGrades, EduvidualClient.fnActionEvents}.contains(call['wsfunction'])
                ? http.Response('<h1>500</h1>', 500)
                : null,
          ),
        ),
      );
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.refresh();

      expect(store.error, isNull);
      expect(store.courses.length, 4);
      expect(store.open, isNotEmpty);
    });

    test('course contents: lean cache offline, at most every 6 h, never from a plain refresh', () async {
      final contents = jsonEncode([
        {
          'id': 1,
          'name': 'Woche 1',
          'summary': '<p>SUMMARY <img src="data:image/png;base64,AAAA"></p>',
          'modules': [
            {
              'id': 501,
              'name': 'Skriptum',
              'modname': 'resource',
              'url': 'https://www.eduvidual.at/mod/resource/view.php?id=501',
              'description': '<p>DESCRIPTION</p>',
              'contents': [
                {
                  'type': 'file',
                  'filename': 'skript.pdf',
                  'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/1/mod_resource/content/1/skript.pdf',
                  'filesize': 1234,
                  'filepath': '/',
                  'timemodified': 1790000000,
                  'mimetype': 'application/pdf',
                },
              ],
            },
          ],
        },
      ]);
      var clock = now;
      final requests = <http.Request>[];
      int contentCalls() => requests.where((r) => r.bodyFields['wsfunction'] == EduvidualClient.fnContents).length;
      EduvidualClient online() =>
          EduvidualClient(httpClient: _server(requests, functions: {EduvidualClient.fnContents: contents}));
      EduvidualClient offline() =>
          EduvidualClient(httpClient: MockClient((_) async => throw http.ClientException('offline')));
      final cache = LocalCache();
      final store = EduvidualStore(cache: cache, clock: () => clock, clientFactory: online);
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.prefetchContents(); // joins the run connect started
      expect(contentCalls(), 4, reason: 'each current course once');
      clock = now.add(const Duration(hours: 5));
      await store.prefetchContents();
      expect(contentCalls(), 4, reason: 'fresh for 6 h');

      // The cache is lean: names and files, no HTML texts.
      final prefs = await SharedPreferences.getInstance();
      final raw = [
        for (final k in prefs.getKeys())
          if (k.endsWith(EduvidualStore.contentsKey)) '${prefs.get(k)}',
      ].single;
      expect(raw, contains('skript.pdf'));
      expect(raw, isNot(contains('SUMMARY')));
      expect(raw, isNot(contains('DESCRIPTION')));

      // A plain refresh (the background job) never asks for contents.
      final plain = EduvidualStore(cache: cache, clock: () => clock, clientFactory: online);
      addTearDown(plain.dispose);
      await plain.load('p1');
      await plain.refresh();
      expect(plain.courses, isNotEmpty);
      expect(contentCalls(), 4);

      // Offline the course page comes from the cache.
      final away = EduvidualStore(cache: cache, clock: () => clock, clientFactory: offline);
      addTearDown(away.dispose);
      await away.load('p1');
      final module = (await away.courseContents(7001)).single.modules.single;
      expect(module.files.single.name, 'skript.pdf');
      expect(module.description, isEmpty);

      clock = now.add(const Duration(hours: 7));
      await store.prefetchContents();
      expect(contentCalls(), 8, reason: 'refetched after 6 h');

      // Disconnecting forgets them.
      await away.disconnect();
      await expectLater(away.courseContents(7001), throwsA(isA<EduvidualException>()));
      final later = EduvidualStore(cache: cache, clock: () => clock, clientFactory: offline);
      addTearDown(later.dispose);
      await later.load('p1');
      await expectLater(later.courseContents(7001), throwsA(isA<EduvidualException>()));
    });

    test('documents folder: at most every 3 h after a sync, the button always, never from refresh', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      final contents = jsonEncode([
        {
          'id': 1,
          'name': 'Woche 1',
          'summary': '',
          'modules': [
            {
              'id': 601,
              'name': 'Linkliste',
              'modname': 'url',
              'contents': [
                {'type': 'url', 'fileurl': 'https://example.org/'},
              ],
            },
          ],
        },
      ]);
      var served = contents;
      var clock = now;
      EduvidualClient online() => EduvidualClient(httpClient: _server([], contents: (_) => served));
      final cache = LocalCache();
      final store = EduvidualStore(cache: cache, clock: () => clock, clientFactory: online);
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.prefetchContents(); // joins the run connect started
      await store.setDocsFolder(root.path);

      await store.refresh();
      await pumpEventQueue();
      expect(store.docsResult, isNull, reason: 'a plain refresh never syncs the folder');

      await store.foregroundExtras();
      final first = store.docsResult;
      expect(first, isNotNull);
      expect(File('${root.path}/Mathematik 4AHITN 2026 27/00 Woche 1/Linkliste.md').existsSync(), isTrue);

      clock = now.add(const Duration(hours: 1));
      await store.foregroundExtras();
      expect(store.docsResult, same(first), reason: 'not again within 3 h');
      // The teacher adds a link; the button asks Eduvidual, not this session's copy.
      served = contents.replaceFirst('"modules":[', '"modules":[{"id":602,"name":"Neue Links","modname":"url","contents":[{"type":"url","fileurl":"https://example.org/neu"}]},');
      expect(served, isNot(contents));
      await store.syncDocuments();
      expect(store.docsResult, isNot(same(first)), reason: 'the button always syncs');
      expect(File('${root.path}/Mathematik 4AHITN 2026 27/00 Woche 1/Neue Links.md').existsSync(), isTrue, reason: 'what is new arrives');

      // A new start keeps the sync time.
      final again = EduvidualStore(cache: cache, clock: () => clock, clientFactory: online);
      addTearDown(again.dispose);
      await again.load('p1');
      await again.foregroundExtras();
      expect(again.docsResult, isNull, reason: 'synced an hour ago');
      clock = now.add(const Duration(hours: 4));
      await again.foregroundExtras();
      expect(again.docsResult, isNotNull);
    });

    test('a file the folder sync brings is not "new" once its subject is opened', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      String sheet(int id, DateTime modified) => jsonEncode({
            'id': id,
            'name': 'Blatt $id',
            'modname': 'resource',
            'contents': [
              {
                'type': 'file',
                'filename': 'blatt$id.pdf',
                'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/$id/blatt$id.pdf',
                'filesize': 3,
                'timemodified': modified.millisecondsSinceEpoch ~/ 1000,
              },
            ],
          });
      var sheets = [sheet(1, now.subtract(const Duration(days: 1)))];
      var clock = now;
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => clock,
        clientFactory: () => EduvidualClient(
          httpClient: _server([], contents: (id) => id == '7001' ? '[{"name":"Woche 1","summary":"","modules":[${sheets.join(',')}]}]' : '[]'),
        ),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.prefetchContents();
      await store.setDocsFolder(root.path);

      // The teacher uploads a sheet an hour later; the folder sync at 4 h brings it.
      sheets = [...sheets, sheet(2, now.add(const Duration(hours: 1)))];
      clock = now.add(const Duration(hours: 4));
      await store.syncDocuments();
      final course = store.currentCourses.firstWhere((c) => c.id == 7001);
      final added = materialsOf([course], store.contents, const [], siteUrl: store.siteUrl)
          .firstWhere((m) => m.file?.name == 'blatt2.pdf');
      expect(File('${root.path}/Softwareentwicklung 4AHITN 2026 27/00 Woche 1/blatt2.pdf').existsSync(), isTrue);
      await store.markMaterialsSeen('SEW');
      expect(isNewMaterial(added, store.materialsSeen('SEW')), isFalse);
    });

    test('"clear cache" saves the offline course contents again right away', () async {
      var offline = false;
      const profile = SchoolProfile(id: 'p', server: 'demo.webuntis.com', schoolLoginName: 'demo', username: 'max', schoolDisplayName: 'Demo');
      seedStorage(profiles: const [profile]);
      await LocalCache().saveCredentials(
        profile.id,
        SavedCredentials(server: profile.server, school: profile.schoolLoginName, username: profile.username, password: 'secret'),
      );
      final controller = AppController(
        cache: LocalCache(),
        clock: () => mondayMorning,
        clientFactory: () => DemoUntisClient(clock: () => mondayMorning),
        eduvidualClientFactory: () => EduvidualClient(httpClient: _server([], contents: (_) => '[]', offline: () => offline)),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.activateProfile(profile.id);
      await controller.eduvidual.connect(username: 'a', password: 'b');
      await controller.eduvidual.prefetchContents();
      Future<Object?> saved() => LocalCache().loadSnapshot(profile.id, EduvidualStore.contentsKey);
      expect(await saved(), isNotNull);

      await controller.clearCache();
      await pumpEventQueue();
      expect(await saved(), isNotNull, reason: 'for a cold start offline, not only after 6 h');

      // Cleared offline: the next sync online saves them, not one 6 h later.
      offline = true;
      await controller.clearCache();
      await pumpEventQueue();
      expect(await saved(), isNull);
      offline = false;
      await controller.refreshAll();
      await pumpEventQueue();
      expect(await saved(), isNotNull);
    });

    String sheet(int id, DateTime modified) => jsonEncode({
          'id': id,
          'name': 'Blatt $id',
          'modname': 'resource',
          'contents': [
            {
              'type': 'file',
              'filename': 'blatt$id.pdf',
              'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/$id/blatt$id.pdf',
              'filesize': 3,
              'timemodified': modified.millisecondsSinceEpoch ~/ 1000,
            },
          ],
        });
    String week(List<String> sheets) => '[{"name":"Woche 1","summary":"","modules":[${sheets.join(',')}]}]';

    test('the folder sync and the contents: once when both are due, no fetch for a folder sync that fails first', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      final requests = <http.Request>[];
      var clock = now;
      var broken = false;
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => clock,
        clientFactory: () => EduvidualClient(
          httpClient: _server(
            requests,
            contents: (id) => id == '7001' ? week([sheet(1, now)]) : '[]',
            answer: (call) => broken && call['wsfunction'] == EduvidualClient.fnCourses && call['classification'] == 'all'
                ? http.Response('', 503)
                : null,
          ),
        ),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.prefetchContents();
      await store.setDocsFolder(root.path);
      int calls(int course) => requests
          .where((r) => r.method == 'POST' && r.bodyFields['wsfunction'] == EduvidualClient.fnContents && r.bodyFields['courseid'] == '$course')
          .length;

      // 7 h later both are due: the folder sync's fetch is the prefetch too.
      clock = now.add(const Duration(hours: 7));
      final before = {for (final c in store.currentCourses) c.id: calls(c.id)};
      await store.foregroundExtras();
      expect(store.docsError, isNull);
      expect({for (final c in store.currentCourses) c.id: calls(c.id) - before[c.id]!}, {for (final c in store.currentCourses) c.id: 1});

      // The course list fails before the folder sync gets to the contents:
      // the contents of 7 h ago are still fresh, nothing is fetched again.
      broken = true;
      clock = now.add(const Duration(hours: 11));
      final contents = requests.length;
      await store.foregroundExtras();
      expect(store.docsError, isNotNull);
      expect(requests.skip(contents).where((r) => r.method == 'POST' && r.bodyFields['wsfunction'] == EduvidualClient.fnContents), isEmpty);

      // Still failing early 6 h after the last fetch: the prefetch runs anyway.
      clock = now.add(const Duration(hours: 13));
      final earlier = {for (final c in store.currentCourses) c.id: calls(c.id)};
      await store.foregroundExtras();
      expect(store.docsError, isNotNull);
      expect({for (final c in store.currentCourses) c.id: calls(c.id) - earlier[c.id]!}, {for (final c in store.currentCourses) c.id: 1});
    });

    test('"clear cache" with the folder sync due fetches the contents once; the next profile keeps its 6 h pause', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      final requests = <http.Request>[];
      var clock = now;
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => clock,
        clientFactory: () => EduvidualClient(httpClient: _server(requests, contents: (id) => id == '7001' ? week([sheet(1, now)]) : '[]')),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.prefetchContents();
      await store.setDocsFolder(root.path); // never synced: due
      int calls(int course) => requests
          .where((r) => r.method == 'POST' && r.bodyFields['wsfunction'] == EduvidualClient.fnContents && r.bodyFields['courseid'] == '$course')
          .length;

      // What clearCache does: forget, then the sync's extras.
      clock = now.add(const Duration(hours: 1));
      final before = {for (final c in store.currentCourses) c.id: calls(c.id)};
      store.forgetContentsSync();
      await store.foregroundExtras();
      await pumpEventQueue();
      expect(store.docsError, isNull);
      expect({for (final c in store.currentCourses) c.id: calls(c.id) - before[c.id]!}, {for (final c in store.currentCourses) c.id: 1});

      // Cleared in a profile without Eduvidual: the next profile's contents
      // of an hour ago are still fresh.
      await store.load('p2');
      store.forgetContentsSync();
      await pumpEventQueue();
      await store.load('p1');
      final contents = requests.length;
      await store.prefetchContents();
      expect(requests.skip(contents).where((r) => r.method == 'POST' && r.bodyFields['wsfunction'] == EduvidualClient.fnContents), isEmpty);
    });

    test('a course the folder sync cannot load fresh is listed, not taken from earlier', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      var sheets = [sheet(1, now.subtract(const Duration(days: 1)))];
      var clock = now;
      var down = false;
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => clock,
        clientFactory: () => EduvidualClient(
          httpClient: _server(
            [],
            contents: (id) => id == '7001' ? week(sheets) : '[]',
            answer: (call) => down && call['wsfunction'] == EduvidualClient.fnContents && call['courseid'] == '7001'
                ? http.Response('', 503)
                : null,
          ),
        ),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.prefetchContents(); // this session's copy, without the new sheet
      await store.setDocsFolder(root.path);

      sheets = [...sheets, sheet(2, now.add(const Duration(hours: 1)))];
      down = true;
      clock = now.add(const Duration(hours: 4));
      await store.syncDocuments();
      expect(store.docsResult!.failed, contains('Softwareentwicklung 4AHITN 2026 27'));
    });

    test('"clear cache" offline: a file uploaded since the last fetch is still "neu"', () async {
      var sheets = [sheet(1, now.subtract(const Duration(days: 1)))];
      var clock = now;
      var offline = false;
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => clock,
        clientFactory: () => EduvidualClient(
          httpClient: _server([], contents: (id) => id == '7001' ? week(sheets) : '[]', offline: () => offline),
        ),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.prefetchContents();

      // The teacher uploads a sheet; offline the cache is cleared and the
      // subject opened; then a sync online brings the sheet.
      sheets = [...sheets, sheet(2, now.add(const Duration(hours: 1)))];
      clock = now.add(const Duration(hours: 2));
      offline = true;
      store.forgetContentsSync();
      await store.prefetchContents();
      await store.markMaterialsSeen('SEW');
      offline = false;
      clock = now.add(const Duration(hours: 3));
      await store.prefetchContents();
      final course = store.currentCourses.firstWhere((c) => c.id == 7001);
      final added = materialsOf([course], store.contents, const [], siteUrl: store.siteUrl)
          .firstWhere((m) => m.file?.name == 'blatt2.pdf');
      expect(isNewMaterial(added, store.materialsSeen('SEW')), isTrue, reason: 'never shown before');
    });

    test('"clear cache" during a sync saves the offline course contents again too', () async {
      const profile = SchoolProfile(id: 'p', server: 'demo.webuntis.com', schoolLoginName: 'demo', username: 'max', schoolDisplayName: 'Demo');
      seedStorage(profiles: const [profile]);
      await LocalCache().saveCredentials(
        profile.id,
        SavedCredentials(server: profile.server, school: profile.schoolLoginName, username: profile.username, password: 'secret'),
      );
      final untis = _GatedUntis(clock: () => mondayMorning);
      final controller = AppController(
        cache: LocalCache(),
        clock: () => mondayMorning,
        clientFactory: () => untis,
        eduvidualClientFactory: () => EduvidualClient(httpClient: _server([], contents: (_) => '[]')),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.activateProfile(profile.id);
      await controller.eduvidual.connect(username: 'a', password: 'b');
      await controller.eduvidual.prefetchContents();
      Future<Object?> saved() => LocalCache().loadSnapshot(profile.id, EduvidualStore.contentsKey);
      expect(await saved(), isNotNull);

      // WebUntis is slow; Eduvidual is done and found its contents fresh.
      final gate = untis.gate = Completer<void>();
      final sync = controller.refreshAll();
      await pumpEventQueue();
      while (controller.eduvidual.isSyncing) {
        await pumpEventQueue();
      }
      await pumpEventQueue();
      expect(controller.isSyncing, isTrue);
      final clearing = controller.clearCache();
      await pumpEventQueue();
      gate.complete();
      await clearing;
      await sync;
      await pumpEventQueue();
      expect(await saved(), isNotNull, reason: 'the running sync does not save them again');
    });

    group('"clear cache" with a documents folder', () {
      const profile = SchoolProfile(id: 'p', server: 'demo.webuntis.com', schoolLoginName: 'demo', username: 'max', schoolDisplayName: 'Demo');
      late Directory root;
      late List<http.Request> requests;
      late DateTime clock;
      late AppController controller;
      late _GatedUntis untis;
      Completer<void>? gate; // holds file downloads while set
      var broken = false; // the course list of all years fails
      var downloading = false;

      Future<Object?> saved() => LocalCache().loadSnapshot(profile.id, EduvidualStore.contentsKey);
      bool post(http.Request r, String fn) => r.method == 'POST' && r.bodyFields['wsfunction'] == fn;
      int contents(int course) => requests.where((r) => post(r, EduvidualClient.fnContents) && r.bodyFields['courseid'] == '$course').length;
      // Folder sync attempts: the first page of the course list of all years.
      int allYears() => requests
          .where((r) => post(r, EduvidualClient.fnCourses) && r.bodyFields['classification'] == 'all' && r.bodyFields['offset'] == '0')
          .length;
      Future<void> settle() async {
        do {
          await pumpEventQueue();
        } while (controller.eduvidual.docsSyncing || controller.isSyncing);
        await pumpEventQueue();
      }

      setUp(() async {
        root = Directory.systemTemp.createTempSync('schulpult_docs_');
        addTearDown(() => root.deleteSync(recursive: true));
        requests = [];
        clock = mondayMorning;
        gate = null;
        broken = false;
        downloading = false;
        seedStorage(profiles: const [profile]);
        await LocalCache().saveCredentials(
          profile.id,
          SavedCredentials(server: profile.server, school: profile.schoolLoginName, username: profile.username, password: 'secret'),
        );
        final server = _server(
          requests,
          contents: (id) => id == '7001' ? week([sheet(1, mondayMorning)]) : '[]',
          answer: (call) => broken && call['wsfunction'] == EduvidualClient.fnCourses && call['classification'] == 'all'
              ? http.Response('', 503)
              : null,
        );
        untis = _GatedUntis(clock: () => clock);
        controller = AppController(
          cache: LocalCache(),
          clock: () => clock,
          clientFactory: () => untis,
          eduvidualClientFactory: () => EduvidualClient(
            httpClient: MockClient((r) async {
              if (r.method == 'GET') {
                downloading = true;
                await gate?.future;
              }
              final copy = http.Request(r.method, r.url)
                ..headers.addAll(r.headers)
                ..bodyBytes = r.bodyBytes;
              return http.Response.fromStream(await server.send(copy));
            }),
          ),
        );
        addTearDown(controller.dispose);
        await controller.initialize();
        await controller.activateProfile(profile.id);
        await controller.eduvidual.connect(username: 'a', password: 'b');
        await controller.eduvidual.prefetchContents();
        await settle();
        await controller.eduvidual.setDocsFolder(root.path); // never synced: due
      });

      test('a due folder sync runs once and fetches the contents once', () async {
        final before = {for (final c in controller.eduvidual.currentCourses) c.id: contents(c.id)};
        final lists = allYears();
        await controller.clearCache();
        await settle();
        expect(controller.eduvidual.docsError, isNull);
        expect(allYears() - lists, 1);
        expect(
          {for (final c in controller.eduvidual.currentCourses) c.id: contents(c.id) - before[c.id]!},
          {for (final c in controller.eduvidual.currentCourses) c.id: 1},
        );
        expect(await saved(), isNotNull);

        // Due again, failing before the contents: one attempt, contents saved.
        clock = mondayMorning.add(const Duration(hours: 4));
        broken = true;
        final failing = allYears();
        await controller.clearCache();
        await settle();
        expect(controller.eduvidual.docsError, isNotNull);
        expect(allYears() - failing, 1, reason: 'one folder sync for one clear');
        expect(await saved(), isNotNull);
      });

      test('while a folder sync downloads, the contents are saved again right away', () async {
        gate = Completer<void>();
        final sync = controller.eduvidual.syncDocuments(); // past its contents, then waits for a file
        while (!downloading) {
          await pumpEventQueue();
        }
        await controller.clearCache();
        await pumpEventQueue();
        expect(await saved(), isNotNull, reason: 'not only once the folder sync is done');
        gate!.complete();
        await sync;
        await settle();
        expect(File('${root.path}/Softwareentwicklung 4AHITN 2026 27/00 Woche 1/blatt1.pdf').existsSync(), isTrue);
      });

      test('a clear during a sync does not wait for the folder sync it started', () async {
        untis.gate = Completer<void>();
        gate = Completer<void>();
        final sync = controller.refreshAll();
        while (!downloading) {
          await pumpEventQueue(); // its folder sync waits for a file
        }
        expect(controller.isSyncing, isTrue);
        var cleared = false;
        final clearing = controller.clearCache().then((_) => cleared = true);
        await pumpEventQueue();
        untis.gate!.complete();
        await sync;
        await pumpEventQueue();
        expect(cleared, isTrue, reason: 'the confirmation does not wait for the downloads');
        expect(controller.eduvidual.docsSyncing, isTrue);
        gate!.complete();
        await clearing;
        await settle();
        expect(await saved(), isNotNull);
      });
    });

    test('course files: downloaded once, a new version replaces the old, gone after disconnect', () async {
      final base = Directory.systemTemp.createTempSync('schulpult_files_');
      addTearDown(() => base.deleteSync(recursive: true));
      final platformBase = MaterialFiles.base;
      MaterialFiles.base = () async => base;
      addTearDown(() => MaterialFiles.base = platformBase);
      final requests = <http.Request>[];
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () => EduvidualClient(httpClient: _server(requests)),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      CourseMaterial script(int day) => CourseMaterial(
            courseId: 7001,
            moduleId: 11,
            module: 'resource',
            name: 'Skriptum',
            subtitle: 'Woche 1',
            file: EduvidualFile(
              name: 'skript.pdf',
              url: 'https://www.eduvidual.at/webservice/pluginfile.php/1/skript.pdf',
              size: 3,
              modified: DateTime(2026, 10, day),
            ),
          );
      int downloads() => requests.where((r) => r.method == 'GET').length;

      expect(store.localFile(script(1)), isNull);
      final first = await store.download(script(1));
      expect(await store.download(script(1)), isA<File>().having((f) => f.path, 'path', first.path));
      expect(downloads(), 1, reason: 'opened twice, loaded once');
      expect(store.localFile(script(1))?.path, first.path);

      if (Platform.isWindows) {
        expect(File('${first.path}:Zone.Identifier').readAsStringSync(), contains('ZoneId=3'), reason: 'marked as downloaded');
      }
      final killed = File('${MaterialFiles.fileFor(base, 'p1', script(3)).path}.part')
        ..createSync(recursive: true)
        ..writeAsStringSync('half');

      final second = await store.download(script(5));
      expect(downloads(), 2);
      expect(second.readAsStringSync(), 'pdf');
      expect(first.existsSync(), isFalse, reason: 'the new version replaces the old one');
      expect(killed.existsSync(), isFalse, reason: 'a killed download of an old version goes too');
      expect(first.parent.existsSync(), isFalse, reason: 'no empty version folders');
      expect(killed.parent.existsSync(), isFalse);

      await store.disconnect();
      expect(Directory('${base.path}/eduvidual/p1').existsSync(), isFalse);
      expect(store.localFile(script(5)), isNull);
    });

    test('documents folder: courses of old school years go to their year', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      final requests = <http.Request>[];
      final past = jsonEncode({
        'courses': [
          {'id': 6001, 'fullname': 'SJ 25/26 4B DBI', 'shortname': 'DBI-4B', 'visible': 1},
        ],
      });
      final contents = jsonEncode([
        {
          'name': 'Woche 1',
          'modules': [
            {'id': 21, 'name': 'Blatt', 'modname': 'resource', 'contents': [
              {'type': 'file', 'filename': 'blatt.pdf', 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/1/blatt.pdf', 'filesize': 3},
            ]},
          ],
        },
      ]);
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () =>
            EduvidualClient(httpClient: _server(requests, contents: (id) => id == '6001' ? contents : '[]', allCourses: past)),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      expect(store.courses.map((c) => c.id), isNot(contains(6001)), reason: 'only current courses in the app');
      await store.setDocsFolder(root.path);
      await store.syncDocuments();

      expect(store.docsError, isNull);
      expect(File('${root.path}/2025-26/DBI/00 Woche 1/blatt.pdf').readAsStringSync(), 'pdf');
      expect(requests.where((r) => r.method == 'POST' && r.bodyFields['classification'] == 'all'), isNotEmpty);
      expect(store.contents.containsKey(6001), isFalse, reason: 'old years are not kept in memory');
    });

    test('documents folder: one run at a time, the size limit applies, a higher one loads again', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      final requests = <http.Request>[];
      const url = 'https://www.eduvidual.at/webservice/pluginfile.php/9/vortrag.mp4';
      final contents = jsonEncode([
        {
          'name': 'Woche 1',
          'modules': [
            {'id': 4, 'name': 'Vortrag', 'modname': 'resource', 'url': 'https://www.eduvidual.at/mod/resource/view.php?id=4', 'contents': [
              {'type': 'file', 'filename': 'vortrag.mp4', 'fileurl': url, 'filesize': 300 * 1024 * 1024},
            ]},
          ],
        },
      ]);
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () => EduvidualClient(httpClient: _server(requests, contents: (id) => id == '7001' ? contents : '[]')),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await pumpEventQueue();
      await store.setDocsFolder(root.path);
      requests.clear();
      final dir = '${root.path}/Softwareentwicklung 4AHITN 2026 27/00 Woche 1';

      final first = store.syncDocuments();
      expect(identical(store.syncDocuments(), first), isTrue, reason: 'joined');
      await first;
      expect(
        requests.where((r) => r.method == 'POST' && r.bodyFields['classification'] == 'all' && r.bodyFields['offset'] == '0'),
        hasLength(1),
        reason: 'one run',
      );
      expect(File('$dir/vortrag.mp4 (zu groß).md').existsSync(), isTrue, reason: '300 MB over the 200 MB at first');
      expect(requests.where((r) => r.method == 'GET'), isEmpty);
      expect(store.docsResult?.skipped, 1);

      final running = store.syncDocuments();
      await Future<void>.delayed(Duration.zero);
      expect(store.docsSyncing, isTrue);
      await store.setDocsLimitMb(1000);
      final raised = store.syncDocuments();
      expect(identical(raised, running), isFalse, reason: 'the running one still has 200 MB');
      await raised;
      expect(File('$dir/vortrag.mp4').existsSync(), isTrue);
      expect(File('$dir/vortrag.mp4 (zu groß).md').existsSync(), isFalse);
      expect(store.docsResult?.skipped, 0);
    });

    test('size limit of the documents folder: 200 MB at first, kept per profile', () async {
      final cache = LocalCache();
      final store = EduvidualStore(cache: cache, clock: () => now);
      addTearDown(store.dispose);
      await store.load('p1');
      expect(store.docsLimitMb, 200);
      await store.setDocsLimitMb(1000);
      await store.load('p2');
      expect(store.docsLimitMb, 200, reason: 'another profile');
      await store.load('p1');
      expect(store.docsLimitMb, 1000);
    });

    test('documents folder changed during a sync: the new one is synced after it', () async {
      final a = Directory.systemTemp.createTempSync('schulpult_docs_a_');
      final b = Directory.systemTemp.createTempSync('schulpult_docs_b_');
      addTearDown(() => a.deleteSync(recursive: true));
      addTearDown(() => b.deleteSync(recursive: true));
      final contents = jsonEncode([
        {
          'name': 'Woche 1',
          'modules': [
            {'id': 21, 'name': 'Blatt', 'modname': 'resource', 'contents': [
              {'type': 'file', 'filename': 'blatt.pdf', 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/1/blatt.pdf', 'filesize': 3},
            ]},
          ],
        },
      ]);
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () => EduvidualClient(httpClient: _server([], contents: (id) => id == '7001' ? contents : '[]')),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.setDocsFolder(a.path);
      await store.syncDocuments();
      expect(store.docsSyncedAt, isNotNull);

      final running = store.syncDocuments();
      await Future<void>.delayed(Duration.zero);
      expect(store.docsSyncing, isTrue);
      await store.setDocsFolder(b.path);
      expect(store.docsSyncedAt, isNull, reason: 'b was never synced');
      await store.syncDocuments();
      await running;
      expect(File('${b.path}/Softwareentwicklung 4AHITN 2026 27/00 Woche 1/blatt.pdf').existsSync(), isTrue);
      expect(store.docsResult, isNotNull);
      expect(store.docsFolder, b.path);
    });

    test('a folder picked through Android (content://) syncs over the files channel', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('schulpult/files');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final written = <String, String>{};
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = call.arguments as Map;
        switch (call.method) {
          case 'docsList':
            return <String, Object?>{};
          case 'docsWrite':
            written['${args['rel']}'] = args['path'] != null
                ? File(args['path'] as String).readAsStringSync()
                : utf8.decode(args['bytes'] as Uint8List);
            return null;
          default:
            return null;
        }
      });
      final contents = jsonEncode([
        {
          'name': 'Woche 1',
          'modules': [
            {'id': 21, 'name': 'Blatt', 'modname': 'resource', 'contents': [
              {'type': 'file', 'filename': 'blatt.pdf', 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/1/blatt.pdf', 'filesize': 3},
            ]},
          ],
        },
      ]);
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () => EduvidualClient(httpClient: _server([], contents: (id) => id == '7001' ? contents : '[]')),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.setDocsFolder('content://com.android.externalstorage.documents/tree/primary%3ASchule');
      await store.syncDocuments();

      expect(store.docsError, isNull);
      expect(written, {'Softwareentwicklung 4AHITN 2026 27/00 Woche 1/blatt.pdf': 'pdf'});
      expect(store.docsResult?.downloaded, 1);
    });

    test('"Einrichten": Documents/Schulpult, synced at once', () async {
      final docs = Directory.systemTemp.createTempSync('schulpult_documents_');
      addTearDown(() => docs.deleteSync(recursive: true));
      final platformDocs = EduvidualStore.documentsDir;
      EduvidualStore.documentsDir = () async => docs;
      addTearDown(() => EduvidualStore.documentsDir = platformDocs);
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => DateTime(2026, 12, 9),
        clientFactory: () => EduvidualClient(httpClient: _server([], contents: (_) => '[]')),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      expect(store.docsOffered, isFalse);
      await store.useDefaultDocsFolder();
      expect(store.docsFolder, [docs.path, 'Schulpult'].join(Platform.pathSeparator));
      expect(Directory(store.docsFolder!).existsSync(), isTrue);
      expect(store.docsOffered, isTrue);
      expect(store.docsError, isNull);
      expect(store.docsResult, isNotNull, reason: 'synced right away');

      // Set up before the offer existed, then removed.
      await LocalCache().saveSnapshot('p2', EduvidualStore.doneKey, {'docsFolder': docs.path});
      await store.load('p2');
      expect(store.docsFolder, docs.path);
      expect(store.docsOffered, isFalse);
      await store.setDocsFolder(null);
      expect(store.docsOffered, isTrue, reason: 'turned off on purpose: not offered again');
    });

    test('desktop: a complete copy in the documents folder opens without a download', () async {
      final base = Directory.systemTemp.createTempSync('schulpult_files_');
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => base.deleteSync(recursive: true));
      addTearDown(() => root.deleteSync(recursive: true));
      final platformBase = MaterialFiles.base;
      MaterialFiles.base = () async => base;
      addTearDown(() => MaterialFiles.base = platformBase);
      final requests = <http.Request>[];
      final contents = jsonEncode([
        {'name': 'Allgemeines', 'modules': []},
        {
          'name': 'Woche 1',
          'modules': [
            {'id': 11, 'name': 'Skriptum', 'modname': 'resource', 'contents': [
              {'type': 'file', 'filename': 'skript.pdf', 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/1/skript.pdf', 'filesize': 3,
                'timemodified': 1790812800}, // 1 October 2026
            ]},
          ],
        },
      ]);
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () => EduvidualClient(httpClient: _server(requests, contents: (id) => id == '7001' ? contents : '[]')),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      await store.prefetchContents();
      await pumpEventQueue(); // the extras connect started end without a folder
      final m = materialsOf([store.currentCourses.firstWhere((c) => c.id == 7001)], store.contents, const [], siteUrl: store.siteUrl)
          .single;
      int downloads() => requests.where((r) => r.method == 'GET').length;

      final synced = File([root.path, 'Softwareentwicklung 4AHITN 2026 27', '01 Woche 1', 'skript.pdf'].join(Platform.pathSeparator))
        ..createSync(recursive: true)
        ..writeAsStringSync('ab');
      await store.setDocsFolder(root.path); // reads the folder
      expect(store.localFile(m), isNull, reason: 'half synced: not that one');
      synced.writeAsStringSync('abc');
      await store.syncDocuments(); // same size: kept, the folder is read again
      expect(downloads(), 0);
      expect(store.localFile(m)?.path, synced.path);
      expect((await store.download(m)).path, synced.path);
      expect(downloads(), 0, reason: 'the synced copy is used');

      synced.deleteSync();
      expect((await store.download(m)).path, startsWith(base.path));
      expect(downloads(), 1, reason: 'deleted meanwhile: it loads into the cache');
      expect(store.localFile(m)?.path, startsWith(base.path));

      // A copy from before the teacher's version, of the same size (a
      // corrected sheet): not that one until the sync brings the new one.
      synced
        ..writeAsStringSync('abc')
        ..setLastModifiedSync(DateTime(2026, 9, 1));
      await store.setDocsFolder(root.path); // reads the folder again
      expect(store.localFile(m)?.path, startsWith(base.path));
    });

    test('downloaded files: size for the settings, "Clear" keeps the connection', () async {
      final base = Directory.systemTemp.createTempSync('schulpult_files_');
      addTearDown(() => base.deleteSync(recursive: true));
      final platformBase = MaterialFiles.base;
      MaterialFiles.base = () async => base;
      addTearDown(() => MaterialFiles.base = platformBase);
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () => EduvidualClient(httpClient: _server([])),
      );
      addTearDown(store.dispose);
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      final script = CourseMaterial(
        courseId: 7001,
        moduleId: 11,
        module: 'resource',
        name: 'Skriptum',
        subtitle: 'Woche 1',
        file: EduvidualFile(name: 'skript.pdf', url: 'https://www.eduvidual.at/webservice/pluginfile.php/1/skript.pdf', size: 3, modified: DateTime(2026, 10, 1)),
      );

      expect(await store.downloadsSize(), 0);
      final file = await store.download(script);
      expect(await store.downloadsSize(), 3);
      await store.deleteDownloads();
      expect(file.existsSync(), isFalse);
      expect(await store.downloadsSize(), 0);
      expect(store.localFile(script), isNull);
      expect(store.isConnected, isTrue);
    });

    test('"new" marks: nothing is new at first, seen subjects survive a restart', () async {
      var clock = now;
      int ts(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
      var files = [('skript.pdf', DateTime(2026, 10, 1))];
      String contents(String course) => jsonEncode(course != '7003'
          ? []
          : [
              {
                'name': 'Woche 1',
                'modules': [
                  for (final (i, (name, at)) in files.indexed)
                    {'id': 51 + i, 'name': name, 'modname': 'resource', 'contents': [
                      {'type': 'file', 'filename': name, 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/$i/$name', 'filesize': 3, 'timemodified': ts(at)},
                    ]},
                ],
              },
            ]);
      final cache = LocalCache();
      EduvidualStore open() => EduvidualStore(
            cache: cache,
            clock: () => clock,
            clientFactory: () => EduvidualClient(httpClient: _server([], contents: contents)),
          );
      final first = open();
      addTearDown(first.dispose);
      await first.load('p1');
      await first.connect(username: 'max', password: 'geheim');
      await first.prefetchContents();
      List<CourseMaterial> materials(EduvidualStore s) =>
          materialsOf([s.courseById(7003)!], s.contents, const [], siteUrl: s.siteUrl);
      expect(materials(first).single.name, 'skript.pdf');
      expect(materials(first).where((m) => isNewMaterial(m, first.materialsSeen('NVS'))), isEmpty,
          reason: 'what was there at the first fetch is not new');

      // Two days later a new sheet is online; the subject page is opened.
      clock = clock.add(const Duration(days: 2));
      files = [...files, ('blatt.pdf', clock.subtract(const Duration(hours: 3)))];
      await first.prefetchContents(force: true);
      expect(materials(first).where((m) => isNewMaterial(m, first.materialsSeen('NVS'))).map((m) => m.name), ['blatt.pdf']);
      await first.markMaterialsSeen('NVS');
      expect(materials(first).where((m) => isNewMaterial(m, first.materialsSeen('NVS'))), isEmpty);

      final again = open();
      addTearDown(again.dispose);
      await again.load('p1');
      expect(again.materialsSeen('NVS'), clock, reason: 'kept across a restart');
      expect(again.materialsSeen('course:9'), now, reason: 'the baseline as well');
    });

    test('old school years stay out of assignments and deadlines; one entry per quiz', () async {
      final site = jsonDecode(_fixture('site_info')) as Map<String, dynamic>;
      (site['functions'] as List).add({'name': EduvidualClient.fnActionEvents, 'version': '1'});
      final courses = jsonEncode({
        'courses': [
          {'id': 1, 'fullname': 'SJ 26/27 5B DBI', 'shortname': 'DBI'},
          {'id': 2, 'fullname': 'SJ 24/25 4A WMC', 'shortname': 'WMC'},
          {'id': 3, 'fullname': 'Schuljahresübergreifend 4X Englisch - Meyrhuber', 'shortname': 'E'},
        ],
        'nextoffset': 0, // one page
      });
      int ts(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
      Map<String, dynamic> event(int id, String module, int course, DateTime at, {int? instance}) => {
            'id': id,
            'activityname': 'Aktivität $id',
            'modulename': module,
            'instance': ?instance,
            'timesort': ts(at),
            'course': {'id': course, 'fullname': 'Kurs $course'},
            'action': {'url': 'https://www.eduvidual.at/mod/$module/view.php?id=$id', 'actionable': true},
          };
      final events = jsonEncode({
        'events': [
          event(1, 'quiz', 1, now.add(const Duration(days: 3)), instance: 50), // opens
          event(2, 'quiz', 1, now.add(const Duration(days: 4)), instance: 50), // closes: same quiz
          event(3, 'quiz', 2, now.add(const Duration(days: 5)), instance: 51), // old year
          event(4, 'forum', 3, now.add(const Duration(days: 6))),
          event(5, 'assign', 1, now.add(const Duration(days: 2))),
        ],
      });
      final requests = <http.Request>[];
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () => EduvidualClient(
          httpClient: _server(requests, functions: {
            EduvidualClient.fnSiteInfo: jsonEncode(site),
            EduvidualClient.fnCourses: courses,
            EduvidualClient.fnActionEvents: events,
          }),
        ),
      );
      await store.load('p1');
      await store.connect(username: 'a', password: 'b');

      final asked = requests.where((r) => r.bodyFields['wsfunction'] == EduvidualClient.fnAssignments).single.bodyFields;
      expect(asked.values.where((v) => v == '2'), isEmpty, reason: 'no assignments of the old school year');
      expect(asked.values, containsAll(['1', '3']));
      expect(store.courses.length, 3, reason: 'all courses are kept for the file sync');
      expect(store.currentCourses.map((c) => c.id), [1, 3]);
      expect(store.quizzes.map((e) => e.id), [1], reason: 'one entry per quiz, the earliest date');
      expect(store.otherDeadlines.map((e) => e.id), [4]);
    });

    test('only a submission on Eduvidual makes it done; old overdue work drops out', () async {
      final site = jsonDecode(_fixture('site_info')) as Map<String, dynamic>;
      site['functions'] = [...site['functions'] as List, {'name': EduvidualClient.fnSubmission, 'version': '1'}];
      String? handedIn;
      final store = EduvidualStore(
        cache: LocalCache(),
        clock: () => now,
        clientFactory: () => EduvidualClient(
          httpClient: _server(
            [],
            functions: {EduvidualClient.fnSiteInfo: jsonEncode(site)},
            answer: (call) => call['wsfunction'] == EduvidualClient.fnSubmission
                ? _ok(jsonEncode({
                    'lastattempt': {
                      'submission': {'status': call['assignid'] == handedIn ? 'submitted' : 'new'},
                    },
                  }))
                : null,
          ),
        ),
      );
      await store.load('p1');
      await store.connect(username: 'a', password: 'b');
      final first = store.open.first;
      expect(store.isDone(first), isFalse, reason: 'nothing handed in yet');

      handedIn = '${first.assignId}';
      await store.refresh();
      expect(store.isDone(store.assignments.firstWhere((a) => a.cmid == first.cmid)), isTrue);
      expect(store.open.map((a) => a.cmid), isNot(contains(first.cmid)));

      final late = EduvidualStore(
        cache: LocalCache(),
        clock: () => DateTime(2026, 11, 1),
        clientFactory: () => EduvidualClient(httpClient: _server([])),
      );
      await late.load('p1');
      await late.connect(username: 'a', password: 'b');
      expect(late.open.any((a) => a.cmid == 4107), isFalse, reason: 'more than 14 days overdue');
    });

    test('a rejected token asks to reconnect and keeps the data; disconnect forgets it', () async {
      final cache = LocalCache();
      final functions = <String, String>{};
      final store = EduvidualStore(
        cache: cache,
        clock: () => now,
        clientFactory: () => EduvidualClient(httpClient: _server([], functions: functions)),
      );
      await store.load('p1');
      await store.connect(username: 'a', password: 'b');
      functions[EduvidualClient.fnCourses] = _fixture('invalidtoken');
      await store.refresh();
      expect(store.needsReconnect, isTrue);
      expect(store.assignments, isNotEmpty);

      await store.disconnect();
      expect(store.isConnected, isFalse);
      expect(await cache.loadEduvidualToken('p1'), isNull);
      final again = EduvidualStore(cache: cache, clock: () => now);
      await again.load('p1');
      expect(again.assignments, isEmpty);
    });
  });

  testWidgets('homework tab lists Eduvidual work with the WebUntis homework, without a tick, and opens the details', (tester) async {
    // Demo week; of the fixtures only 4109 (15 Dec) is still open then.
    final now = mondayMorning;
    setWindowSize(tester, const Size(420, 900));
    seedStorage();
    // Built in the real zone: LocalCache starts its storage futures right away.
    final controller = (await tester.runAsync(() async {
      final c = AppController(
        cache: LocalCache(),
        clock: () => now,
        client: DemoUntisClient(clock: () => now),
        eduvidualClientFactory: () => EduvidualClient(httpClient: _server([])),
      );
      await c.initialize();
      await c.startDemo();
      await c.eduvidual.connect(username: 'a', password: 'b');
      return c;
    }))!;
    addTearDown(controller.dispose);
    final ticker = NowTicker(clock: () => now);
    addTearDown(ticker.dispose);
    await tester.pumpWidget(screenApp(controller, const TasksScreen(), ticker: ticker));
    await tester.pumpAndSettle();

    // One tab for both: the WebUntis homework of the demo plus 4109.
    final webUntis = controller.openHomeworks.length;
    expect(find.text('Eduvidual (1)'), findsNothing, reason: 'no separate Eduvidual tab');
    final before = 'Hausübungen (${webUntis + 1})';
    await tester.ensureVisible(find.text(before));
    await tester.pumpAndSettle();
    await tester.tap(find.text(before));
    await tester.pumpAndSettle();
    Finder eduTile() => find.ancestor(of: find.textContaining('Netzwerkplan'), matching: find.byType(EduvidualAssignmentTile));
    expect(eduTile(), findsOneWidget);
    expect(webUntis, greaterThan(0), reason: 'the demo has WebUntis homework');
    final untisTicks = find.byIcon(Icons.radio_button_unchecked).evaluate().where(
        (e) => find.descendant(of: find.byType(EduvidualAssignmentTile), matching: find.byWidget(e.widget)).evaluate().isEmpty);
    expect(untisTicks.length, greaterThanOrEqualTo(webUntis), reason: 'WebUntis homework is listed in the same tab');
    // No tick for Eduvidual: only a submission on Eduvidual makes it done.
    expect(find.descendant(of: eduTile(), matching: find.byType(IconButton)), findsNothing);
    expect(find.descendant(of: eduTile(), matching: find.byIcon(Icons.radio_button_unchecked)), findsOneWidget);
    expect(find.text(before), findsOneWidget);

    await tester.tap(find.text('Alle'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Übung 5: SQL-Abfragen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Übung 5: SQL-Abfragen'));
    await tester.pumpAndSettle();
    expect(find.text('Als erledigt markieren'), findsNothing);
    expect(find.text('Erledigt ist die Aufgabe erst, wenn deine Abgabe auf Eduvidual eingereicht ist.'), findsOneWidget);
    expect(find.text('In Eduvidual öffnen'), findsOneWidget);
  });

  testWidgets('Eduvidual tests join the exams, without doubling a WebUntis exam', (tester) async {
    final now = mondayMorning;
    setWindowSize(tester, const Size(420, 1400));
    seedStorage();
    final site = jsonDecode(_fixture('site_info')) as Map<String, dynamic>;
    (site['functions'] as List).add({'name': EduvidualClient.fnActionEvents, 'version': '1'});
    late String eventsJson;
    final controller = (await tester.runAsync(() async {
      final c = AppController(
        cache: LocalCache(),
        clock: () => now,
        client: DemoUntisClient(clock: () => now),
        eduvidualClientFactory: () => EduvidualClient(
          httpClient: _server([], functions: {
            EduvidualClient.fnSiteInfo: jsonEncode(site),
            EduvidualClient.fnActionEvents: eventsJson, // read when connecting
          }),
        ),
      );
      await c.initialize();
      await c.startDemo();
      final exam = c.upcomingExams.first;
      final year = SchoolYear.fallbackFor(now).start.year % 100;
      final sj = 'SJ $year/${year + 1} 5B';
      final day = parseUntisDate(exam.date);
      int ts(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
      Map<String, dynamic> quiz(int id, String course, DateTime at) => {
            'id': id,
            'activityname': 'Test $id',
            'modulename': 'quiz',
            'instance': id,
            'timesort': ts(at),
            'course': {'id': id, 'fullname': course},
            'action': {'url': 'https://www.eduvidual.at/mod/quiz/view.php?id=$id', 'actionable': true},
          };
      eventsJson = jsonEncode({
        'events': [
          quiz(1, '$sj ${exam.subject}', DateTime(day.year, day.month, day.day, 8)), // same as WebUntis
          quiz(2, '$sj Projektkurs', now.add(const Duration(days: 2))),
        ],
      });
      await c.eduvidual.connect(username: 'a', password: 'b');
      return c;
    }))!;
    addTearDown(controller.dispose);
    expect(controller.eduvidual.quizzes.map((q) => q.id), unorderedEquals([1, 2]));
    expect(controller.eduvidualQuizzes.map((q) => q.id), [2], reason: 'WebUntis already lists test 1');

    final ticker = NowTicker(clock: () => now);
    addTearDown(ticker.dispose);
    await tester.pumpWidget(screenApp(controller, const TasksScreen(), ticker: ticker));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Prüfungen (${controller.upcomingExams.length + 1})'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prüfungen (${controller.upcomingExams.length + 1})'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Test 2'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Tests auf Eduvidual'), findsOneWidget);
    expect(find.text('Test 1'), findsNothing);
  });

  testWidgets('cold start without WebUntis: Eduvidual still syncs, unsaved weeks say so', (tester) async {
    final now = mondayMorning;
    setWindowSize(tester, const Size(900, 900));
    seedStorage(profiles: const [
      SchoolProfile(id: 'a', server: 'x.webuntis.com', schoolLoginName: 'x', username: 'max', schoolDisplayName: 'X'),
    ]);
    final requests = <http.Request>[];
    final untis = _OfflineUntis(clock: () => now);
    final controller = (await tester.runAsync(() async {
      final cache = LocalCache();
      await cache.saveCredentials('a', const SavedCredentials(server: 'x.webuntis.com', school: 'x', username: 'max', password: 'pw'));
      await cache.saveEduvidualToken('a', 'tok');
      final c = AppController(
        cache: cache,
        clock: () => now,
        clientFactory: () => untis,
        eduvidualClientFactory: () => EduvidualClient(httpClient: _server(requests)),
      );
      await c.initialize();
      await _eduvidualIdle(c);
      return c;
    }))!;
    addTearDown(controller.dispose);

    expect(controller.isOffline, isTrue);
    expect(untis.logins, 1);
    expect(requests.any((r) => r.bodyFields['wsfunction'] == EduvidualClient.fnCourses), isTrue,
        reason: 'Eduvidual does not wait for WebUntis');
    expect(controller.eduvidual.courses, isNotEmpty);

    // The desktop timer catches up when the last sync is too old (never here).
    await tester.runAsync(() async {
      await controller.refreshIfOlderThan(const Duration(minutes: 25));
      await _eduvidualIdle(controller);
    });
    expect(untis.logins, 2);

    final ticker = NowTicker(clock: () => now);
    addTearDown(ticker.dispose);
    await tester.pumpWidget(screenApp(controller, const TimetableScreen(), ticker: ticker));
    await tester.pumpAndSettle();
    expect(find.text('Offline nicht gespeichert'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'no endless spinner');
    expect(find.text('Zur aktuellen Woche'), findsNothing, reason: 'already on the current week');

    // Swiped one week too far: a way back.
    await tester.drag(find.byType(PageView).first, const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(controller.selectedWeekStart, DateTime(2026, 12, 7));
    await tester.tap(find.text('Zur aktuellen Woche'));
    await tester.pumpAndSettle();
    expect(controller.selectedWeekStart, AppController.currentSchoolWeek(now));
  });

  testWidgets('network drops mid-session: an unsaved week says so instead of spinning', (tester) async {
    setWindowSize(tester, const Size(900, 900));
    seedStorage();
    final client = _FlakyUntis(clock: () => mondayMorning);
    final controller = controllerWith(() => client, now: mondayMorning);
    await controller.initialize();
    expect(
      await controller.login(server: 'school.webuntis.com', school: 'demo', username: 'max', password: 'secret'),
      isTrue,
    );
    await controller.refreshAll();
    addTearDown(controller.dispose);
    expect(controller.isOffline, isFalse);

    final ticker = NowTicker(clock: () => mondayMorning);
    addTearDown(ticker.dispose);
    await tester.pumpWidget(screenApp(controller, const TimetableScreen(), ticker: ticker));
    await tester.pumpAndSettle();

    // Swipe past the prefetched month (weeks +1 … +4) while the net is gone.
    client.offline = true;
    for (var i = 0; i < 5; i++) {
      await tester.drag(find.byType(PageView).first, const Offset(-700, 0));
      await tester.pumpAndSettle();
    }
    final shown = controller.selectedWeekStart;
    expect(shown, DateTime(2027, 1, 4));
    expect(controller.isWeekCached(shown), isFalse);
    expect(controller.isOffline, isFalse, reason: 'the session stays');
    expect(find.text('Offline nicht gespeichert'), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'no endless spinner');
    expect(find.byType(ModuleIssueNotice), findsNothing, reason: 'one notice, not two');
  });

  testWidgets('materials tab: "new" marks until a subject is opened, large files ask, offline greys out', (tester) async {
    var now = mondayMorning;
    var offline = false;
    var withFiles = false;
    final requests = <http.Request>[];
    int ts(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
    // Netzwerktechnik (7003) is NVS in the demo; the other courses stay empty.
    String contents(String course) => jsonEncode(course != '7003' || !withFiles
        ? []
        : [
            {
              'name': 'Woche 1',
              'modules': [
                {'id': 51, 'name': 'Skriptum', 'modname': 'resource', 'contents': [
                  {'type': 'file', 'filename': 'skript.pdf', 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/51/skript.pdf', 'filesize': 2048, 'timemodified': ts(mondayMorning.add(const Duration(hours: 3)))},
                ]},
                {'id': 52, 'name': 'Videos', 'modname': 'folder', 'contents': [
                  {'type': 'file', 'filename': 'aufzeichnung.mp4', 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/52/aufzeichnung.mp4', 'filesize': 60 * 1024 * 1024, 'timemodified': ts(mondayMorning.add(const Duration(hours: 4)))},
                ]},
                {'id': 53, 'name': 'Doku', 'modname': 'url', 'contents': [
                  {'type': 'url', 'fileurl': 'https://example.org/doku'},
                ]},
              ],
            },
          ]);
    setWindowSize(tester, const Size(420, 1000));
    seedStorage();
    final controller = (await tester.runAsync(() async {
      final c = AppController(
        cache: LocalCache(),
        clock: () => now,
        client: DemoUntisClient(clock: () => now),
        eduvidualClientFactory: () => EduvidualClient(httpClient: _server(requests, contents: contents, offline: () => offline)),
      );
      await c.initialize();
      await c.startDemo();
      await c.eduvidual.connect(username: 'a', password: 'b');
      await c.eduvidual.prefetchContents(); // empty: sets the "new" baseline
      // Seven hours later the teacher has uploaded two files and a link.
      now = now.add(const Duration(hours: 7));
      withFiles = true;
      await c.eduvidual.prefetchContents();
      return c;
    }))!;
    addTearDown(controller.dispose);
    final ticker = NowTicker(clock: () => now);
    addTearDown(ticker.dispose);
    final router = appRouter(controller)..go('/tasks?tab=docs');
    addTearDown(router.dispose);
    await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
    await tester.pumpAndSettle();
    // The grade prompt sheet may open after the first sync; close it.
    if (find.byType(BottomSheet).evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
    }

    Finder row(String label) => find.ancestor(of: find.text(label), matching: find.byType(ListTile));
    const nvs = 'Netzwerktechnik & Verteilte Systeme (NVS)';
    expect(
      [for (final t in tester.widgetList<Tab>(find.byType(Tab))) t.text!.split(' (').first],
      ['Hausübungen', 'Unterlagen', 'Klassenbuch', 'Prüfungen'],
    );
    expect(DefaultTabController.of(tester.element(find.byType(MaterialsTab))).index, 1, reason: '?tab=docs');
    expect(find.descendant(of: row(nvs), matching: find.text('2 neu')), findsOneWidget);
    expect(find.descendant(of: row(nvs), matching: find.text('3 Unterlagen')), findsOneWidget);
    expect(find.text('Weitere Kurse'), findsOneWidget, reason: 'Softwareentwicklung has no subject');

    await tester.tap(row(nvs));
    await tester.pumpAndSettle();
    expect(find.text('aufzeichnung.mp4'), findsOneWidget);
    expect(find.text('neu'), findsNWidgets(2), reason: 'the marks stay for this visit');
    // A link to the page shown (a search hit for one of its files) keeps it.
    router.go(materialsLink(subject: 'NVS'));
    await tester.pumpAndSettle();
    expect(find.text('neu'), findsNWidgets(2), reason: 'the same page');
    expect(find.textContaining('Woche 1 · Videos'), findsOneWidget);

    // 60 MB: asks first; cancelling downloads nothing.
    await tester.tap(find.text('aufzeichnung.mp4'));
    await tester.pumpAndSettle();
    expect(find.text('Große Datei'), findsOneWidget);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining('60,0 MB')), findsOneWidget);
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(requests.where((r) => r.method == 'GET'), isEmpty);

    // Offline: files that were never downloaded are greyed out, links stay.
    offline = true;
    await tester.runAsync(controller.eduvidual.refresh);
    await tester.pumpAndSettle();
    final skript = tester.widget<ListTile>(row('Skriptum'));
    expect(skript.enabled, isFalse);
    expect(find.descendant(of: row('Skriptum'), matching: find.textContaining('Offline nicht verfügbar')), findsOneWidget);
    expect(find.descendant(of: row('Skriptum'), matching: find.byIcon(Icons.cloud_off_outlined)), findsOneWidget);
    expect(tester.widget<ListTile>(row('Doku')).enabled, isTrue);

    await tester.tap(find.byTooltip('Alle Fächer'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: row(nvs), matching: find.text('2 neu')), findsNothing, reason: 'seen');
    expect(controller.eduvidual.materialsSeen('NVS'), now);

    // Another tab by hand, then a search hit: it opens the subject's list.
    await tester.tap(find.textContaining('Hausübungen'));
    await tester.pumpAndSettle();
    router.go('/tasks?tab=docs&subject=NVS');
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(MaterialsTab))).index, 1);
    expect(find.text('aufzeichnung.mp4'), findsOneWidget);

    // The same link once more after picking a tab by hand. A refresh of the
    // router (the controller notifies, e.g. after a sync) is no link.
    await tester.tap(find.textContaining('Hausübungen'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => controller.updateSettings(controller.settings));
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 0, reason: 'a refresh keeps the tab');
    router.go('/tasks?tab=docs&subject=NVS');
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 1, reason: 'the same link again');

    // The planner's nav item again keeps the tab, also one picked by hand
    // after a link named another.
    router.go('/tasks');
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 1, reason: 'no tab in the link');
    expect(find.text(nvs), findsOneWidget, reason: 'the subject list');
    router.go('/tasks?tab=homework');
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 0);
    final homework = router.routeInformationParser.restoreRouteInformation(router.routerDelegate.currentConfiguration)!;
    final exams = find.descendant(of: find.byType(TabBar), matching: find.textContaining('Prüfungen'));
    await tester.ensureVisible(exams);
    await tester.pumpAndSettle();
    await tester.tap(exams);
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 3);
    router.go('/tasks');
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 3, reason: 'no tab in the link');
    router.go('/tasks');
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 3);

    // Browser back to the homework link opens its tab again.
    await router.routeInformationProvider.didPushRouteInformation(homework);
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byType(TabBar))).index, 0, reason: 'back to ?tab=homework');
  });

  testWidgets('materials tab without Eduvidual offers to connect', (tester) async {
    const profile = SchoolProfile(id: 'p', server: 'demo.webuntis.com', schoolLoginName: 'demo', username: 'max', schoolDisplayName: 'Demo');
    setWindowSize(tester, const Size(420, 900));
    seedStorage(profiles: const [profile]);
    final controller = (await tester.runAsync(() async {
      await LocalCache().saveCredentials(
        profile.id,
        SavedCredentials(server: profile.server, school: profile.schoolLoginName, username: profile.username, password: 'secret'),
      );
      final c = controllerWith(() => DemoUntisClient(clock: () => mondayMorning), now: mondayMorning);
      await c.initialize();
      await c.activateProfile(profile.id);
      return c;
    }))!;
    addTearDown(controller.dispose);
    final ticker = NowTicker(clock: () => mondayMorning);
    addTearDown(ticker.dispose);
    await tester.pumpWidget(routerApp(controller, appRouter(controller)..go('/tasks?tab=docs'), ticker: ticker));
    await tester.pumpAndSettle();
    expect(find.text('Unterlagen aus Eduvidual'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Mit Eduvidual verbinden'), findsOneWidget);
  });

  testWidgets('lesson details show the 3 newest materials and lead to all of them', (tester) async {
    int ts(int day) => DateTime(2026, 11, day).millisecondsSinceEpoch ~/ 1000;
    Map<String, dynamic> resource(int id, int day) => {
          'id': id,
          'name': 'Blatt $id',
          'modname': 'resource',
          'contents': [
            {'type': 'file', 'filename': 'blatt$id.pdf', 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/$id/blatt$id.pdf', 'filesize': 100, 'timemodified': ts(day)},
          ],
        };
    String contents(String course) => jsonEncode(switch (course) {
          '7003' => [
              {'name': 'Woche 1', 'modules': [for (var i = 1; i <= 5; i++) resource(60 + i, 10 + i)]},
            ],
          // Softwareentwicklung: a course without a subject.
          '7001' => [
              {'name': 'Projekt', 'modules': [resource(70, 20)]},
            ],
          _ => [],
        });
    setWindowSize(tester, const Size(420, 1000));
    seedStorage();
    final controller = (await tester.runAsync(() async {
      final c = AppController(
        cache: LocalCache(),
        clock: () => mondayMorning,
        client: DemoUntisClient(clock: () => mondayMorning),
        eduvidualClientFactory: () => EduvidualClient(httpClient: _server([], contents: contents)),
      );
      await c.initialize();
      await c.startDemo();
      await c.eduvidual.connect(username: 'a', password: 'b');
      await c.eduvidual.prefetchContents();
      return c;
    }))!;
    addTearDown(controller.dispose);
    final ticker = NowTicker(clock: () => mondayMorning);
    addTearDown(ticker.dispose);
    final router = appRouter(controller)..go('/tasks');
    addTearDown(router.dispose);
    await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
    await tester.pumpAndSettle();
    if (find.byType(BottomSheet).evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
    }
    UntisLesson lessonOf(String subject) => controller.weekLessons.firstWhere((l) => l.subjectKey == subject);
    Finder inSheet(Finder f) => find.descendant(of: find.byType(BottomSheet), matching: f);

    // A subject without a course: no section.
    unawaited(showLessonDetails(tester.element(find.byType(TasksScreen)), lessonOf('D')));
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Unterlagen')), findsNothing);
    await tester.tapAt(const Offset(200, 10));
    await tester.pumpAndSettle();

    // The grades sheet of the subject lists them too.
    unawaited(showSubjectGradesSheet(tester.element(find.byType(TasksScreen)), 'NVS'));
    await tester.pumpAndSettle();
    expect(inSheet(find.byType(MaterialTile)), findsNWidgets(3));
    expect(inSheet(find.text('Alle Unterlagen (5)')), findsOneWidget);
    await tester.tapAt(const Offset(200, 10));
    await tester.pumpAndSettle();

    unawaited(showLessonDetails(tester.element(find.byType(TasksScreen)), lessonOf('NVS')));
    await tester.pumpAndSettle();
    expect(inSheet(find.text('Unterlagen')), findsOneWidget);
    expect(inSheet(find.byType(MaterialTile)), findsNWidgets(3));
    expect(inSheet(find.text('Blatt 65')), findsOneWidget, reason: 'newest first');
    expect(inSheet(find.text('Blatt 62')), findsNothing);
    await tester.ensureVisible(inSheet(find.text('Alle Unterlagen (5)')));
    await tester.pumpAndSettle();
    await tester.tap(inSheet(find.text('Alle Unterlagen (5)')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing, reason: 'the details close');
    expect(find.byType(MaterialTile), findsNWidgets(5));
    expect(find.text('Netzwerktechnik & Verteilte Systeme (NVS)'), findsOneWidget);

    // The search finds a file by its name and leads to the same page.
    final hit = SearchIndex.search('blatt65', searchSourcesFor(controller, lookupAppLocalizations(const Locale('de')))).single;
    expect(hit.kind, SearchKind.material);
    expect(hit.route, '/tasks?tab=docs&subject=NVS');
    expect(hit.subtitle, 'Netzwerktechnik & Verteilte Systeme (NVS)');

    // A course without a subject has its own page.
    router.go(materialsLink(course: 7001));
    await tester.pumpAndSettle();
    expect(find.text('Softwareentwicklung 4AHITN 2026/27'), findsOneWidget);
    expect(find.text('Blatt 70'), findsOneWidget);
    expect(find.byType(MaterialTile), findsOneWidget);
  });

  testWidgets('a downloaded file stays usable offline; the settings show the size and clear it', (tester) async {
    final base = Directory.systemTemp.createTempSync('schulpult_files_');
    addTearDown(() => base.deleteSync(recursive: true));
    final platformBase = MaterialFiles.base;
    MaterialFiles.base = () async => base;
    addTearDown(() => MaterialFiles.base = platformBase);
    var offline = false;
    Map<String, dynamic> resource(int id, String name) => {
          'id': id,
          'name': name,
          'modname': 'resource',
          'contents': [
            {'type': 'file', 'filename': '$name.pdf', 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/$id/$name.pdf', 'filesize': 2048, 'timemodified': 1790000000},
          ],
        };
    String contents(String course) => jsonEncode(course != '7003'
        ? []
        : [
            {'name': 'Woche 1', 'modules': [resource(51, 'Skriptum'), resource(52, 'Laborblatt')]},
          ]);
    const profile = SchoolProfile(id: 'p', server: 'demo.webuntis.com', schoolLoginName: 'demo', username: 'max', schoolDisplayName: 'Demo');
    setWindowSize(tester, const Size(420, 1000));
    seedStorage(profiles: const [profile]);
    final controller = (await tester.runAsync(() async {
      await LocalCache().saveCredentials(
        profile.id,
        SavedCredentials(server: profile.server, school: profile.schoolLoginName, username: profile.username, password: 'secret'),
      );
      final c = AppController(
        cache: LocalCache(),
        clock: () => mondayMorning,
        clientFactory: () => DemoUntisClient(clock: () => mondayMorning),
        eduvidualClientFactory: () => EduvidualClient(httpClient: _server([], contents: contents, offline: () => offline)),
      );
      await c.initialize();
      await c.activateProfile(profile.id);
      await c.eduvidual.connect(username: 'a', password: 'b');
      await c.eduvidual.prefetchContents();
      return c;
    }))!;
    addTearDown(controller.dispose);
    final skript = controller.materialsFor('NVS').firstWhere((m) => m.name == 'Skriptum');
    final saved = MaterialFiles.fileFor(base, profile.id, skript)
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(2048, 1));
    final ticker = NowTicker(clock: () => mondayMorning);
    addTearDown(ticker.dispose);
    final router = appRouter(controller)..go(materialsLink(subject: 'NVS'));
    addTearDown(router.dispose);
    await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
    await tester.pumpAndSettle();
    if (find.byType(BottomSheet).evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
    }

    offline = true;
    await tester.runAsync(controller.eduvidual.refresh);
    await tester.pumpAndSettle();
    Finder row(String label) => find.ancestor(of: find.text(label), matching: find.byType(ListTile));
    expect(tester.widget<ListTile>(row('Skriptum')).enabled, isTrue, reason: 'downloaded: opens offline');
    expect(find.descendant(of: row('Skriptum'), matching: find.byIcon(Icons.download_done_rounded)), findsOneWidget);
    expect(find.descendant(of: row('Skriptum'), matching: find.textContaining('Offline nicht verfügbar')), findsNothing);
    expect(tester.widget<ListTile>(row('Laborblatt')).enabled, isFalse);

    router.go('/settings');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Geladene Unterlagen'), 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final tile = row('Geladene Unterlagen');
    expect(find.descendant(of: tile, matching: find.text('2 KB')), findsOneWidget);
    await tester.tap(find.descendant(of: tile, matching: find.text('Leeren')));
    await tester.pumpAndSettle();
    expect(saved.existsSync(), isFalse);
    expect(find.descendant(of: tile, matching: find.text('Noch keine Dateien auf diesem Gerät')), findsOneWidget);
  });

  Future<AppController> signedInWithEduvidual(WidgetTester tester, String Function(String course) contents) async {
    const profile = SchoolProfile(id: 'p', server: 'demo.webuntis.com', schoolLoginName: 'demo', username: 'max', schoolDisplayName: 'Demo');
    setWindowSize(tester, const Size(420, 1600));
    seedStorage(profiles: const [profile]);
    final controller = (await tester.runAsync(() async {
      await LocalCache().saveCredentials(
        profile.id,
        SavedCredentials(server: profile.server, school: profile.schoolLoginName, username: profile.username, password: 'secret'),
      );
      final c = AppController(
        cache: LocalCache(),
        clock: () => mondayMorning,
        clientFactory: () => DemoUntisClient(clock: () => mondayMorning),
        eduvidualClientFactory: () => EduvidualClient(httpClient: _server([], contents: contents)),
      );
      await c.initialize();
      await c.activateProfile(profile.id);
      await c.eduvidual.connect(username: 'a', password: 'b');
      await c.eduvidual.prefetchContents();
      await pumpEventQueue();
      return c;
    }))!;
    addTearDown(controller.dispose);
    return controller;
  }

  Future<void> showRoute(WidgetTester tester, AppController controller, String location) async {
    final ticker = NowTicker(clock: () => mondayMorning);
    addTearDown(ticker.dispose);
    final router = appRouter(controller)..go(location);
    addTearDown(router.dispose);
    await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
    await tester.pumpAndSettle();
    if (find.byType(BottomSheet).evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
    }
  }

  /// Lets real I/O started by a tap finish.
  Future<void> settleIo(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(done(), isTrue, reason: 'did not finish');
  }

  testWidgets('a link opens only a web page: the teacher\'s, else its page on Eduvidual', (tester) async {
    final opened = <Uri>[];
    final platformLaunch = MaterialTile.launch;
    MaterialTile.launch = (url) async {
      opened.add(url);
      return true;
    };
    addTearDown(() => MaterialTile.launch = platformLaunch);
    Map<String, dynamic> link(int id, String name, String target) => {
          'id': id,
          'name': name,
          'modname': 'url',
          'url': 'https://www.eduvidual.at/mod/url/view.php?id=$id',
          'contents': [
            {'type': 'url', 'fileurl': target},
          ],
        };
    final controller = await signedInWithEduvidual(
      tester,
      (course) => jsonEncode(course != '7003'
          ? []
          : [
              {'name': 'Woche 1', 'modules': [
                link(53, 'Netzlaufwerk', 'file://203.0.113.5/share/setup.exe'),
                link(54, 'Suche', 'search-ms:query=x&crumb=location:\\\\203.0.113.5\\share'),
                link(55, 'Doku', 'https://example.org/doku'),
              ]},
            ]),
    );
    await showRoute(tester, controller, '/tasks?tab=docs&subject=NVS');
    for (final name in ['Netzlaufwerk', 'Suche', 'Doku']) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }
    expect('$opened', '${[
      Uri.parse('https://www.eduvidual.at/mod/url/view.php?id=53'),
      Uri.parse('https://www.eduvidual.at/mod/url/view.php?id=54'),
      Uri.parse('https://example.org/doku'),
    ]}');
  });

  testWidgets('desktop: a synced copy deleted since is loaded again when tapped', (tester) async {
    final base = Directory.systemTemp.createTempSync('schulpult_files_');
    final root = Directory.systemTemp.createTempSync('schulpult_docs_');
    addTearDown(() => base.deleteSync(recursive: true));
    addTearDown(() => root.deleteSync(recursive: true));
    final platformBase = MaterialFiles.base, platformLaunch = MaterialFiles.launch, wasDesktopOs = EduvidualStore.documentsSupported;
    final opened = <Uri>[];
    MaterialFiles.base = () async => base;
    MaterialFiles.launch = (uri) async {
      opened.add(uri);
      return true;
    };
    EduvidualStore.documentsSupported = true;
    addTearDown(() {
      MaterialFiles.base = platformBase;
      MaterialFiles.launch = platformLaunch;
      EduvidualStore.documentsSupported = wasDesktopOs;
    });
    final controller = await signedInWithEduvidual(
      tester,
      (course) => jsonEncode(course != '7003'
          ? []
          : [
              {'name': 'Woche 1', 'modules': [
                {'id': 51, 'name': 'Skriptum', 'modname': 'resource', 'contents': [
                  {'type': 'file', 'filename': 'Skriptum.pdf', 'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/51/Skriptum.pdf', 'filesize': 3},
                ]},
              ]},
            ]),
    );
    final store = controller.eduvidual;
    final skript = controller.materialsFor('NVS').single;
    await tester.runAsync(() async {
      await store.setDocsFolder(root.path);
      await store.syncDocuments();
    });
    final synced = store.localFile(skript)!;
    expect(synced.path, startsWith(root.path));
    synced.deleteSync(); // by the user, in the Explorer

    await showRoute(tester, controller, materialsLink(subject: 'NVS'));
    await tester.tap(find.text('Skriptum'));
    await settleIo(tester, () => opened.isNotEmpty);
    expect(opened.single.toFilePath(), MaterialFiles.fileFor(base, 'p', skript).path, reason: 'loaded into the cache');
  });

  testWidgets('home: "Einrichten" sets up Documents/Schulpult, syncs, and the offer goes', (tester) async {
    final docs = Directory.systemTemp.createTempSync('schulpult_documents_');
    addTearDown(() => docs.deleteSync(recursive: true));
    final platformDocs = EduvidualStore.documentsDir, wasDesktopOs = EduvidualStore.documentsSupported;
    EduvidualStore.documentsDir = () async => docs;
    EduvidualStore.documentsSupported = true;
    addTearDown(() {
      EduvidualStore.documentsDir = platformDocs;
      EduvidualStore.documentsSupported = wasDesktopOs;
    });
    final controller = await signedInWithEduvidual(tester, (_) => '[]');
    final store = controller.eduvidual;
    await showRoute(tester, controller, '/home');
    final offer = find.text('Unterlagen als Ordner synchronisieren?');
    await tester.scrollUntilVisible(offer, 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('Einrichten'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einrichten'));
    await settleIo(tester, () => store.docsResult != null || store.docsError != null);
    await tester.pumpAndSettle();
    expect(store.docsFolder, [docs.path, 'Schulpult'].join(Platform.pathSeparator));
    expect(store.docsError, isNull);
    expect(offer, findsNothing);
  });

  group('documents folder in the settings (Android)', () {
    const tree = 'content://com.android.externalstorage.documents/tree/primary%3ASchule';
    const channel = MethodChannel('schulpult/files');
    late bool wasDesktopOs, wasAndroid;

    setUp(() {
      wasDesktopOs = EduvidualStore.documentsSupported;
      wasAndroid = FilesBridge.isAndroid;
      EduvidualStore.documentsSupported = false;
      FilesBridge.isAndroid = true;
    });
    tearDown(() {
      EduvidualStore.documentsSupported = wasDesktopOs;
      FilesBridge.isAndroid = wasAndroid;
      FilesBridge.desktop.value = false;
    });

    Future<AppController> openSettings(WidgetTester tester, Future<Object?> Function(MethodCall) channelAnswer) async {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, channelAnswer);
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      const profile = SchoolProfile(id: 'p', server: 'demo.webuntis.com', schoolLoginName: 'demo', username: 'max', schoolDisplayName: 'Demo');
      setWindowSize(tester, const Size(420, 1000));
      seedStorage(profiles: const [profile]);
      final controller = (await tester.runAsync(() async {
        await LocalCache().saveCredentials(
          profile.id,
          SavedCredentials(server: profile.server, school: profile.schoolLoginName, username: profile.username, password: 'secret'),
        );
        final c = AppController(
          cache: LocalCache(),
          clock: () => mondayMorning,
          clientFactory: () => DemoUntisClient(clock: () => mondayMorning),
          eduvidualClientFactory: () => EduvidualClient(httpClient: _server([])),
        );
        await c.initialize();
        await c.activateProfile(profile.id);
        await c.eduvidual.connect(username: 'a', password: 'b');
        await pumpEventQueue(); // the extras connect started end without a folder
        return c;
      }))!;
      addTearDown(controller.dispose);
      final ticker = NowTicker(clock: () => mondayMorning);
      addTearDown(ticker.dispose);
      final router = appRouter(controller)..go('/settings');
      addTearDown(router.dispose);
      await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
      await tester.pumpAndSettle();
      if (find.byType(BottomSheet).evaluate().isNotEmpty) {
        await tester.tapAt(const Offset(200, 10));
        await tester.pumpAndSettle();
      }
      return controller;
    }

    Future<void> showSection(WidgetTester tester) async {
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Unterlagen-Ordner'), 300, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
    }

    ButtonStyleButton button(WidgetTester tester, String label) =>
        tester.widget<ButtonStyleButton>(find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>()));

    testWidgets('a phone without a monitor: no section; a folder set on the monitor stays, the sync waits', (tester) async {
      final calls = <String>[];
      final controller = await openSettings(tester, (call) async {
        calls.add(call.method);
        return null;
      });
      await tester.pumpAndSettle();
      expect(find.text('Unterlagen-Ordner'), findsNothing, reason: 'a phone alone has no folder sync');

      FilesBridge.desktop.value = true;
      expect(await tester.runAsync(() => controller.eduvidual.chooseDocsFolder(tree)), isNull);
      FilesBridge.desktop.value = false; // monitor unplugged
      calls.clear();
      await tester.runAsync(() async {
        await controller.eduvidual.syncDocuments();
        await controller.eduvidual.foregroundExtras();
      });
      expect(calls, isEmpty, reason: 'no sync without a monitor');
      expect(controller.eduvidual.docsResult, isNull);
      await showSection(tester);
      expect(find.textContaining('Interner Speicher › Schule'), findsOneWidget);
      expect(find.text('Abgleich nur am Monitor oder auf dem Chromebook bzw. Googlebook.'), findsOneWidget);
      expect(button(tester, 'Unterlagen jetzt laden').onPressed, isNull);
      expect(find.text('Ordner öffnen'), findsNothing, reason: 'Android has no folder to open');

      FilesBridge.desktop.value = true; // plugged in again
      await tester.pumpAndSettle();
      expect(find.text('Abgleich nur am Monitor oder auf dem Chromebook bzw. Googlebook.'), findsNothing);
      expect(button(tester, 'Unterlagen jetzt laden').onPressed, isNotNull);
    });

    testWidgets('a folder Schulpult cannot write to: the tip and "Ordner neu wählen"; a working one stays so', (tester) async {
      const drive = 'content://com.google.android.apps.docs.storage/tree/schule';
      final checked = <String>[];
      final controller = await openSettings(tester, (call) async {
        checked.add(call.method);
        if (call.method == 'docsCheck' && (call.arguments as Map)['tree'] == drive) throw PlatformException(code: 'not_writable');
        return null;
      });
      FilesBridge.desktop.value = true;
      expect(
        await tester.runAsync(() => controller.eduvidual.chooseDocsFolder(drive)),
        isA<DocsFolderException>().having((e) => e.code, 'code', 'not_writable'),
      );
      expect(checked, ['docsCheck']);
      expect(controller.eduvidual.docsFolder, isNull, reason: 'not kept');
      await showSection(tester);
      expect(find.textContaining('Cloud-Ordner wie Drive gehen oft nicht'), findsOneWidget);
      expect(button(tester, 'Ordner neu wählen').onPressed, isNotNull);

      expect(await tester.runAsync(() => controller.eduvidual.chooseDocsFolder(tree)), isNull);
      expect(await tester.runAsync(() => controller.eduvidual.chooseDocsFolder(drive)), isA<DocsFolderException>());
      await tester.pumpAndSettle();
      expect(controller.eduvidual.docsFolder, tree, reason: 'the folder in use stays');
      expect(controller.eduvidual.docsError, isNull, reason: 'and is not shown as broken');
      expect(find.textContaining('Cloud-Ordner wie Drive gehen oft nicht'), findsNothing);
      expect(find.text('Ordner neu wählen'), findsNothing);
      expect(button(tester, 'Unterlagen jetzt laden').onPressed, isNotNull);
    });
  });

  testWidgets('home: the folder offer shows once, "Nicht jetzt" stays, never on a phone', (tester) async {
    const profile = SchoolProfile(id: 'p', server: 'demo.webuntis.com', schoolLoginName: 'demo', username: 'max', schoolDisplayName: 'Demo');
    final wasDesktopOs = EduvidualStore.documentsSupported, wasAndroid = FilesBridge.isAndroid;
    addTearDown(() {
      EduvidualStore.documentsSupported = wasDesktopOs;
      FilesBridge.isAndroid = wasAndroid;
      FilesBridge.desktop.value = false;
    });
    setWindowSize(tester, const Size(420, 1600));
    seedStorage(profiles: const [profile]);
    final controller = (await tester.runAsync(() async {
      await LocalCache().saveCredentials(
        profile.id,
        SavedCredentials(server: profile.server, school: profile.schoolLoginName, username: profile.username, password: 'secret'),
      );
      final c = AppController(
        cache: LocalCache(),
        clock: () => mondayMorning,
        clientFactory: () => DemoUntisClient(clock: () => mondayMorning),
        eduvidualClientFactory: () => EduvidualClient(httpClient: _server([])),
      );
      await c.initialize();
      await c.activateProfile(profile.id);
      await c.eduvidual.connect(username: 'a', password: 'b');
      return c;
    }))!;
    addTearDown(controller.dispose);
    final ticker = NowTicker(clock: () => mondayMorning);
    addTearDown(ticker.dispose);
    final router = appRouter(controller)..go('/home');
    addTearDown(router.dispose);
    await tester.pumpWidget(routerApp(controller, router, ticker: ticker));
    await tester.pumpAndSettle();
    if (find.byType(BottomSheet).evaluate().isNotEmpty) {
      await tester.tapAt(const Offset(200, 10));
      await tester.pumpAndSettle();
    }
    final offer = find.text('Unterlagen als Ordner synchronisieren?');
    Future<void> rebuild() async {
      controller.eduvidual.notifyListeners();
      await tester.pumpAndSettle();
    }

    await tester.scrollUntilVisible(offer, 300, scrollable: find.byType(Scrollable).first);
    expect(offer, findsOneWidget);
    expect(find.text('Einrichten'), findsOneWidget);
    expect(find.text('Anderen Ordner wählen'), findsOneWidget);

    // A phone (no monitor): never.
    EduvidualStore.documentsSupported = false;
    FilesBridge.isAndroid = true;
    await rebuild();
    expect(offer, findsNothing);
    // At a monitor: a folder can only be picked.
    FilesBridge.desktop.value = true;
    await rebuild();
    expect(offer, findsOneWidget);
    expect(find.text('Einrichten'), findsNothing);
    expect(find.text('Ordner wählen'), findsOneWidget);

    await tester.tap(find.text('Nicht jetzt'));
    await tester.pumpAndSettle();
    expect(offer, findsNothing);
    await tester.runAsync(() => controller.eduvidual.load(profile.id));
    await rebuild();
    expect(controller.eduvidual.docsOffered, isTrue, reason: 'kept after a restart');
    expect(offer, findsNothing);
  });

  test('planner tabs: materials between homework and class register', () {
    expect(TasksScreen.tabs, ['homework', 'docs', 'classreg', 'exams']);
    expect(TasksScreen.tabFor('docs'), 'docs');
  });

  testWidgets('links to the old Eduvidual tab open the homework', (tester) async {
    expect(TasksScreen.tabFor('eduvidual'), 'homework');
    expect(TasksScreen.tabFor('exams'), 'exams');
    expect(TasksScreen.tabFor(null), isNull);
    expect(TasksScreen.tabs, isNot(contains('eduvidual')));
  });

  group('documents sync', () {
    test('course/section folders, files, folder sub paths and .md notes; safe names; no re-download', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      final sections = [
        EduvidualSection.fromJson({
          'name': 'Allgemeines',
          'summary': '<p>Willkommen</p>',
          'modules': [
            {'id': 1, 'name': 'Skript: Kapitel 1/2', 'modname': 'resource', 'contents': [
              {'type': 'file', 'filename': 'skript.pdf', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/1/skript.pdf', 'filesize': 3},
            ]},
            {'id': 2, 'name': 'Material', 'modname': 'folder', 'contents': [
              {'type': 'file', 'filename': 'a.pdf', 'filepath': '/Woche 1/', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/2/a.pdf', 'filesize': 3},
            ]},
            {'id': 3, 'name': 'Hinweis', 'modname': 'label', 'description': '<b>Test am Freitag</b>'},
            {'id': 4, 'name': 'Lernvideo', 'modname': 'url', 'url': 'https://www.eduvidual.at/mod/url/view.php?id=4', 'contents': [
              {'type': 'url', 'fileurl': 'https://example.org/video'},
            ]},
            {'id': 5, 'name': '..', 'modname': 'page', 'contents': [
              {'type': 'file', 'filename': 'index.html', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/5/index.html', 'filesize': 10},
            ]},
          ],
        }),
      ];
      final downloads = <String>[];
      final docs = EduvidualDocuments(
        root: root,
        contents: (_) async => sections,
        download: (url) async {
          downloads.add(url);
          return url.endsWith('.html') ? utf8.encode('<h1>Seite</h1><p>Inhalt</p>') : [1, 2, 3];
        },
      );
      const course = EduvidualCourse(id: 7, fullName: 'Mathe: 4AHIT', shortName: 'M');
      final first = await docs.sync([course]);
      final base = '${root.path}/Mathe 4AHIT/00 Allgemeines';
      expect(File('$base/skript.pdf').readAsBytesSync(), [1, 2, 3]);
      expect(File('$base/Material/Woche 1/a.pdf').existsSync(), isTrue);
      expect(File('$base/Hinweis.md').readAsStringSync(), contains('Test am Freitag'));
      expect(File('$base/Lernvideo.md').readAsStringSync(), contains('Link: https://example.org/video'));
      expect(File('$base/page 5.md').readAsStringSync(), contains('Inhalt'), reason: '".." must not escape the folder');
      expect(File('$base/_Abschnitt.md').readAsStringSync(), contains('Willkommen'));
      expect(first.downloaded, 2);
      expect(first.failed, isEmpty);

      downloads.clear();
      final second = await docs.sync([course]);
      expect(second.downloaded, 0);
      expect(second.notes, 0);
      expect(downloads.where((u) => u.endsWith('.pdf')), isEmpty, reason: 'same size: kept');
    });

    test('documents target: an unchanged note is not written again, keys always use "/"', () async {
      final target = _MemoryTarget();
      final sections = [
        EduvidualSection.fromJson({
          'name': 'Woche 1',
          'summary': '',
          'modules': [
            {'id': 1, 'name': 'Material', 'modname': 'folder', 'contents': [
              {'type': 'file', 'filename': 'a.pdf', 'filepath': '/Teil 1/', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/2/a.pdf', 'filesize': 3},
            ]},
            {'id': 2, 'name': 'Hinweis', 'modname': 'label', 'description': 'Test am Freitag'},
          ],
        }),
      ];
      final docs = EduvidualDocuments(target: target, contents: (_) async => sections, download: (_) async => [1, 2, 3]);
      const course = EduvidualCourse(id: 7, fullName: 'Mathe', shortName: 'M');

      final first = await docs.sync([course]);
      expect(target.writes, ['Mathe/00 Woche 1/Material/Teil 1/a.pdf', 'Mathe/00 Woche 1/Hinweis.md']);
      expect(target.files['Mathe/00 Woche 1/Material/Teil 1/a.pdf'], [1, 2, 3]);
      expect((first.downloaded, first.notes), (1, 1));

      target.writes.clear();
      final second = await docs.sync([course]);
      expect(target.writes, isEmpty, reason: 'same size, same note: nothing written');
      expect(second.unchanged, 2);

      final root = Directory.systemTemp.createTempSync('schulpult_target_');
      addTearDown(() => root.deleteSync(recursive: true));
      final io = IoDocsTarget(root);
      final src = File('${root.path}${Platform.pathSeparator}download')..writeAsStringSync('abc');
      await io.writeFile('Kurs/01 Woche/a.pdf', src);
      await io.writeText('Kurs/01 Woche/Hinweis.md', 'Text');
      expect((await io.list()).keys.toSet(), {'Kurs/01 Woche/a.pdf', 'Kurs/01 Woche/Hinweis.md'});
      expect((await io.list())['Kurs/01 Woche/a.pdf']?.size, 3);
      expect(src.existsSync(), isFalse, reason: 'moved into place');
      final sep = Platform.pathSeparator;
      if (Platform.isWindows) {
        expect(File('${root.path}${sep}Kurs${sep}01 Woche${sep}a.pdf:Zone.Identifier').readAsStringSync(), contains('ZoneId=3'));
      }
      Directory('${root.path}${sep}Kurs${sep}01 Woche${sep}b.pdf').createSync(recursive: true); // the place is taken
      final src2 = File('${root.path}${sep}download2')..writeAsStringSync('xyz');
      await expectLater(io.writeFile('Kurs/01 Woche/b.pdf', src2), throwsA(isA<FileSystemException>()));
      expect(File('${root.path}${sep}Kurs${sep}01 Woche${sep}b.pdf.part').existsSync(), isFalse, reason: 'no half file stays');
      Directory('${root.path}${sep}Kurs${sep}01 Woche${sep}b.pdf').deleteSync();
      expect(await io.read('Kurs/01 Woche/Hinweis.md'), 'Text');
      expect(await io.read('Kurs/fehlt.md'), isNull);
      await io.delete('Kurs/01 Woche/Hinweis.md');
      expect((await io.list()).keys, ['Kurs/01 Woche/a.pdf']);
    });

    test('documents sync: a failing course or note is listed and the rest goes on; a lost permission stops it', () async {
      List<EduvidualSection> week(String file) => [
            EduvidualSection.fromJson({
              'name': 'Woche 1',
              'summary': '',
              'modules': [
                {'id': 1, 'name': 'Hinweis', 'modname': 'label', 'description': 'Test am Freitag'},
                {'id': 2, 'name': 'Blatt', 'modname': 'resource', 'contents': [
                  {'type': 'file', 'filename': file, 'fileurl': 'https://www.eduvidual.at/pluginfile.php/2/$file', 'filesize': 3},
                ]},
              ],
            }),
          ];
      final target = _MemoryTarget()..failing['Mathe/00 Woche 1/Hinweis.md'] = const FileSystemException('read-only');
      final docs = EduvidualDocuments(
        target: target,
        contents: (id) async => id == 1 ? throw const EduvidualException(EduvidualErrorKind.network, 'Zeitüberschreitung') : week('$id.pdf'),
        download: (_) async => [1, 2, 3],
      );
      const old = EduvidualCourse(id: 1, fullName: 'Archiv', shortName: 'A');
      const mathe = EduvidualCourse(id: 2, fullName: 'Mathe', shortName: 'M');
      const physik = EduvidualCourse(id: 3, fullName: 'Physik', shortName: 'P');

      final result = await docs.sync([old, mathe, physik]);
      expect(result.failed, ['Archiv', 'Mathe/00 Woche 1/Hinweis.md']);
      expect(target.files.keys, containsAll(['Mathe/00 Woche 1/2.pdf', 'Physik/00 Woche 1/Hinweis.md', 'Physik/00 Woche 1/3.pdf']));
      expect(target.leftovers, everyElement(0), reason: 'each download leaves the temp folder once it is written');

      target.failing['Physik/00 Woche 1/Hinweis.md'] = const DocsFolderException('no_access');
      target.files.remove('Physik/00 Woche 1/Hinweis.md');
      await expectLater(docs.sync([mathe, physik]), throwsA(isA<DocsFolderException>()));

      await expectLater(docs.sync([old]), throwsA(isA<EduvidualException>()), reason: 'not one course: offline, an error of its own');
    });

    test('opening a file marks it as downloaded (a copy an older Schulpult left unmarked)', () async {
      final dir = Directory.systemTemp.createTempSync('schulpult_open_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final opened = <Uri>[];
      final platformLaunch = MaterialFiles.launch;
      MaterialFiles.launch = (uri) async {
      opened.add(uri);
      return true;
    };
      addTearDown(() => MaterialFiles.launch = platformLaunch);
      final file = File('${dir.path}${Platform.pathSeparator}blatt.pdf')..writeAsStringSync('pdf');
      await MaterialFiles.open(file);
      expect(opened.single.toFilePath(), file.path);
      if (Platform.isWindows) expect(File('${file.path}:Zone.Identifier').readAsStringSync(), contains('ZoneId=3'));
    });

    test('documents sync: a copy changed here after the teacher\'s file stays; a newer file replaces it', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      var changed = DateTime(2026, 11, 1);
      List<EduvidualSection> sections() => [
            EduvidualSection.fromJson({
              'name': 'Woche 1',
              'summary': '',
              'modules': [
                {'id': 1, 'name': 'Blatt', 'modname': 'resource', 'contents': [
                  {'type': 'file', 'filename': 'a.pdf', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/2/a.pdf', 'filesize': 3,
                   'timemodified': changed.millisecondsSinceEpoch ~/ 1000},
                ]},
              ],
            }),
          ];
      const course = EduvidualCourse(id: 7, fullName: 'Mathe', shortName: 'M');
      final copy = File([root.path, 'Mathe', '00 Woche 1', 'a.pdf'].join(Platform.pathSeparator))
        ..createSync(recursive: true)
        ..writeAsStringSync('abc + meine Notizen')
        ..setLastModifiedSync(DateTime(2026, 11, 15));
      final docs = EduvidualDocuments(root: root, contents: (_) async => sections(), download: (_) async => [1, 2, 3]);

      final kept = await docs.sync([course]);
      expect(copy.readAsStringSync(), 'abc + meine Notizen', reason: 'saved after the teacher\'s version: the user\'s');
      expect((kept.downloaded, kept.unchanged), (0, 1));

      changed = DateTime(2026, 12, 1);
      await docs.sync([course]);
      expect(copy.readAsBytesSync(), [1, 2, 3], reason: 'the teacher uploaded a newer one');

      final android = _MemoryTarget()
        ..files['Mathe/00 Woche 1/a.pdf'] = [1, 2]
        ..modified['Mathe/00 Woche 1/a.pdf'] = DateTime(2026, 12, 5);
      await EduvidualDocuments(target: android, contents: (_) async => sections(), download: (_) async => [1, 2, 3]).sync([course]);
      expect(android.files['Mathe/00 Woche 1/a.pdf'], [1, 2, 3], reason: 'an Android folder: a half file is repaired');
    });

    test('documents sync: two activities with a file of one name each keep theirs', () async {
      final target = _MemoryTarget();
      final sections = [
        EduvidualSection.fromJson({
          'name': 'Woche 1',
          'summary': '',
          'modules': [
            for (final (id, size) in [(1, 3), (2, 4)])
              {'id': id, 'name': 'Hausübung $id', 'modname': 'resource', 'contents': [
                {'type': 'file', 'filename': 'Angabe.pdf', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/$id/Angabe.pdf', 'filesize': size},
              ]},
          ],
        }),
      ];
      final docs = EduvidualDocuments(
        target: target,
        contents: (_) async => sections,
        download: (url) async => url.contains('/1/') ? [1, 1, 1] : [2, 2, 2, 2],
      );
      const course = EduvidualCourse(id: 7, fullName: 'Mathe', shortName: 'M');
      await docs.sync([course]);
      expect(target.files['Mathe/00 Woche 1/Angabe.pdf'], [1, 1, 1]);
      expect(target.files['Mathe/00 Woche 1/Hausübung 2/Angabe.pdf'], [2, 2, 2, 2]);
      target.writes.clear();
      await docs.sync([course]);
      expect(target.writes, isEmpty, reason: 'nothing swaps places');
    });

    test('documents sync: the temp folder of a sync killed a day ago goes, a running one stays', () async {
      String temp(String name) => '${Directory.systemTemp.path}${Platform.pathSeparator}$name';
      final killed = Directory(temp('schulpult_sync_0_killed'))..createSync();
      File('${killed.path}${Platform.pathSeparator}0.part').writeAsBytesSync([1, 2, 3]);
      final running = Directory.systemTemp.createTempSync('schulpult_sync_${DateTime.now().millisecondsSinceEpoch}_');
      final other = Directory.systemTemp.createTempSync('schulpult_other_0_');
      addTearDown(() {
        for (final d in [killed, running, other]) {
          if (d.existsSync()) d.deleteSync(recursive: true);
        }
      });
      await EduvidualDocuments(target: _MemoryTarget(), contents: (_) async => const [], download: (_) async => const [])
          .sync(const [EduvidualCourse(id: 7, fullName: 'Mathe', shortName: 'M')]);
      expect(killed.existsSync(), isFalse);
      expect(running.existsSync(), isTrue, reason: 'may be another window\'s sync');
      expect(other.existsSync(), isTrue, reason: 'not ours');
    });

    test('documents sync: book chapters and a third file of one name each keep theirs', () async {
      final target = _MemoryTarget();
      final sections = [
        EduvidualSection.fromJson({
          'name': 'Woche 1',
          'summary': '',
          'modules': [
            // Moodle gives every chapter of a book as "index.html", size 0.
            {'id': 5, 'name': 'Skriptum', 'modname': 'book', 'contents': [
              for (final chapter in [11, 12, 13])
                {'type': 'file', 'filename': 'index.html', 'filepath': '/$chapter/', 'filesize': 0,
                  'fileurl': 'https://www.eduvidual.at/pluginfile.php/5/mod_book/chapter/$chapter/index.html'},
            ]},
            for (final id in [1, 2, 3])
              {'id': id, 'name': 'Übung', 'modname': 'resource', 'contents': [
                {'type': 'file', 'filename': 'Angabe.pdf', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/$id/Angabe.pdf', 'filesize': 1},
              ]},
          ],
        }),
      ];
      // A file holds the URL it came from.
      final docs = EduvidualDocuments(target: target, contents: (_) async => sections, download: (url) async => utf8.encode(url));
      const course = EduvidualCourse(id: 7, fullName: 'Mathe', shortName: 'M');
      await docs.sync([course]);
      String at(String rel) => utf8.decode(target.files[rel] ?? const [], allowMalformed: true);
      for (final chapter in [11, 12, 13]) {
        expect(at('Mathe/00 Woche 1/Skriptum/$chapter/index.html'), contains('/chapter/$chapter/'));
      }
      expect(at('Mathe/00 Woche 1/Angabe.pdf'), contains('/1/'));
      expect(at('Mathe/00 Woche 1/Übung/Angabe.pdf'), contains('/2/'));
      expect(at('Mathe/00 Woche 1/Übung/Angabe (2).pdf'), contains('/3/'));
      expect(target.files.keys.where((k) => k.endsWith('.html') || k.endsWith('.pdf')), hasLength(6));
    });

    test('documents sync: a folder in other case is the same folder; names never end in a dot', () async {
      final target = _MemoryTarget()..files['Mathe/00 woche 1/a.pdf'] = [9, 9, 9];
      final sections = [
        EduvidualSection.fromJson({
          'name': 'Woche 1',
          'summary': '',
          'modules': [
            {'id': 1, 'name': 'Blatt', 'modname': 'resource', 'contents': [
              {'type': 'file', 'filename': 'a.pdf', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/2/a.pdf', 'filesize': 3},
            ]},
          ],
        }),
      ];
      final result = await EduvidualDocuments(target: target, contents: (_) async => sections, download: (_) async => [1, 2, 3])
          .sync([const EduvidualCourse(id: 7, fullName: 'Mathe', shortName: 'M')]);
      expect(target.writes, isEmpty, reason: 'renamed "woche 1" to "Woche 1": the copy is there');
      expect(result.unchanged, 1);

      expect(EduvidualDocuments.safeName('${'a' * 79}. und so weiter', fallback: '_'), 'a' * 79);
      expect(EduvidualDocuments.safeName('${'b' * 75}. Teil 2 und mehr.pdf', fallback: '_'), '${'b' * 75}.pdf');
    });

    test('documents sync: an old folder two courses could own stays where it is', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      final mine = File('${root.path}${Platform.pathSeparator}Mathematik${Platform.pathSeparator}Mitschrift.docx')
        ..createSync(recursive: true)
        ..writeAsStringSync('meins');
      await EduvidualDocuments(root: root, contents: (_) async => const [], download: (_) async => const []).sync(const [
        EduvidualCourse(id: 8001, fullName: 'Mathematik', shortName: 'M'),
        EduvidualCourse(id: 9001, fullName: 'Mathematik', shortName: 'M'),
      ]);
      expect(mine.readAsStringSync(), 'meins', reason: 'not moved into either course');
    });

    test('documents layout: school year and course, shared folders get the id whatever the order', () {
      EduvidualCourse c(int id, String name) => EduvidualCourse(id: id, fullName: name, shortName: '');
      final courses = [
        c(1, 'SJ 26/27 5B DBI'),
        c(2, 'SJ 25/26 4B DBI'),
        c(3, 'Digitaler Schulhof'),
        c(4, 'SJ 26/27 5A dbi'),
        c(5, 'SJ 26/27 5B SEW: Praxis'),
        c(6, 'SJ 99/00 1A Mathe'),
      ];
      final dirs = EduvidualDocuments.courseDirs(courses);
      expect(dirs, {
        1: '2026-27/DBI (1)',
        2: '2025-26/DBI',
        3: 'Digitaler Schulhof',
        4: '2026-27/dbi (4)',
        5: '2026-27/SEW Praxis',
        6: '2099-00/Mathe',
      });
      expect(EduvidualDocuments.courseDirs(courses.reversed.toList()), dirs);
    });

    test('documents sync: a copy with the size is kept unless the file changed after it', () async {
      final target = _MemoryTarget()
        ..files['Mathe/00 Woche 1/a.pdf'] = [9, 9, 9]
        ..modified['Mathe/00 Woche 1/a.pdf'] = DateTime(2026, 10, 1)
        ..now = DateTime(2026, 12, 1);
      var changed = DateTime(2026, 9, 1);
      List<EduvidualSection> sections() => [
            EduvidualSection.fromJson({
              'name': 'Woche 1',
              'summary': '',
              'modules': [
                {'id': 1, 'name': 'Blatt', 'modname': 'resource', 'contents': [
                  {'type': 'file', 'filename': 'a.pdf', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/2/a.pdf', 'filesize': 3,
                   'timemodified': changed.millisecondsSinceEpoch ~/ 1000},
                ]},
              ],
            }),
          ];
      final docs = EduvidualDocuments(target: target, contents: (_) async => sections(), download: (_) async => [1, 2, 3]);
      const course = EduvidualCourse(id: 7, fullName: 'Mathe', shortName: 'M');

      await docs.sync([course]);
      expect(target.writes, isEmpty, reason: 'downloaded after the last change');

      changed = DateTime(2026, 11, 1);
      final result = await docs.sync([course]);
      expect(target.writes, ['Mathe/00 Woche 1/a.pdf'], reason: 'same size, but changed after the copy');
      expect(target.files['Mathe/00 Woche 1/a.pdf'], [1, 2, 3]);
      expect(result.downloaded, 1);

      target.writes.clear();
      await docs.sync([course]);
      expect(target.writes, isEmpty, reason: 'the new copy is newer');

      target.modified.clear();
      target.now = DateTime(1970);
      target.unknownTimes = true;
      await docs.sync([course]);
      expect(target.writes, isEmpty, reason: 'a folder without times: the size decides');
    });

    test('documents sync: folders of Schulpult 3.0 move to the new place once', () async {
      final root = Directory.systemTemp.createTempSync('schulpult_docs_');
      addTearDown(() => root.deleteSync(recursive: true));
      String at(String rel) => [root.path, ...rel.split('/')].join(Platform.pathSeparator);
      File put(String rel, String text) => File(at(rel))
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      final sections = [
        EduvidualSection.fromJson({
          'name': 'Woche 1',
          'summary': '',
          'modules': [
            {'id': 1, 'name': 'Blatt', 'modname': 'resource', 'contents': [
              {'type': 'file', 'filename': 'a.pdf', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/2/a.pdf', 'filesize': 3},
            ]},
          ],
        }),
      ];
      final downloads = <String>[];
      final docs = EduvidualDocuments(
        root: root,
        contents: (_) async => sections,
        download: (url) async {
          downloads.add(url);
          return [1, 2, 3];
        },
      );
      const dbi = EduvidualCourse(id: 1, fullName: 'SJ 26/27 5B DBI', shortName: 'DBI');
      const sew = EduvidualCourse(id: 2, fullName: 'SJ 26/27 5B SEW', shortName: 'SEW');
      const nw = EduvidualCourse(id: 3, fullName: 'SJ 26/27 5B NW', shortName: 'NW');

      put('SJ 26 27 5B DBI/00 Woche 1/a.pdf', 'abc');
      put('SJ 26 27 5B DBI/00 Woche 1/Mitschrift.docx', 'meins');
      final result = await docs.sync([dbi]);
      expect(Directory(at('SJ 26 27 5B DBI')).existsSync(), isFalse);
      expect(File(at('2026-27/DBI/00 Woche 1/Mitschrift.docx')).readAsStringSync(), 'meins', reason: 'own files move along');
      expect(downloads, isEmpty, reason: 'the moved copy counts');
      expect(result.unchanged, 1);

      put('SJ 26 27 5B SEW/00 Woche 1/a.pdf', 'alt');
      put('2026-27/SEW/00 Woche 1/a.pdf', 'abc');
      await docs.sync([sew]);
      expect(File(at('SJ 26 27 5B SEW/00 Woche 1/a.pdf')).readAsStringSync(), 'alt', reason: 'target there: nothing moves');

      put('SJ 26 27 5B NW/00 Woche 1/a.pdf', 'alt');
      Directory(at('2026-27')).deleteSync(recursive: true);
      put('2026-27', 'a file where the year folder should be');
      final broken = await docs.sync([nw]);
      expect(File(at('SJ 26 27 5B NW/00 Woche 1/a.pdf')).readAsStringSync(), 'alt', reason: 'a failed move keeps the old folder');
      expect(broken.failed, ['2026-27/NW/00 Woche 1/a.pdf'], reason: 'the sync still runs');
    });

    test('size limit: a note stands in for a large file until the limit allows it', () async {
      const mb = 1024 * 1024;
      final target = _MemoryTarget();
      const url = 'https://www.eduvidual.at/webservice/pluginfile.php/9/mod_resource/content/1/vortrag.mp4';
      final sections = [
        EduvidualSection.fromJson({
          'name': 'Woche 1',
          'summary': '',
          'modules': [
            {'id': 4, 'name': 'Vortrag', 'modname': 'resource', 'url': 'https://www.eduvidual.at/mod/resource/view.php?id=4', 'contents': [
              {'type': 'file', 'filename': 'vortrag.mp4', 'fileurl': url, 'filesize': 300 * mb},
            ]},
          ],
        }),
      ];
      final downloads = <String>[];
      EduvidualDocuments docs(int limitMb) => EduvidualDocuments(
            target: target,
            contents: (_) async => sections,
            download: (u) async {
              downloads.add(u);
              return [1, 2, 3];
            },
            maxBytes: limitMb * mb,
          );
      const course = EduvidualCourse(id: 7, fullName: 'Mathe', shortName: 'M');
      const note = 'Mathe/00 Woche 1/vortrag.mp4 (zu groß).md';

      final skipped = await docs(200).sync([course]);
      expect(downloads, isEmpty);
      expect(skipped.skipped, 1);
      expect(target.files.keys, [note]);
      final text = utf8.decode(target.files[note]!);
      expect(text, contains('300,0 MB'));
      expect(text, contains('200 MB'));
      expect(text, contains('https://www.eduvidual.at/mod/resource/view.php?id=4'));
      expect(text, isNot(contains('pluginfile')), reason: 'never the file URL');
      expect(text.toLowerCase(), isNot(contains('token')));

      target.writes.clear();
      await docs(200).sync([course]);
      expect(target.writes, isEmpty, reason: 'the same note is not written again');

      final loaded = await docs(1000).sync([course]);
      expect(downloads, [url]);
      expect((loaded.downloaded, loaded.skipped), (1, 0));
      expect(target.files.keys, ['Mathe/00 Woche 1/vortrag.mp4'], reason: 'its own note goes once the file is there');

      downloads.clear();
      await docs(0).sync([course]);
      expect(downloads, [url], reason: 'no limit: loaded (the copy here has another size)');

      // A large file already in the folder (Schulpult 3.0 had no limit) stays without a note.
      target.sizes['Mathe/00 Woche 1/vortrag.mp4'] = 300 * mb;
      downloads.clear();
      final kept = await docs(50).sync([course]);
      expect(downloads, isEmpty);
      expect((kept.unchanged, kept.skipped), (1, 0));
      expect(target.files.keys, ['Mathe/00 Woche 1/vortrag.mp4']);
    });

    test('the token is only ever sent to Eduvidual', () async {
      final client = EduvidualClient(httpClient: MockClient((_) async => http.Response('x', 200)))..restore('tok');
      expect(client.fileUri('https://evil.example/pluginfile.php/1/a.pdf').queryParameters, isNot(contains('token')));
      await expectLater(
        client.downloadFile('https://evil.example/pluginfile.php/1/a.pdf'),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.denied)),
      );
      expect(await client.downloadFile('https://eduvidual.at/pluginfile.php/1/a.pdf'), utf8.encode('x'));
    });

    test('streaming download: progress, login page, foreign host and cancel leave no partial file', () async {
      final dir = Directory.systemTemp.createTempSync('schulpult_dl_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final requests = <http.BaseRequest>[];
      final client = EduvidualClient(
        httpClient: MockClient.streaming((request, _) async {
          requests.add(request);
          if (request.url.path.endsWith('login.pdf')) {
            return http.StreamedResponse(
              Stream.value(utf8.encode('<form><input name="logintoken"></form>')),
              200,
              headers: {'content-type': 'text/html; charset=utf-8'},
            );
          }
          return http.StreamedResponse(
            Stream.fromIterable([List.filled(1000, 1), List.filled(1000, 2), List.filled(500, 3)]),
            200,
            contentLength: 2500,
            headers: {'content-type': 'application/pdf'},
          );
        }),
      )..restore('tok');
      const url = 'https://www.eduvidual.at/pluginfile.php/1/mod_resource/content/1/skript.pdf';
      Iterable<File> parts() => dir.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.part'));

      final target = File('${dir.path}/kurs/skript.pdf');
      final progress = <(int, int)>[];
      await client.downloadTo(url, target, onProgress: (received, total) => progress.add((received, total)));
      expect(progress, [(1000, 2500), (2000, 2500), (2500, 2500)]);
      expect(target.lengthSync(), 2500);
      expect(requests.single.url.queryParameters['token'], 'tok');
      target.writeAsStringSync('old');
      await client.downloadTo(url, target);
      expect(target.lengthSync(), 2500, reason: 'replaces an older file');

      final login = File('${dir.path}/login.pdf');
      await expectLater(
        client.downloadTo(url.replaceFirst('skript', 'login'), login),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.auth)),
      );
      expect(login.existsSync(), isFalse);

      final sent = requests.length;
      await expectLater(
        client.downloadTo('https://evil.example/pluginfile.php/1/a.pdf', File('${dir.path}/evil.pdf')),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.denied)),
      );
      expect(requests.length, sent, reason: 'no request to a foreign host');

      final stopped = File('${dir.path}/stopped.pdf');
      var asked = 0;
      await expectLater(client.downloadTo(url, stopped, cancelled: () => ++asked > 1), throwsA(isA<DownloadCancelled>()));
      expect(stopped.existsSync(), isFalse);
      expect(parts(), isEmpty, reason: 'no leftovers');
    });

    test('safe names', () {
      expect(EduvidualDocuments.safeName(r'a/b\c:d', fallback: 'x'), 'a b c d');
      expect(EduvidualDocuments.safeName('..', fallback: 'x'), 'x');
      expect(EduvidualDocuments.safeName('CON', fallback: 'x'), '_CON');
      final long = EduvidualDocuments.safeName('${'Kapitel ' * 15}Zusammenfassung.pdf', fallback: 'x');
      expect(long.length, lessThanOrEqualTo(80));
      expect(long, endsWith('.pdf'), reason: 'a shortened name keeps its type');
    });

    test('downloaded programs open their folder, documents themselves', () {
      for (final f in ['setup.exe', 'a/b/Start.BAT', 'tool.ps1', 'run.sh', 'x.lnk', 'loesung.py', 'gui.PYW', 'app.pyz']) {
        expect(MaterialFiles.isRunnable(f), isTrue, reason: f);
      }
      for (final f in ['skript.pdf', 'bild.PNG', 'notizen.txt', 'tabelle.xlsx', 'ohne']) {
        expect(MaterialFiles.isRunnable(f), isFalse, reason: f);
      }
    });
  });

  group('course materials', () {
    EduvidualFile file(String name, int day, {String path = '/'}) => EduvidualFile(
          name: name,
          url: 'https://www.eduvidual.at/webservice/pluginfile.php/1/$name',
          size: 10,
          path: path,
          modified: DateTime(2026, 10, day),
        );
    const theory = EduvidualCourse(id: 1, fullName: 'SJ 26/27 5B DBI');
    const lab = EduvidualCourse(id: 2, fullName: 'SJ 26/27 5B DBI Praxis');
    final contents = {
      1: [
        EduvidualSection(name: 'Woche 1', summary: '', modules: [
          EduvidualModule(id: 11, name: 'Skriptum', module: 'resource', url: 'https://www.eduvidual.at/mod/resource/view.php?id=11', files: [file('skript.pdf', 3), file('bild.png', 3)]),
          EduvidualModule(id: 12, name: 'Blätter', module: 'folder', files: [file('a.pdf', 5, path: '/Übungen/Woche 1/'), file('b.pdf', 1)]),
          const EduvidualModule(id: 13, name: 'Infoseite', module: 'page', description: 'x'),
          const EduvidualModule(id: 14, name: 'Quiz 1', module: 'quiz'),
          const EduvidualModule(id: 15, name: 'Doku', module: 'url', link: 'https://example.org/doku'),
        ]),
      ],
      2: [
        EduvidualSection(name: 'Labor', summary: '', modules: [
          EduvidualModule(id: 21, name: 'Laborblatt', module: 'resource', files: [file('labor.pdf', 9)]),
        ]),
      ],
    };
    final task = EduvidualAssignment(cmid: 31, courseId: 1, courseName: theory.fullName, name: 'Projekt', attachments: [file('angabe.pdf', 7)]);

    test('files, folder sub paths, links and task attachments; newest first', () {
      final list = materialsOf([theory], contents, [task], siteUrl: 'https://www.eduvidual.at');
      expect([for (final m in list) m.name], ['angabe.pdf', 'a.pdf', 'Skriptum', 'b.pdf', 'Doku']);
      expect(list.any((m) => m.module == 'page' || m.module == 'quiz'), isFalse);
      expect(list[1].subtitle, 'Woche 1 · Blätter › Übungen › Woche 1');
      expect(list[2].file?.name, 'skript.pdf', reason: 'a resource is its main file');
      expect(list[0].subtitle, 'Projekt');
      expect(list[0].moduleUrl, 'https://www.eduvidual.at/mod/assign/view.php?id=31');
      expect(list.last.link, 'https://example.org/doku');
      expect(list.last.file, isNull);
    });

    test('a link opens only web pages, other targets its page on Eduvidual', () {
      CourseMaterial link(String? target, {String? page = 'https://www.eduvidual.at/mod/url/view.php?id=15'}) =>
          CourseMaterial(courseId: 1, moduleId: 15, module: 'url', name: 'Doku', subtitle: '', link: target, moduleUrl: page);
      expect(link('https://example.org/doku').webLink.toString(), 'https://example.org/doku');
      expect(link('http://example.org/alt').webLink.toString(), 'http://example.org/alt');
      for (final target in [
        'file://203.0.113.5/share/Arbeitsblatt.exe',
        'file:///C:/Windows/System32/cmd.exe',
        r'search-ms:query=Angabe&crumb=location:\203.0.113.5\share',
        'ms-msdt:/id PCWDiagnostic',
        'javascript:alert(1)',
        'https://',
        'not a link',
        null,
      ]) {
        expect(link(target).webLink.toString(), 'https://www.eduvidual.at/mod/url/view.php?id=15', reason: '$target');
      }
      expect(link('file:///x', page: null).webLink, isNull, reason: 'nothing to open');
    });

    test('two courses of one subject: the course before the section', () {
      final list = materialsOf([theory, lab], contents, const [], siteUrl: 'https://www.eduvidual.at');
      expect(list.first.name, 'Laborblatt');
      expect(list.first.subtitle, 'DBI Praxis · Labor');
      expect(list.firstWhere((m) => m.name == 'Skriptum').subtitle, 'DBI · Woche 1');
    });
  });

  group('course names', () {
    const codes = {'DBI': 'Datenbanken', 'SYP': 'Systemplanung', 'E': 'Englisch', 'GGP': 'Geografie', 'AM': 'Angewandte Mathematik'};

    test('school year, class and rest of "SJ yy/yy" courses', () {
      final sj = parseSjCourse('SJ 26/27 5B DBI Praxis')!;
      expect(sj.startYear, 2026);
      expect(sj.klasse, '5B');
      expect(sj.rest, 'DBI Praxis');
      expect(parseSjCourse('Digitaler Schulhof (408427)'), isNull);
      expect(parseSjCourse('Softwareentwicklung 4AHITN 2026/27'), isNull);
    });

    test('old school years are past, the current one and other courses are not', () {
      final dec = DateTime(2026, 12, 8);
      expect(isPastSchoolYear('SJ 25/26 4B POS', dec), isTrue);
      expect(isPastSchoolYear('SJ 22/23 2C Englisch Gr. A', dec), isTrue);
      expect(isPastSchoolYear('SJ 26/27 5B DBI', dec), isFalse);
      expect(isPastSchoolYear('Schuljahresübergreifend 4X Englisch - Meyrhuber', dec), isFalse);
      expect(isPastSchoolYear('Softwareentwicklung 4AHITN 2026/27', dec), isFalse);
      // The year switches on 1 September.
      expect(isPastSchoolYear('SJ 25/26 4B POS', DateTime(2026, 8, 31)), isFalse);
      expect(isPastSchoolYear('SJ 25/26 4B POS', DateTime(2026, 9, 1)), isTrue);
    });

    test('maps courses to WebUntis subject codes', () {
      expect(subjectCodeFor('SJ 26/27 5B DBI', codes), 'DBI');
      expect(subjectCodeFor('SJ 26/27 5X SYP-Theorie', codes), 'SYP');
      expect(subjectCodeFor('SJ 26/27 5B AM', codes), 'AM');
      expect(subjectCodeFor('Schuljahresübergreifend 4X Englisch - Meyrhuber', codes), 'E');
      expect(subjectCodeFor('SJ 25/26 4B Englisch (Medina Šibić)', codes), 'E');
      expect(subjectCodeFor('Schuljahresübergreifend 1X Unterlagenkurs GGP 1, Mayrhuber', codes), 'GGP');
      expect(subjectCodeFor('Digitaler Schulhof (408427)', codes), isNull);
      expect(subjectCodeFor('Helpdesk (HTL Grieskirchen)', codes), isNull);
      expect(subjectCodeFor('SJ 26/27 5B DBI', const {}), isNull);
    });

    test('file change time and type survive the cache', () {
      final m = EduvidualModule.fromJson({
        'id': 1,
        'name': 'Skript',
        'modname': 'resource',
        'contents': [
          {'type': 'file', 'filename': 'a.pdf', 'fileurl': 'https://www.eduvidual.at/pluginfile.php/1/a.pdf', 'filesize': 3, 'timemodified': 1792000000, 'mimetype': 'application/pdf'},
        ],
      });
      final back = EduvidualModule.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>);
      expect(back.files.single.modified, DateTime.fromMillisecondsSinceEpoch(1792000000 * 1000));
      expect(back.files.single.mimeType, 'application/pdf');
      expect(back.toJson(), m.toJson());
    });
  });
}
