import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:schulpult_school/models/eduvidual_models.dart';
import 'package:schulpult_school/services/file_download.dart';

import 'http_client_factory.dart'
    if (dart.library.js_interop) 'http_client_factory_web.dart';

/// What went wrong talking to Eduvidual (Moodle).
enum EduvidualErrorKind {
  /// Username/password rejected or the session/token is no longer valid.
  auth,

  /// Offline, DNS, timeout.
  network,

  /// The Moodle app interface (web services) is switched off for this site
  /// or a needed function is not allowed for the token.
  unavailable,

  /// Site maintenance; try again later.
  maintenance,

  /// Missing rights or unaccepted site policy.
  denied,

  /// Unexpected answer (interface changed).
  schema,

  /// Any other Moodle error.
  other,
}

class EduvidualException implements Exception {
  const EduvidualException(this.kind, this.message, {this.code});

  final EduvidualErrorKind kind;
  final String message;

  /// Moodle `errorcode` (never the server message, it may echo user data).
  final String? code;

  @override
  String toString() => 'EduvidualException(${kind.name}${code == null ? '' : ', $code'}): $message';
}

/// Client for Eduvidual (https://www.eduvidual.at), a Moodle site.
///
/// Port of SchulSync's `adapters/eduvidual.py` (web service route) plus the
/// browser (SSO) login of the official Moodle app. Reading calls only the
/// functions in [readOnlyFunctions]; the few in [writeFunctions] (hand in,
/// post, mark read) only go out through their named methods.
class EduvidualClient {
  EduvidualClient({
    http.Client? httpClient,
    this.baseUrl = defaultBaseUrl,
    this.requestTimeout = const Duration(seconds: 25),
  }) : _http = httpClient ?? createHttpClient(withCredentials: false);

  static const defaultBaseUrl = 'https://www.eduvidual.at';
  static const mobileService = 'moodle_mobile_app';

  /// URL scheme Moodle redirects to after the browser login. The site setting
  /// `forcedurlscheme` defaults to this value and overrides the request.
  static const ssoScheme = 'moodlemobile';

  static const fnSiteInfo = 'core_webservice_get_site_info';
  static const fnCourses = 'core_course_get_enrolled_courses_by_timeline_classification';
  static const fnAssignments = 'mod_assign_get_assignments';
  static const fnSubmission = 'mod_assign_get_submission_status';
  static const fnActionEvents = 'core_calendar_get_action_events_by_timesort';
  static const fnContents = 'core_course_get_contents';
  static const fnCourseGrades = 'gradereport_overview_get_course_grades';
  static const fnPages = 'mod_page_get_pages_by_courses';
  static const fnForums = 'mod_forum_get_forums_by_courses';
  static const fnDiscussions = 'mod_forum_get_forum_discussions';
  static const fnPosts = 'mod_forum_get_discussion_posts';
  static const fnQuizzes = 'mod_quiz_get_quizzes_by_courses';
  static const fnQuizAttempts = 'mod_quiz_get_user_attempts';
  static const fnGradeItems = 'gradereport_user_get_grade_items';
  static const fnCalendar = 'core_calendar_get_calendar_upcoming_view';
  static const fnNotifications = 'message_popup_get_popup_notifications';

  static const fnSaveSubmission = 'mod_assign_save_submission';
  static const fnSubmitForGrading = 'mod_assign_submit_for_grading';
  static const fnAddPost = 'mod_forum_add_discussion_post';
  static const fnAddDiscussion = 'mod_forum_add_discussion';
  static const fnMarkNotificationRead = 'core_message_mark_notification_read';

  /// Functions that change something in Eduvidual. Only the named write
  /// methods send them ([_write]), each started by the user.
  static const writeFunctions = {
    fnSaveSubmission,
    fnSubmitForGrading,
    fnAddPost,
    fnAddDiscussion,
    fnMarkNotificationRead,
  };

  /// Read-only guarantee for every sync: [_call] sends nothing outside this
  /// set.
  static const readOnlyFunctions = {
    fnSiteInfo,
    fnCourses,
    fnAssignments,
    fnSubmission,
    fnActionEvents,
    fnContents,
    fnCourseGrades,
    fnPages,
    fnForums,
    fnDiscussions,
    fnPosts,
    fnQuizzes,
    fnQuizAttempts,
    fnGradeItems,
    fnCalendar,
    fnNotifications,
  };

  final http.Client _http;
  final String baseUrl;
  final Duration requestTimeout;

  String get _base => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  String? _token;
  String? _username;
  String? _password;
  Future<void>? _renewing;

  /// The web service token of the current session (persist it securely).
  String? get token => _token;

  /// A rejected token was replaced by a silent login (persist it).
  void Function(String token)? onTokenRenewed;

  /// The silent login failed for good (password changed): the stored
  /// password is useless now and the user has to sign in again.
  void Function()? onCredentialsRejected;

  /// Restores a session; with [username] and [password] an expired token is
  /// renewed silently (once per expiry, see [_call]).
  void restore(String token, {String? username, String? password}) {
    _token = token;
    _username = username;
    _password = password;
  }

  // ---------------------------------------------------------------- login

  /// Logs in with username/password (`login/token.php`) and checks the token.
  /// Credentials go only into the POST body, never into the URL.
  Future<EduvidualAccount> login({required String username, required String password}) async {
    if (username.trim().isEmpty || password.isEmpty) {
      throw const EduvidualException(EduvidualErrorKind.auth, 'Benutzername und Passwort fehlen.');
    }
    final token = await _fetchToken(username.trim(), password);
    _token = token;
    _username = username.trim();
    _password = password;
    return siteInfo();
  }

  Future<String> _fetchToken(String username, String password) async {
    final resp = await _send(() => _http.post(
          Uri.parse('$_base/login/token.php'),
          body: {'username': username, 'password': password, 'service': mobileService},
        ));
    if (resp.statusCode == 404) {
      throw const EduvidualException(EduvidualErrorKind.unavailable, 'Token-Endpunkt nicht gefunden.');
    }
    final body = _json(resp, 'Anmeldung');
    if (body is Map && (body.containsKey('error') || body.containsKey('errorcode'))) {
      _throwMoodle(body['errorcode']);
    }
    final token = body is Map ? body['token'] : null;
    if (token is! String || token.isEmpty) {
      throw const EduvidualException(EduvidualErrorKind.schema, 'Antwort ohne Token.');
    }
    return token;
  }

  /// One silent login for all calls that hit the expired token. A rejected
  /// password is dropped, so it is never tried again.
  Future<void> _renew() => _renewing ??= () async {
        try {
          final token = await _fetchToken(_username!, _password!);
          _token = token;
          onTokenRenewed?.call(token);
        } on EduvidualException catch (e) {
          if (e.kind == EduvidualErrorKind.auth) {
            _password = null;
            onCredentialsRejected?.call();
          }
          rethrow;
        } finally {
          _renewing = null;
        }
      }();

  /// Random one-time id for the browser login ([ssoLaunchUri]).
  static String newPassport([Random? random]) {
    final r = random ?? Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  /// Page that logs in in the browser (Bildungsportal, Microsoft, …) and then
  /// redirects to `moodlemobile://token=…` ([tokenFromSsoLink]).
  Uri ssoLaunchUri(String passport) => Uri.parse('$_base/admin/tool/mobile/launch.php').replace(
        queryParameters: {'service': mobileService, 'passport': passport, 'urlscheme': ssoScheme},
      );

  /// Extracts the token from the browser login redirect
  /// `moodlemobile://token=BASE64(md5(siteurl+passport):::token[:::privatetoken])`.
  /// The signature proves the link answers our [passport] for this site.
  static String tokenFromSsoLink(String link, {required String passport, String siteUrl = defaultBaseUrl}) {
    final match = RegExp(r'token=([A-Za-z0-9+/=_-]+)').firstMatch(link.trim());
    if (match == null) {
      throw const EduvidualException(EduvidualErrorKind.auth, 'Der Link enthält keinen Anmelde-Token.');
    }
    String decoded;
    try {
      decoded = utf8.decode(base64.decode(base64.normalize(match.group(1)!.replaceAll('-', '+').replaceAll('_', '/'))));
    } on FormatException {
      throw const EduvidualException(EduvidualErrorKind.auth, 'Der Anmelde-Link ist beschädigt.');
    }
    final parts = decoded.split(':::');
    if (parts.length < 2 || parts[1].isEmpty) {
      throw const EduvidualException(EduvidualErrorKind.auth, 'Der Anmelde-Link ist beschädigt.');
    }
    final site = siteUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final candidates = {
      md5.convert(utf8.encode('$site$passport')).toString(),
      // Moodle signs with its own wwwroot; accept it with or without "www.".
      md5.convert(utf8.encode('${site.replaceFirst('://www.', '://')}$passport')).toString(),
      md5.convert(utf8.encode('${site.replaceFirst('://', '://www.')}$passport')).toString(),
    };
    if (!candidates.contains(parts[0])) {
      throw const EduvidualException(
        EduvidualErrorKind.auth,
        'Der Anmelde-Link gehört nicht zu dieser Anmeldung. Bitte erneut im Browser anmelden.',
      );
    }
    return parts[1];
  }

  /// Signs in with a token from the browser login and checks it.
  Future<EduvidualAccount> loginWithToken(String token) {
    _token = token;
    return siteInfo();
  }

  // ---------------------------------------------------------------- data

  /// The account behind the token; also checks the needed functions.
  Future<EduvidualAccount> siteInfo() async {
    final info = await _call(fnSiteInfo, const {}) as Map;
    final functions = <String>{
      for (final f in (info['functions'] as List? ?? const []))
        if (f is Map && f['name'] is String) f['name'] as String,
    };
    final missing = {fnCourses, fnAssignments}.difference(functions);
    if (functions.isNotEmpty && missing.isNotEmpty) {
      throw EduvidualException(
        EduvidualErrorKind.unavailable,
        'Eduvidual erlaubt über die App-Schnittstelle nicht alle nötigen Funktionen.',
        code: missing.join(','),
      );
    }
    return EduvidualAccount(
      userId: _int(info['userid']) ?? 0,
      fullName: _str(info['fullname']) ?? '',
      username: _str(info['username']) ?? '',
      siteName: _str(info['sitename']) ?? 'Eduvidual',
      siteUrl: _str(info['siteurl']) ?? _base,
      functions: functions,
    );
  }

  /// Courses, all pages: current ones (in progress, not hidden) or, with
  /// [classification] `all`, also past and future ones.
  Future<List<EduvidualCourse>> courses({String classification = 'inprogress'}) async {
    const pageSize = 50;
    final out = <EduvidualCourse>[];
    var offset = 0;
    for (var page = 0; page < 40; page++) {
      final body = await _call(fnCourses, {'classification': classification, 'limit': pageSize, 'offset': offset}) as Map;
      final list = body['courses'];
      if (list is! List) throw _schema('$fnCourses.courses');
      for (final c in list) {
        if (c is Map && _int(c['id']) != null) out.add(EduvidualCourse.fromJson(c.cast<String, dynamic>()));
      }
      // A page can be shorter than the limit while more follow (Moodle filters
      // hidden courses after paging), so only an empty page or a stuck
      // `nextoffset` ends the loop.
      final next = _int(body['nextoffset']);
      if (list.isEmpty || next == null || next <= offset) break;
      offset = next;
    }
    return out;
  }

  /// All assignments of [courseIds] (also submitted ones and ones without a
  /// due date). Never called with an empty list: Moodle would return all.
  Future<List<EduvidualAssignment>> assignments(Iterable<EduvidualCourse> courses) async {
    final byId = {for (final c in courses) c.id: c};
    if (byId.isEmpty) return const [];
    final body = await _call(fnAssignments, {'courseids': byId.keys.toList()}) as Map;
    final out = <EduvidualAssignment>[];
    for (final c in (body['courses'] as List? ?? const [])) {
      if (c is! Map) continue;
      final courseId = _int(c['id']) ?? 0;
      final courseName = _str(c['fullname']) ?? byId[courseId]?.fullName ?? '';
      for (final a in (c['assignments'] as List? ?? const [])) {
        if (a is Map && _int(a['cmid']) != null) {
          out.add(EduvidualAssignment.fromJson(a.cast<String, dynamic>(), courseId: courseId, courseName: courseName));
        }
      }
    }
    return out;
  }

  /// Submission and grading state of one assignment; `null` if Moodle does
  /// not tell (no rights, function missing). Network errors propagate.
  Future<EduvidualSubmission?> submissionStatus(int assignId) async {
    try {
      final body = await _call(fnSubmission, {'assignid': assignId}) as Map;
      return EduvidualSubmission.fromJson(body.cast<String, dynamic>());
    } on EduvidualException catch (e) {
      if (e.kind == EduvidualErrorKind.network || e.kind == EduvidualErrorKind.auth) rethrow;
      return null;
    }
  }

  /// Upcoming deadlines of all activity types (assignments, quizzes, …) from
  /// the Moodle timeline, from [from] on.
  Future<List<EduvidualEvent>> upcomingEvents({required DateTime from, int limit = 50}) async {
    final body = await _call(fnActionEvents, {
      'timesortfrom': from.millisecondsSinceEpoch ~/ 1000,
      'limitnum': limit,
    }) as Map;
    return [
      for (final e in (body['events'] as List? ?? const []))
        if (e is Map && _int(e['id']) != null) EduvidualEvent.fromJson(e.cast<String, dynamic>()),
    ];
  }

  /// Sections and activities/files of one course.
  Future<List<EduvidualSection>> courseContents(int courseId) async {
    final body = await _call(fnContents, {'courseid': courseId});
    if (body is! List) throw _schema(fnContents);
    return [
      for (final s in body)
        if (s is Map) EduvidualSection.fromJson(s.cast<String, dynamic>()),
    ];
  }

  /// Overall grade per course (if the site allows the grade overview).
  Future<Map<int, String>> courseGrades() async {
    try {
      final body = await _call(fnCourseGrades, const {}) as Map;
      return {
        for (final g in (body['grades'] as List? ?? const []))
          if (g is Map && _int(g['courseid']) != null && (_str(g['grade']) ?? '').isNotEmpty)
            _int(g['courseid'])!: _str(g['grade'])!,
      };
    } on EduvidualException catch (e) {
      if (e.kind == EduvidualErrorKind.network || e.kind == EduvidualErrorKind.auth) rethrow;
      return const {};
    }
  }

  // Activity details: the raw Moodle answer (the store caches it as it is,
  // the models parse it with `listFrom`).

  /// Pages of [courseIds] ([EduvidualPage.listFrom]).
  Future<Object?> pages(List<int> courseIds) => _call(fnPages, {'courseids': courseIds});

  /// Forums of [courseIds] ([EduvidualForum.listFrom]).
  Future<Object?> forums(List<int> courseIds) => _call(fnForums, {'courseids': courseIds});

  /// Discussions of a forum, newest first ([EduvidualDiscussion.listFrom]).
  Future<Object?> discussions(int forumId, {int perPage = 50}) =>
      _call(fnDiscussions, {'forumid': forumId, 'sortorder': -1, 'page': 0, 'perpage': perPage});

  /// Posts of a discussion ([EduvidualPost.listFrom]).
  Future<Object?> posts(int discussionId) => _call(fnPosts, {'discussionid': discussionId});

  /// Quizzes of [courseIds] ([EduvidualQuiz.listFrom]).
  Future<Object?> quizzes(List<int> courseIds) => _call(fnQuizzes, {'courseids': courseIds});

  /// The user's attempts of a quiz ([EduvidualQuizAttempt.listFrom]).
  Future<Object?> quizAttempts(int quizId) => _call(fnQuizAttempts, {'quizid': quizId, 'status': 'all'});

  /// The user's grade report of a course ([EduvidualGradeItem.listFrom]).
  Future<Object?> gradeItems(int courseId, int userId) => _call(fnGradeItems, {'courseid': courseId, 'userid': userId});

  /// Upcoming calendar events ([eduvidualCalendarFrom]).
  Future<Object?> calendar() => _call(fnCalendar, const {});

  /// Latest notifications ([EduvidualNotification.listFrom]).
  Future<Object?> notifications(int userId, {int limit = 50}) =>
      _call(fnNotifications, {'useridto': userId, 'limit': limit, 'offset': 0, 'newestfirst': 1});

  /// Submission status as Moodle sent it ([EduvidualSubmissionEdit.fromStatus]).
  Future<Object?> submissionDetails(int assignId) => _call(fnSubmission, {'assignid': assignId});

  // ---------------------------------------------------------------- writes

  /// Uploads [files] into one new draft area and returns its item id (for
  /// [saveSubmission]). Nothing is handed in by this.
  Future<int> uploadDraft(List<({String name, List<int> bytes})> files) {
    if (files.isEmpty) throw ArgumentError('no files');
    return _withSession(() async {
      final token = _token;
      if (token == null || token.isEmpty) {
        throw const EduvidualException(EduvidualErrorKind.auth, 'Nicht bei Eduvidual angemeldet.');
      }
      final request = http.MultipartRequest('POST', Uri.parse('$_base/webservice/upload.php'))
        ..fields.addAll({'token': token, 'filearea': 'draft', 'itemid': '0'});
      for (var i = 0; i < files.length; i++) {
        request.files.add(http.MultipartFile.fromBytes('file_${i + 1}', files[i].bytes, filename: files[i].name));
      }
      final resp = await _send(
        () async => http.Response.fromStream(await _http.send(request)),
        timeout: const Duration(minutes: 5),
      );
      final body = _json(resp, 'Hochladen');
      if (body is Map && (body.containsKey('error') || body.containsKey('errorcode'))) _throwMoodle(body['errorcode']);
      final itemId = body is List && body.isNotEmpty && body.first is Map ? _int((body.first as Map)['itemid']) : null;
      if (itemId == null || body is! List || body.length != files.length) {
        throw const EduvidualException(EduvidualErrorKind.schema, 'Hochladen: unerwartete Antwort.');
      }
      return itemId;
    });
  }

  /// Saves the submission of an assignment: [html] as online text, [filesItemId]
  /// (from [uploadDraft]) as the complete new file list. Left out = unchanged.
  /// With "drafts" off at the assignment this already hands it in.
  Future<void> saveSubmission(int assignId, {String? html, int? filesItemId}) => _write(fnSaveSubmission, {
        'assignmentid': assignId,
        'plugindata': {
          if (html != null) 'onlinetext_editor': {'text': html, 'format': 1, 'itemid': 0},
          'files_filemanager': ?filesItemId,
        },
      });

  /// Hands in the saved draft for grading.
  Future<void> submitForGrading(int assignId, {bool acceptStatement = false}) =>
      _write(fnSubmitForGrading, {'assignmentid': assignId, 'acceptsubmissionstatement': acceptStatement});

  /// Answers a forum post; returns the new post id.
  Future<int?> replyToPost(int postId, {required String subject, required String html}) async {
    final body = await _write(fnAddPost, {'postid': postId, 'subject': subject, 'message': html, 'messageformat': 1});
    return body is Map ? _int(body['postid']) : null;
  }

  /// Starts a discussion in a forum; returns its id.
  Future<int?> startDiscussion(int forumId, {required String subject, required String html}) async {
    final body = await _write(fnAddDiscussion, {'forumid': forumId, 'subject': subject, 'message': html, 'messageformat': 1});
    return body is Map ? _int(body['discussionid']) : null;
  }

  Future<void> markNotificationRead(int notificationId) =>
      _write(fnMarkNotificationRead, {'notificationid': notificationId});

  /// Plain text typed in Schulpult as Moodle HTML.
  static String textToHtml(String text) => text
      .trim()
      .split(RegExp(r'\r?\n'))
      .map((l) => l.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;'))
      .join('<br>');

  /// Moodle file URLs need the token to download (`pluginfile.php` →
  /// `webservice/pluginfile.php?token=…`). Only for opening in the browser.
  Uri fileUri(String fileUrl) {
    final uri = Uri.parse(fileUrl);
    if (!isSiteUrl(uri)) return uri; // the token never leaves Eduvidual
    final path = uri.path.contains('/webservice/pluginfile.php')
        ? uri.path
        : uri.path.replaceFirst('/pluginfile.php', '/webservice/pluginfile.php');
    return uri.replace(path: path, queryParameters: {...uri.queryParameters, 'token': _token ?? ''});
  }

  /// Same host as the Eduvidual site (with or without `www.`), https only.
  bool isSiteUrl(Uri uri) {
    String bare(String h) => h.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    return uri.isScheme('https') && bare(uri.host) == bare(Uri.parse(_base).host);
  }

  /// Downloads a course file (with the token, Eduvidual only).
  Future<List<int>> downloadFile(String fileUrl) async {
    final resp = await _send(() => _http.get(_fileUriChecked(fileUrl)), timeout: const Duration(minutes: 5));
    _checkFile(resp);
    return resp.bodyBytes;
  }

  /// Streams a course file into [file] (see [pipeToFile]) with the same
  /// checks as [downloadFile]; no total time limit, only an idle timeout.
  Future<void> downloadTo(
    String fileUrl,
    File file, {
    void Function(int received, int total)? onProgress,
    bool Function()? cancelled,
  }) async {
    final uri = _fileUriChecked(fileUrl);
    try {
      final resp = await _http.send(http.Request('GET', uri)).timeout(requestTimeout);
      final type = resp.headers['content-type'] ?? '';
      if (resp.statusCode == 200 && !type.contains('json') && !type.contains('text/html')) {
        return await pipeToFile(resp.stream, file, total: resp.contentLength ?? 0, onProgress: onProgress, cancelled: cancelled);
      }
      // An error or a web page: small, read it whole to tell which.
      final whole = await http.Response.fromStream(resp);
      _checkFile(whole);
      await pipeToFile(Stream.value(whole.bodyBytes), file, total: whole.bodyBytes.length, onProgress: onProgress, cancelled: cancelled);
    } on TimeoutException {
      throw const EduvidualException(EduvidualErrorKind.network, 'Zeitüberschreitung bei Eduvidual.');
    } on http.ClientException catch (e) {
      throw EduvidualException(EduvidualErrorKind.network, 'Eduvidual nicht erreichbar.', code: e.message.length > 60 ? null : e.message);
    }
  }

  Uri _fileUriChecked(String fileUrl) {
    final uri = fileUri(fileUrl);
    if (!isSiteUrl(uri)) {
      throw const EduvidualException(EduvidualErrorKind.denied, 'Datei liegt nicht auf Eduvidual.');
    }
    return uri;
  }

  /// Moodle error (JSON), the login page or a bad status instead of a file.
  static void _checkFile(http.Response resp) {
    final type = resp.headers['content-type'] ?? '';
    if (type.contains('json')) {
      final body = _json(resp, 'Datei');
      if (body is Map && body.containsKey('errorcode')) _throwMoodle(body['errorcode']);
    }
    if (type.contains('text/html') && utf8.decode(resp.bodyBytes, allowMalformed: true).contains('name="logintoken"')) {
      throw const EduvidualException(EduvidualErrorKind.auth, 'Datei: Eduvidual hat die Anmeldeseite geliefert.');
    }
    if (resp.statusCode != 200) {
      throw EduvidualException(EduvidualErrorKind.other, 'Datei: HTTP ${resp.statusCode}.');
    }
  }

  void close() => _http.close();

  // ---------------------------------------------------------------- plumbing

  Future<Object?> _call(String function, Map<String, Object?> params) async {
    if (!readOnlyFunctions.contains(function)) {
      throw EduvidualException(EduvidualErrorKind.other, 'Nicht erlaubte Funktion.', code: function);
    }
    return _withSession(() => _callOnce(function, params));
  }

  /// A change in Eduvidual; Moodle's warnings (not saved, not allowed) are
  /// errors.
  Future<Object?> _write(String function, Map<String, Object?> params) async {
    if (!writeFunctions.contains(function)) {
      throw EduvidualException(EduvidualErrorKind.other, 'Nicht erlaubte Funktion.', code: function);
    }
    final body = await _withSession(() => _callOnce(function, params));
    final warnings = body is List ? body : (body is Map ? body['warnings'] : null);
    if (warnings is List && warnings.isNotEmpty) {
      final w = warnings.first;
      final code = w is Map ? '${w['warningcode'] ?? w['item'] ?? 'warning'}' : 'warning';
      throw EduvidualException(
        EduvidualErrorKind.denied,
        'Eduvidual hat die Änderung nicht übernommen.',
        code: code.length > 60 ? code.substring(0, 60) : code,
      );
    }
    return body;
  }

  /// Runs [run]; after a rejected token once more with a renewed one. Only a
  /// rejected token is retried (the call did not run), never a timeout,
  /// which may have reached Eduvidual.
  Future<T> _withSession<T>(Future<T> Function() run) async {
    final used = _token;
    try {
      return await run();
    } on EduvidualException catch (e) {
      if (!_sessionCodes.contains(e.code) || _username == null || _password == null) rethrow;
      if (_token == used) await _renew();
      return run();
    }
  }

  Future<Object?> _callOnce(String function, Map<String, Object?> params) async {
    final token = _token;
    if (token == null || token.isEmpty) {
      throw const EduvidualException(EduvidualErrorKind.auth, 'Nicht bei Eduvidual angemeldet.');
    }
    final resp = await _send(() => _http.post(
          Uri.parse('$_base/webservice/rest/server.php'),
          body: {
            'wstoken': token,
            'wsfunction': function,
            'moodlewsrestformat': 'json',
            ...flatten(params),
          },
        ));
    if (resp.statusCode == 403 || resp.statusCode == 404) {
      throw EduvidualException(EduvidualErrorKind.unavailable, 'App-Schnittstelle nicht verfügbar.', code: 'http${resp.statusCode}');
    }
    if (resp.statusCode == 429 || resp.statusCode >= 500) {
      throw EduvidualException(EduvidualErrorKind.network, 'Eduvidual antwortet gerade nicht.', code: 'http${resp.statusCode}');
    }
    final body = _json(resp, function);
    if (body is Map && (body.containsKey('exception') || body.containsKey('errorcode'))) {
      _throwMoodle(body['errorcode']);
    }
    return body;
  }

  Future<http.Response> _send(Future<http.Response> Function() send, {Duration? timeout}) async {
    try {
      return await send().timeout(timeout ?? requestTimeout);
    } on TimeoutException {
      throw const EduvidualException(EduvidualErrorKind.network, 'Zeitüberschreitung bei Eduvidual.');
    } on http.ClientException catch (e) {
      throw EduvidualException(EduvidualErrorKind.network, 'Eduvidual nicht erreichbar.', code: e.message.length > 60 ? null : e.message);
    }
  }

  /// A login page or HTML instead of JSON is a failure, never "empty".
  static Object? _json(http.Response resp, String what) {
    final text = utf8.decode(resp.bodyBytes, allowMalformed: true);
    if (text.contains('name="logintoken"')) {
      throw EduvidualException(EduvidualErrorKind.auth, '$what: Eduvidual hat die Anmeldeseite geliefert.');
    }
    if (text.trimLeft().startsWith('<')) {
      throw EduvidualException(EduvidualErrorKind.schema, '$what: Statt Daten kam eine Webseite (Fehler oder Wartung).');
    }
    try {
      return jsonDecode(text);
    } on FormatException {
      throw EduvidualException(EduvidualErrorKind.schema, '$what: Antwort ist kein JSON.');
    }
  }

  static const _credentialCodes = {'invalidlogin', 'wrongusernamepassword'};
  static const _accountMessages = {
    'usernotconfirmed': 'Das Eduvidual-Konto ist noch nicht bestätigt.',
    'passwordisexpired': 'Das Eduvidual-Kennwort ist abgelaufen und muss im Browser erneuert werden.',
    'restoredaccountresetpassword': 'Das Eduvidual-Kennwort muss im Browser neu gesetzt werden.',
    'noguest': 'Mit einem Gastzugang ist kein Zugriff möglich.',
    'wsaccessusersuspended': 'Das Eduvidual-Konto ist gesperrt.',
    'wsaccessuserexpired': 'Das Eduvidual-Konto ist abgelaufen.',
    'wsaccessuserdeleted': 'Das Eduvidual-Konto existiert nicht mehr.',
    'wsaccessuserunconfirmed': 'Das Eduvidual-Konto ist noch nicht bestätigt.',
    'wsaccessusernologin': 'Für dieses Eduvidual-Konto ist keine Anmeldung erlaubt.',
  };
  static const _sessionCodes = {'invalidtoken', 'servicerequireslogin', 'invalidsesskey', 'requireloginerror'};
  static const _unavailableCodes = {'enablewsdescription', 'servicenotavailable', 'accessexception'};

  /// Translates a Moodle errorcode (port of SchulSync's `_raise_moodle_error`).
  static Never _throwMoodle(Object? rawCode) {
    final code = rawCode.toString().replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '');
    final c = code.isEmpty ? 'unknown' : (code.length > 60 ? code.substring(0, 60) : code);
    if (_credentialCodes.contains(c)) {
      throw EduvidualException(EduvidualErrorKind.auth, 'Eduvidual hat Benutzername oder Passwort nicht akzeptiert.', code: c);
    }
    final account = _accountMessages[c];
    if (account != null) throw EduvidualException(EduvidualErrorKind.auth, account, code: c);
    if (_sessionCodes.contains(c)) {
      throw EduvidualException(EduvidualErrorKind.auth, 'Die Eduvidual-Anmeldung ist abgelaufen.', code: c);
    }
    if (c == 'sitemaintenance') {
      throw EduvidualException(EduvidualErrorKind.maintenance, 'Eduvidual wird gerade gewartet.', code: c);
    }
    if (_unavailableCodes.contains(c)) {
      throw EduvidualException(EduvidualErrorKind.unavailable, 'Die App-Schnittstelle ist bei Eduvidual nicht freigeschaltet.', code: c);
    }
    if (c == 'nopermissions' || c == 'requiredcapability' || c == 'sitepolicynotagreed') {
      throw EduvidualException(
        EduvidualErrorKind.denied,
        'Eduvidual verweigert den Zugriff. Melde dich einmal im Browser an und bestätige eventuelle Nutzungsbedingungen.',
        code: c,
      );
    }
    if (c == 'invalidparameter' || c == 'missingparam' || c == 'invalid_parameter_exception') {
      throw EduvidualException(EduvidualErrorKind.schema, 'Eduvidual hat die Anfrage abgelehnt (Schnittstelle geändert?).', code: c);
    }
    throw EduvidualException(EduvidualErrorKind.other, 'Eduvidual hat einen Fehler gemeldet.', code: c);
  }

  static EduvidualException _schema(String where) =>
      EduvidualException(EduvidualErrorKind.schema, 'Unerwartete Antwort von Eduvidual ($where).');

  /// PHP-style form encoding of the Moodle REST protocol: `a[0]=1`, `a[b]=2`.
  static Map<String, String> flatten(Object? value, [String prefix = '']) {
    final out = <String, String>{};
    if (value is Map) {
      value.forEach((k, v) => out.addAll(flatten(v, prefix.isEmpty ? '$k' : '$prefix[$k]')));
    } else if (value is Iterable) {
      var i = 0;
      for (final v in value) {
        out.addAll(flatten(v, '$prefix[${i++}]'));
      }
    } else if (value is bool) {
      out[prefix] = value ? '1' : '0';
    } else if (value != null) {
      out[prefix] = '$value';
    }
    return out;
  }
}

int? _int(Object? v) => v is int ? v : (v is String ? int.tryParse(v) : null);
String? _str(Object? v) => v is String ? v : null;
