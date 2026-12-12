import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/storage/local_cache.dart';
import 'package:units/state/eduvidual_store.dart';

import 'support/eduvidual_fake.dart';

void main() {
  group('details: client and models', () {
    test('sends only read functions with the documented parameters', () async {
      final calls = <Map<String, String>>[];
      final c = EduvidualClient(httpClient: eduvidualSite(calls))..restore('tok');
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
      final page = EduvidualPage.listFrom(eduvidualAnswers[EduvidualClient.fnPages]).single;
      expect((page.cmid, page.name), (501, 'Skriptum'));

      final forums = EduvidualForum.listFrom(eduvidualAnswers[EduvidualClient.fnForums]);
      expect(forums.map((f) => (f.id, f.isNews, f.canStart)), [(7, true, false), (8, false, true)]);

      final d = EduvidualDiscussion.listFrom(eduvidualAnswers[EduvidualClient.fnDiscussions]).single;
      expect((d.id, d.author, d.replies, d.pinned), (90, 'Prof. Muster', 2, true));

      final posts = EduvidualPost.listFrom(eduvidualAnswers[EduvidualClient.fnPosts]);
      expect(posts.map((p) => p.id), [900, 902], reason: 'oldest first, deleted ones dropped');
      expect(posts.first.parentId, isNull);
      expect(posts.first.attachments.single.name, 'stoff.pdf');
      expect(posts.last.canReply, isTrue);

      final q = EduvidualQuiz.listFrom(eduvidualAnswers[EduvidualClient.fnQuizzes]).single;
      expect((q.cmid, q.timeLimit, q.maxAttempts, q.maxGrade, q.closes), (701, const Duration(minutes: 15), 2, 10.0, null));
      expect(EduvidualQuizAttempt.listFrom(eduvidualAnswers[EduvidualClient.fnQuizAttempts]).single.sumGrades, 7.5);

      final grades = EduvidualGradeItem.listFrom(eduvidualAnswers[EduvidualClient.fnGradeItems]);
      expect(grades.first.hasGrade, isTrue);
      expect((grades.last.isTotal, grades.last.hasGrade), (true, false));

      final n = EduvidualNotification.listFrom(eduvidualAnswers[EduvidualClient.fnNotifications]);
      expect(n.map((x) => (x.text, x.read)), [('Aufgabe 1 bewertet', false), ('x', true)]);

      final e = eduvidualCalendarFrom(eduvidualAnswers[EduvidualClient.fnCalendar]).single;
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
      final store = await connected(cache, eduvidualSite([]));
      final page = (await store.pages()).single;
      expect(page.content, isNot(contains('base64')));
      expect(page.content, contains('Hallo'));
      await store.posts(90);
      await Future<void>.delayed(Duration.zero);

      final offline = EduvidualStore(
        cache: cache,
        clientFactory: () => EduvidualClient(httpClient: eduvidualSite([], offline: () => true)),
      );
      await offline.load('p1');
      expect(offline.cachedDetail(EduvidualStore.postsKey(90), EduvidualPost.listFrom), hasLength(2));
      expect((await offline.pages()).single.name, 'Skriptum');
      await expectLater(offline.discussions(7), throwsA(isA<EduvidualException>()), reason: 'never loaded');
    });

    test('a dead login is not hidden by the cache', () async {
      final cache = LocalCache();
      final store = await connected(cache, eduvidualSite([]));
      await store.pages();
      final dead = EduvidualStore(
        cache: cache,
        clientFactory: () => EduvidualClient(
          httpClient: MockClient((_) async => eduvidualOk({'exception': 'x', 'errorcode': 'invalidtoken'})),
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
      final store = await connected(cache, eduvidualSite([]));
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
      final store = await connected(cache, eduvidualSite([]));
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
      final store = await connected(cache, eduvidualSite(calls, functions: EduvidualClient.readOnlyFunctions.toList())); // the sign-in starts it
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
        eduvidualSite(calls, functions: [EduvidualClient.fnCourses, EduvidualClient.fnAssignments, EduvidualClient.fnPages]),
      );
      await pumpEventQueue(times: 1000);
      calls.clear();
      await store.prefetchDetails(force: true);
      expect(calls.map((f) => f['wsfunction']).toSet(), {EduvidualClient.fnPages});
    });
  });
}
