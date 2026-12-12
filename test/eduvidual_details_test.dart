import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/state/eduvidual_store.dart';

// Synthetic answers shaped like the Moodle 4.5 return definitions (no real
// Eduvidual response was recorded).
const _answers = <String, Object>{
  EduvidualClient.fnPages: {
    'pages': [
      {'id': 1, 'coursemodule': 501, 'course': 101, 'name': 'Skriptum', 'intro': '', 'content': '<p>Hallo</p><img src="data:image/png;base64,AAAA">'},
    ],
  },
  EduvidualClient.fnForums: [
    {'id': 7, 'course': 101, 'type': 'news', 'name': 'Ankündigungen', 'cmid': 601, 'cancreatediscussions': false},
    {'id': 8, 'course': 101, 'type': 'general', 'name': 'Fragen', 'cmid': 602, 'cancreatediscussions': true},
  ],
  EduvidualClient.fnDiscussions: {
    'discussions': [
      {'id': 900, 'discussion': 90, 'name': 'Test am Montag', 'subject': 'Test am Montag', 'message': '<p>Stoff: Kapitel 3</p>', 'userfullname': 'Prof. Muster', 'created': 1791900000, 'timemodified': 1791900000, 'numreplies': 2, 'pinned': true},
    ],
  },
  EduvidualClient.fnPosts: {
    'posts': [
      {'id': 902, 'parentid': 900, 'subject': 'Re', 'message': 'Danke', 'author': {'fullname': 'Max'}, 'timecreated': 1791900200, 'capabilities': {'reply': true}},
      {'id': 900, 'parentid': 0, 'subject': 'Test am Montag', 'message': 'Stoff', 'author': {'fullname': 'Prof. Muster'}, 'timecreated': 1791900000, 'capabilities': {'reply': true},
        'attachments': [{'filename': 'stoff.pdf', 'url': 'https://www.eduvidual.at/pluginfile.php/1/mod_forum/attachment/900/stoff.pdf', 'filesize': 12, 'mimetype': 'application/pdf'}]},
      {'id': 903, 'parentid': 900, 'isdeleted': true, 'timecreated': 1791900300},
    ],
  },
  EduvidualClient.fnQuizzes: {
    'quizzes': [
      {'id': 30, 'coursemodule': 701, 'course': 101, 'name': 'Wiederholung', 'timeopen': 1791900000, 'timeclose': 0, 'timelimit': 900, 'attempts': 2, 'grade': 10},
    ],
  },
  EduvidualClient.fnQuizAttempts: {
    'attempts': [
      {'attempt': 1, 'state': 'finished', 'timestart': 1791900000, 'timefinish': 1791900600, 'sumgrades': 7.5},
    ],
  },
  EduvidualClient.fnGradeItems: {
    'usergrades': [
      {
        'courseid': 101,
        'gradeitems': [
          {'itemname': 'Test 1', 'itemtype': 'mod', 'itemmodule': 'quiz', 'cmid': 701, 'gradeformatted': '7,50', 'percentageformatted': '75,00 %', 'rangeformatted': '0–10', 'feedback': ''},
          {'itemname': null, 'itemtype': 'course', 'gradeformatted': '-', 'percentageformatted': '-', 'rangeformatted': '0–100'},
        ],
      },
    ],
  },
  EduvidualClient.fnCalendar: {
    'events': [
      {'id': 55, 'name': 'Schularbeit', 'modulename': '', 'eventtype': 'course', 'timestart': 1792000000, 'course': {'id': 101, 'fullname': 'SJ 26/27 5B AM'}},
    ],
  },
  EduvidualClient.fnNotifications: {
    'notifications': [
      {'id': 4, 'subject': 'Neue Bewertung', 'smallmessage': 'Aufgabe 1 bewertet', 'contexturl': 'https://www.eduvidual.at/mod/assign/view.php?id=1', 'timecreated': 1791900000, 'read': false},
      {'id': 3, 'subject': 'Alt', 'fullmessage': 'x', 'timecreated': 1791800000, 'read': true},
    ],
    'unreadcount': 1,
  },
};

http.Response _ok(Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});

/// Fake Eduvidual for the details; [offline] cuts it off, [functions] is the
/// site info's function list (null: the fixture's).
MockClient _site(List<Map<String, String>> calls, {bool Function()? offline, List<String>? functions}) {
  return MockClient((request) async {
    if (offline?.call() ?? false) throw http.ClientException('offline', request.url);
    if (request.url.path.endsWith('/login/token.php')) return _ok({'token': 'tok'});
    final f = request.bodyFields;
    calls.add(f);
    final fn = f['wsfunction']!;
    if (fn == EduvidualClient.fnSiteInfo) {
      final info = jsonDecode(File('test/fixtures/eduvidual/site_info.json').readAsStringSync()) as Map<String, dynamic>;
      if (functions != null) info['functions'] = [for (final n in functions) {'name': n}];
      return _ok(info);
    }
    if (fn == EduvidualClient.fnCourses) {
      return http.Response.bytes(File('test/fixtures/eduvidual/courses_page1.json').readAsBytesSync(), 200);
    }
    return _ok(_answers[fn] ?? {'courses': [], 'events': [], 'grades': []});
  });
}

void main() {
  group('details: client and models', () {
    test('sends only read functions with the documented parameters', () async {
      final calls = <Map<String, String>>[];
      final c = EduvidualClient(httpClient: _site(calls))..restore('tok');
      await c.forums([101, 102]);
      await c.discussions(7);
      await c.posts(90);
      await c.quizAttempts(30);
      await c.gradeItems(101, 5);
      await c.notifications(5);
      expect(calls.map((f) => f['wsfunction']), everyElement(isIn(EduvidualClient.readOnlyFunctions)));
      expect(calls[0], containsPair('courseids[1]', '102'));
      expect(calls[1], allOf(containsPair('forumid', '7'), containsPair('sortorder', '-1')));
      expect(calls[2], containsPair('discussionid', '90'));
      expect(calls[3], allOf(containsPair('quizid', '30'), containsPair('status', 'all')));
      expect(calls[4], allOf(containsPair('courseid', '101'), containsPair('userid', '5')));
      expect(calls[5], containsPair('useridto', '5'));
    });

    test('models parse the Moodle answers', () {
      final page = EduvidualPage.listFrom(_answers[EduvidualClient.fnPages]).single;
      expect((page.cmid, page.name), (501, 'Skriptum'));

      final forums = EduvidualForum.listFrom(_answers[EduvidualClient.fnForums]);
      expect(forums.map((f) => (f.id, f.isNews, f.canStart)), [(7, true, false), (8, false, true)]);

      final d = EduvidualDiscussion.listFrom(_answers[EduvidualClient.fnDiscussions]).single;
      expect((d.id, d.author, d.replies, d.pinned), (90, 'Prof. Muster', 2, true));

      final posts = EduvidualPost.listFrom(_answers[EduvidualClient.fnPosts]);
      expect(posts.map((p) => p.id), [900, 902], reason: 'oldest first, deleted ones dropped');
      expect(posts.first.parentId, isNull);
      expect(posts.first.attachments.single.name, 'stoff.pdf');
      expect(posts.last.canReply, isTrue);

      final q = EduvidualQuiz.listFrom(_answers[EduvidualClient.fnQuizzes]).single;
      expect((q.cmid, q.timeLimit, q.maxAttempts, q.maxGrade, q.closes), (701, const Duration(minutes: 15), 2, 10.0, null));
      expect(EduvidualQuizAttempt.listFrom(_answers[EduvidualClient.fnQuizAttempts]).single.sumGrades, 7.5);

      final grades = EduvidualGradeItem.listFrom(_answers[EduvidualClient.fnGradeItems]);
      expect(grades.first.hasGrade, isTrue);
      expect((grades.last.isTotal, grades.last.hasGrade), (true, false));

      final n = EduvidualNotification.listFrom(_answers[EduvidualClient.fnNotifications]);
      expect(n.map((x) => (x.text, x.read)), [('Aufgabe 1 bewertet', false), ('x', true)]);

      final e = eduvidualCalendarFrom(_answers[EduvidualClient.fnCalendar]).single;
      expect((e.name, e.courseId), ('Schularbeit', 101));
    });

    test('nothing breaks on an empty or odd answer', () {
      for (final body in [null, 'x', const <Object>[], const <String, Object>{}]) {
        expect(EduvidualPage.listFrom(body), isEmpty);
        expect(EduvidualForum.listFrom(body), isEmpty);
        expect(EduvidualPost.listFrom(body), isEmpty);
        expect(EduvidualGradeItem.listFrom(body), isEmpty);
        expect(EduvidualNotification.listFrom(body), isEmpty);
        expect(eduvidualCalendarFrom(body), isEmpty);
      }
    });
  });

  group('details: offline cache', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
    });

    Future<EduvidualStore> connected(LocalCache cache, http.Client http) async {
      final store = EduvidualStore(cache: cache, clientFactory: () => EduvidualClient(httpClient: http));
      await store.load('p1');
      await store.connect(username: 'max', password: 'geheim');
      return store;
    }

    test('what was loaded online opens offline after a restart, without inline images', () async {
      final cache = LocalCache();
      final store = await connected(cache, _site([]));
      final page = (await store.pages()).single;
      expect(page.content, isNot(contains('base64')));
      expect(page.content, contains('Hallo'));
      await store.posts(90);
      await Future<void>.delayed(Duration.zero);

      final offline = EduvidualStore(
        cache: cache,
        clientFactory: () => EduvidualClient(httpClient: _site([], offline: () => true)),
      );
      await offline.load('p1');
      expect(offline.cachedDetail(EduvidualStore.postsKey(90), EduvidualPost.listFrom), hasLength(2));
      expect((await offline.pages()).single.name, 'Skriptum');
      await expectLater(offline.discussions(7), throwsA(isA<EduvidualException>()), reason: 'never loaded');
    });

    test('a dead login is not hidden by the cache', () async {
      final cache = LocalCache();
      final store = await connected(cache, _site([]));
      await store.pages();
      final dead = EduvidualStore(
        cache: cache,
        clientFactory: () => EduvidualClient(
          httpClient: MockClient((_) async => _ok({'exception': 'x', 'errorcode': 'invalidtoken'})),
        ),
      );
      await dead.load('p1');
      await expectLater(
        dead.pages(),
        throwsA(isA<EduvidualException>().having((e) => e.kind, 'kind', EduvidualErrorKind.auth)),
      );
    });

    test('the cache stays under its limit, oldest answers go first', () async {
      final saved = EduvidualStore.detailsLimit;
      addTearDown(() => EduvidualStore.detailsLimit = saved);
      final cache = LocalCache();
      final store = await connected(cache, _site([]));
      await store.posts(1);
      await store.posts(2);
      await Future<void>.delayed(Duration.zero);
      final one = jsonEncode((await cache.loadSnapshot('p1', EduvidualStore.detailsKey))!['items']).length;
      EduvidualStore.detailsLimit = one; // room for about two answers
      await store.posts(3);
      await Future<void>.delayed(Duration.zero);
      final items = (await cache.loadSnapshot('p1', EduvidualStore.detailsKey))!['items'] as Map;
      expect(items.keys, isNot(contains(EduvidualStore.postsKey(1))));
      expect(items.keys, contains(EduvidualStore.postsKey(3)));
    });

    test('"clear cache" and disconnect drop the details', () async {
      final cache = LocalCache();
      final store = await connected(cache, _site([]));
      await store.notifications();
      expect(store.unreadNotifications, 1);
      store.forgetContentsSync();
      expect(store.cachedDetail(EduvidualStore.notificationsKey, EduvidualNotification.listFrom), isNull);

      await store.notifications();
      await store.disconnect();
      expect(await cache.loadSnapshot('p1', EduvidualStore.detailsKey), isEmpty);
    });

    test('the prefetch loads everything the course pages show, once per 6 h', () async {
      final calls = <Map<String, String>>[];
      final cache = LocalCache();
      final store = await connected(cache, _site(calls, functions: EduvidualClient.readOnlyFunctions.toList())); // the sign-in starts it
      await pumpEventQueue(times: 1000);
      final fns = calls.map((f) => f['wsfunction']).toSet();
      expect(fns, containsAll([
        EduvidualClient.fnNotifications,
        EduvidualClient.fnCalendar,
        EduvidualClient.fnPages,
        EduvidualClient.fnQuizzes,
        EduvidualClient.fnForums,
        EduvidualClient.fnGradeItems,
      ]));
      expect(calls.where((f) => f['wsfunction'] == EduvidualClient.fnDiscussions).map((f) => f['forumid']), ['7'],
          reason: 'only the announcements');
      calls.clear();
      await store.prefetchDetails();
      expect(calls, isEmpty);
    });

    test('the prefetch skips what Eduvidual does not allow', () async {
      final calls = <Map<String, String>>[];
      final store = await connected(
        LocalCache(),
        _site(calls, functions: [EduvidualClient.fnCourses, EduvidualClient.fnAssignments, EduvidualClient.fnPages]),
      );
      await pumpEventQueue(times: 1000);
      calls.clear();
      await store.prefetchDetails(force: true);
      expect(calls.map((f) => f['wsfunction']).toSet(), {EduvidualClient.fnPages});
    });
  });
}
