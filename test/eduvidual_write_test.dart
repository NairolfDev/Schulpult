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

/// Submission status as Moodle answers it.
Map<String, Object?> _status(String state, {bool canSubmit = true, List<Map<String, Object?>> files = const []}) => {
      'lastattempt': {
        'submission': {
          'status': state,
          'plugins': [
            {
              'type': 'onlinetext',
              'editorfields': [
                {'name': 'onlinetext', 'text': '<p>alt</p>', 'format': 1},
              ],
            },
            {
              'type': 'file',
              'fileareas': [
                {'area': 'submission_files', 'files': files},
              ],
            },
          ],
        },
        'canedit': true,
        'cansubmit': canSubmit,
      },
    };

const _oldFile = {
  'filename': 'alt.pdf',
  'fileurl': 'https://www.eduvidual.at/webservice/pluginfile.php/1/assignsubmission_file/submission_files/9/alt.pdf',
  'filesize': 3,
};

/// Fake Eduvidual that records every request in order (`fn`, `upload`,
/// `GET <file>`); [statuses] answers the submission status one by one.
class _Site {
  _Site({List<Map<String, Object?>>? statuses, this.uploadFails = false, this.saveWarns = false})
      : statuses = statuses ?? [_status('new'), _status('draft')];

  final List<Map<String, Object?>> statuses;
  final bool uploadFails;
  final bool saveWarns;
  final log = <String>[];
  final fields = <String, Map<String, String>>{};
  http.MultipartRequest? upload;

  late final client = MockClient.streaming((request, body) async {
    final bytes = await body.toBytes();
    http.Response r;
    if (request.method == 'GET') {
      log.add('GET ${request.url.pathSegments.last}');
      r = http.Response.bytes(utf8.encode('old'), 200, headers: {'content-type': 'application/pdf'});
    } else if (request.url.path.endsWith('/webservice/upload.php')) {
      log.add('upload');
      final text = latin1.decode(bytes);
      fields['upload'] = {
        'token': RegExp(r'name="token"\r\n\r\n([^\r]*)').firstMatch(text)?.group(1) ?? '',
        'files': RegExp(r'filename="([^"]+)"').allMatches(text).map((m) => m.group(1)).join(','),
      };
      r = uploadFails
          ? eduvidualOk({'error': 'x', 'errorcode': 'upload_error_ini_size'})
          : eduvidualOk([
              {'component': 'user', 'filearea': 'draft', 'itemid': 777, 'filename': 'a'},
              {'component': 'user', 'filearea': 'draft', 'itemid': 777, 'filename': 'b'},
            ]);
    } else if (request.url.path.endsWith('/login/token.php')) {
      r = eduvidualOk({'token': 'tok'});
    } else {
      final f = Uri.splitQueryString(utf8.decode(bytes));
      final fn = f['wsfunction']!;
      if (EduvidualClient.writeFunctions.contains(fn) || fn == EduvidualClient.fnSubmission) log.add(fn);
      fields[fn] = f;
      r = switch (fn) {
        EduvidualClient.fnSubmission => eduvidualOk(statuses.length > 1 ? statuses.removeAt(0) : statuses.first),
        EduvidualClient.fnSaveSubmission => eduvidualOk(saveWarns
            ? [
                {'item': 'x', 'warningcode': 'couldnotsavesubmission', 'message': 'Zu viele Dateien'},
              ]
            : []),
        EduvidualClient.fnSubmitForGrading => eduvidualOk([]),
        EduvidualClient.fnAddPost => eduvidualOk({'postid': 950, 'warnings': []}),
        EduvidualClient.fnAddDiscussion => eduvidualOk({'discussionid': 91, 'warnings': []}),
        EduvidualClient.fnMarkNotificationRead => eduvidualOk({'notificationid': 4, 'warnings': []}),
        _ => await eduvidualSite([], functions: EduvidualClient.readOnlyFunctions.toList()).post(request.url, body: f),
      };
    }
    return http.StreamedResponse(Stream.value(r.bodyBytes), r.statusCode, headers: r.headers);
  });
}

const _task = EduvidualAssignment(cmid: 4107, courseId: 7001, courseName: 'SEW', name: 'Übung', assignId: 41, drafts: true, statement: true);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<EduvidualStore> connected(_Site site) async {
    final store = EduvidualStore(cache: LocalCache(), clientFactory: () => EduvidualClient(httpClient: site.client));
    await store.load('p1');
    await store.connect(username: 'max', password: 'geheim');
    await pumpEventQueue(times: 1000);
    site.log.clear();
    return store;
  }

  test('sync and prefetch never send a write function', () async {
    final site = _Site();
    final store = EduvidualStore(cache: LocalCache(), clientFactory: () => EduvidualClient(httpClient: site.client));
    await store.load('p1');
    await store.connect(username: 'max', password: 'geheim');
    await store.prefetchDetails(force: true);
    await pumpEventQueue(times: 1000);
    expect(site.log.where(EduvidualClient.writeFunctions.contains), isEmpty);
    expect(EduvidualClient.writeFunctions.intersection(EduvidualClient.readOnlyFunctions), isEmpty);
  });

  test('handing in uploads kept and new files first, then saves, then submits with the statement', () async {
    final site = _Site(statuses: [_status('draft', files: [_oldFile]), _status('draft'), _status('submitted')]);
    final store = await connected(site);
    final edit = await store.submissionEdit(_task);
    expect((edit.textEnabled, edit.html, edit.filesEnabled, edit.files.single.name, edit.canSubmit), (true, '<p>alt</p>', true, 'alt.pdf', true));
    site.log.clear();

    await store.saveSubmission(
      _task,
      html: EduvidualClient.textToHtml('Meine <Lösung>\nZeile 2'),
      files: (kept: edit.files, added: [(name: 'neu.pdf', bytes: utf8.encode('neu'))]),
      handIn: true,
      acceptStatement: true,
    );

    expect(site.log, [
      'GET alt.pdf',
      'upload',
      EduvidualClient.fnSaveSubmission,
      EduvidualClient.fnSubmission,
      EduvidualClient.fnSubmitForGrading,
      EduvidualClient.fnSubmission, // checked, never assumed
    ]);
    expect(site.fields['upload'], {'token': 'tok', 'files': 'alt.pdf,neu.pdf'});
    final save = site.fields[EduvidualClient.fnSaveSubmission]!;
    expect(save['assignmentid'], '41');
    expect(save['plugindata[files_filemanager]'], '777');
    expect(save['plugindata[onlinetext_editor][text]'], 'Meine &lt;Lösung&gt;<br>Zeile 2');
    expect(site.fields[EduvidualClient.fnSubmitForGrading]!['acceptsubmissionstatement'], '1');
  });

  test('nothing is saved when an upload fails', () async {
    final site = _Site(uploadFails: true);
    final store = await connected(site);
    await expectLater(
      store.saveSubmission(_task, html: 'x', files: (kept: const [], added: [(name: 'a.pdf', bytes: [1])]), handIn: true),
      throwsA(isA<EduvidualException>()),
    );
    expect(site.log, ['upload']);
  });

  test('saving that already handed in (drafts off) is not submitted twice', () async {
    final site = _Site(statuses: [_status('submitted', canSubmit: false)]);
    final store = await connected(site);
    await store.saveSubmission(_task, html: 'x', handIn: true);
    expect(site.log, [EduvidualClient.fnSaveSubmission, EduvidualClient.fnSubmission]);
  });

  test('"handed in" only when Eduvidual says so', () async {
    final site = _Site(statuses: [_status('draft', canSubmit: false)]);
    final store = await connected(site);
    await expectLater(
      store.saveSubmission(_task, html: 'x', handIn: true),
      throwsA(isA<EduvidualException>().having((e) => e.code, 'code', 'notsubmitted')),
    );
    expect(site.log.where((l) => l == EduvidualClient.fnSubmitForGrading), isEmpty);
  });

  test('before the first save the assignment settings tell what can be handed in', () async {
    final site = _Site(statuses: [
      {
        'lastattempt': {'canedit': true, 'cansubmit': false},
      },
    ]);
    final store = await connected(site);
    const task = EduvidualAssignment(cmid: 1, courseId: 1, courseName: '', name: '', assignId: 1, fileSubmission: true);
    final edit = await store.submissionEdit(task);
    expect((edit.started, edit.textEnabled, edit.filesEnabled, edit.canEdit), (false, false, true, true));
    final parsed = EduvidualAssignment.fromJson({
      'cmid': 1,
      'id': 2,
      'configs': [
        {'plugin': 'onlinetext', 'subtype': 'assignsubmission', 'name': 'enabled', 'value': '1'},
        {'plugin': 'file', 'subtype': 'assignsubmission', 'name': 'enabled', 'value': '0'},
        {'plugin': 'file', 'subtype': 'assignfeedback', 'name': 'enabled', 'value': '1'},
      ],
    });
    expect((parsed.textSubmission, parsed.fileSubmission), (true, false));
    final cached = EduvidualAssignment.fromJson(parsed.toJson());
    expect((cached.textSubmission, cached.fileSubmission), (true, false));
  });

  test('a draft save never hands in, and unchanged files are left out', () async {
    final site = _Site();
    final store = await connected(site);
    await store.setTextDraft('assign:4107', 'halb fertig');
    await store.saveSubmission(_task, html: 'x');
    expect(site.log, [EduvidualClient.fnSaveSubmission]);
    expect(site.fields[EduvidualClient.fnSaveSubmission]!.keys.where((k) => k.contains('files')), isEmpty);
    expect(store.textDraft('assign:4107'), isNull, reason: 'saved in Eduvidual now');
  });

  test('a Moodle warning on saving is an error, and the typed text stays', () async {
    final site = _Site(saveWarns: true);
    final store = await connected(site);
    await store.setTextDraft('assign:4107', 'mein Text');
    await expectLater(
      store.saveSubmission(_task, html: 'x'),
      throwsA(isA<EduvidualException>()
          .having((e) => e.kind, 'kind', EduvidualErrorKind.denied)
          .having((e) => e.code, 'code', 'couldnotsavesubmission')),
    );
    expect(store.textDraft('assign:4107'), 'mein Text');
  });

  test('typed texts survive a restart and "clear cache"', () async {
    final cache = LocalCache();
    final store = EduvidualStore(cache: cache);
    await store.load('p1');
    await store.setTextDraft('reply:900', 'Antwort');
    await cache.clearDataSnapshots('p1');
    final again = EduvidualStore(cache: cache);
    await again.load('p1');
    expect(again.textDraft('reply:900'), 'Antwort');
  });

  test('a reply goes to the post with "Re:" and escaped text', () async {
    final site = _Site();
    final store = await connected(site);
    await store.setTextDraft('reply:900', 'a < b');
    await store.reply(90, const EduvidualPost(id: 900, subject: 'Test am Montag'), 'a < b');
    final f = site.fields[EduvidualClient.fnAddPost]!;
    expect((f['postid'], f['subject'], f['message']), ('900', 'Re: Test am Montag', 'a &lt; b'));
    expect(store.textDraft('reply:900'), isNull);
    expect(site.log.last, EduvidualClient.fnAddPost);
  });

  test('a new discussion goes to the forum', () async {
    final site = _Site();
    final store = await connected(site);
    await store.startDiscussion(const EduvidualForum(id: 8, cmid: 602, courseId: 7001, name: 'Fragen'), ' Frage ', 'Wie?');
    final f = site.fields[EduvidualClient.fnAddDiscussion]!;
    expect((f['forumid'], f['subject'], f['message']), ('8', 'Frage', 'Wie?'));
  });

  test('marking a notification read updates the cache', () async {
    final site = _Site();
    final store = await connected(site);
    final list = await store.notifications();
    expect(store.unreadNotifications, 1);
    await store.markRead(list.first);
    expect(site.fields[EduvidualClient.fnMarkNotificationRead]!['notificationid'], '4');
    expect(store.unreadNotifications, 0);
  });
}
