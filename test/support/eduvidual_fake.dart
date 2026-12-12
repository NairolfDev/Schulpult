import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:units/core/api/eduvidual_client.dart';

// Synthetic answers shaped like the Moodle 4.5 return definitions (no real
// Eduvidual response was recorded).
const eduvidualAnswers = <String, Object>{
  EduvidualClient.fnSubmission: {
    'lastattempt': {
      'submission': {
        'status': 'new',
        'plugins': [
          {
            'type': 'onlinetext',
            'editorfields': [
              {'name': 'onlinetext', 'text': '', 'format': 1},
            ],
          },
        ],
      },
      'canedit': true,
      'cansubmit': true,
    },
  },
  EduvidualClient.fnSaveSubmission: <Object>[],
  EduvidualClient.fnSubmitForGrading: <Object>[],
  EduvidualClient.fnAddPost: {'postid': 950, 'warnings': <Object>[]},
  EduvidualClient.fnContents: [
    {
      'name': 'Woche 1',
      'summary': '',
      'modules': [
        {'id': 501, 'name': 'Skriptum', 'modname': 'page', 'url': 'https://www.eduvidual.at/mod/page/view.php?id=501'},
        {'id': 602, 'name': 'Fragen', 'modname': 'forum', 'url': 'https://www.eduvidual.at/mod/forum/view.php?id=602'},
        {'id': 701, 'name': 'Wiederholung', 'modname': 'quiz', 'url': 'https://www.eduvidual.at/mod/quiz/view.php?id=701'},
        {'id': 801, 'name': 'Hinweis', 'modname': 'label', 'description': '<p>Bitte Hefte mitnehmen</p>'},
      ],
    },
  ],
  EduvidualClient.fnPages: {
    'pages': [
      {'id': 1, 'coursemodule': 501, 'course': 7001, 'name': 'Skriptum', 'intro': '', 'content': '<p>Hallo</p><img src="data:image/png;base64,AAAA">'},
    ],
  },
  EduvidualClient.fnForums: [
    {'id': 7, 'course': 7001, 'type': 'news', 'name': 'Ankündigungen', 'cmid': 601, 'cancreatediscussions': false},
    {'id': 8, 'course': 7001, 'type': 'general', 'name': 'Fragen', 'cmid': 602, 'cancreatediscussions': true},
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
      {'id': 30, 'coursemodule': 701, 'course': 7001, 'name': 'Wiederholung', 'timeopen': 1791900000, 'timeclose': 0, 'timelimit': 900, 'attempts': 2, 'grade': 10},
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

http.Response eduvidualOk(Object body) => http.Response.bytes(utf8.encode(jsonEncode(body)), 200, headers: {'content-type': 'application/json'});

/// Fake Eduvidual for the details; [offline] cuts it off, [functions] is the
/// site info's function list (null: the fixture's).
MockClient eduvidualSite(List<Map<String, String>> calls, {bool Function()? offline, List<String>? functions}) {
  return MockClient((request) async {
    if (offline?.call() ?? false) throw http.ClientException('offline', request.url);
    if (request.url.path.endsWith('/login/token.php')) return eduvidualOk({'token': 'tok'});
    final f = request.bodyFields;
    calls.add(f);
    final fn = f['wsfunction']!;
    if (fn == EduvidualClient.fnSiteInfo) {
      final info = jsonDecode(File('test/fixtures/eduvidual/site_info.json').readAsStringSync()) as Map<String, dynamic>;
      if (functions != null) info['functions'] = [for (final n in functions) {'name': n}];
      return eduvidualOk(info);
    }
    if (fn == EduvidualClient.fnCourses) {
      final page = f['offset'] == '0' ? 'courses_page1' : 'courses_last_empty';
      return http.Response.bytes(File('test/fixtures/eduvidual/$page.json').readAsBytesSync(), 200);
    }
    if (fn == EduvidualClient.fnSubmission && calls.any((c) => c['wsfunction'] == EduvidualClient.fnSubmitForGrading)) {
      return eduvidualOk({
        'lastattempt': {
          'submission': {'status': 'submitted', 'plugins': <Object>[]},
          'canedit': false,
          'cansubmit': false,
        },
      });
    }
    return eduvidualOk(eduvidualAnswers[fn] ?? {'courses': [], 'events': [], 'grades': []});
  });
}

