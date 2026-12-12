import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:schulpult_school/auth/totp.dart';
import 'package:schulpult_school/models/planner.dart';
import 'package:schulpult_school/models/untis_models.dart';

import 'http_client_factory.dart'
    if (dart.library.js_interop) 'http_client_factory_web.dart';

/// Thrown when an endpoint does not exist on this WebUntis server (HTTP 404/501)
/// or a JSON-RPC method is unknown. Callers treat the feature as unavailable.
class UntisNotAvailableException implements Exception {
  const UntisNotAvailableException(this.message);

  final String message;

  @override
  String toString() => 'UntisNotAvailableException: $message';
}

/// Thrown when the server cannot be reached (offline, DNS, timeout).
class UntisNetworkException implements Exception {
  const UntisNetworkException(this.message);

  final String message;

  @override
  String toString() => 'UntisNetworkException: $message';
}

/// Thrown when the WebUntis account lacks permission for an endpoint or method.
class UntisPermissionException implements Exception {
  const UntisPermissionException(this.message);

  final String message;

  @override
  String toString() => 'UntisPermissionException: $message';
}

/// Thrown when WebUntis authentication fails or the session cannot be renewed.
class UntisAuthException implements Exception {
  const UntisAuthException(this.message);

  final String message;

  @override
  String toString() => 'UntisAuthException: $message';
}

/// Thrown when a WebUntis JSON-RPC or REST call returns an unexpected error.
class UntisApiException implements Exception {
  const UntisApiException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() =>
      code == null ? 'UntisApiException: $message' : 'UntisApiException($code): $message';
}

/// Client for WebUntis JSON-RPC 2.0 and REST endpoints with cookie/JWT auth
/// and automatic single-retry re-authentication on `-8520` / HTTP `401`.
class WebUntisClient {
  WebUntisClient({
    http.Client? httpClient,
    this.requestTimeout = const Duration(seconds: 20),
  }) : _rawHttpClient = httpClient ?? createHttpClient();

  final http.Client _rawHttpClient;

  /// Maximum time for one HTTP request before [UntisNetworkException].
  final Duration requestTimeout;

  late final _TimeoutClient _httpClient =
      _TimeoutClient(_rawHttpClient, () => requestTimeout);

  /// Whether this client serves generated demo data instead of WebUntis.
  bool get isDemo => false;

  UntisSession? session;

  String? _server;
  String? _school;
  String? _username;
  String? _password;
  String? _otpSecret;
  String? _corsProxyUrl;
  int _rpcCounter = 0;
  Future<UntisSession>? _reauthInFlight;

  /// Browsers block WebUntis (no CORS) and hide cookies: the web app talks
  /// to it through the Schulpult proxy on its own origin (`/untis/<host>`),
  /// which passes cookies in the [webCookieHeader] headers.
  static const isWeb = bool.fromEnvironment('dart.library.js_interop');
  static const webCookieHeader = 'X-Untis-Cookie';
  static const webSetCookieHeader = 'x-untis-set-cookie';

  String get _cookieHeader => isWeb ? webCookieHeader : 'Cookie';

  String get _baseUrl {
    final proxy = (_corsProxyUrl ?? '').trim().replaceAll(RegExp(r'/+$'), '');
    if (proxy.isNotEmpty) {
      return proxy;
    }
    final srv = (_server ?? session?.server ?? '').trim().replaceAll(RegExp(r'/+$'), '');
    if (isWeb) {
      return '${Uri.base.origin}/untis/${srv.replaceFirst(RegExp('^https?://'), '')}';
    }
    if (srv.startsWith('http://') || srv.startsWith('https://')) {
      return srv;
    }
    return 'https://$srv';
  }

  String get _activeSchool => _school ?? session?.school ?? '';

  /// Restores a previously persisted session and optional credentials for re-auth.
  void restoreSession(
    UntisSession restored, {
    String? password,
    String? otpSecret,
    String? corsProxyUrl,
  }) {
    session = restored;
    _server = restored.server;
    _school = restored.school;
    _username = restored.username;
    if (password != null) _password = password;
    if (otpSecret != null && otpSecret.isNotEmpty) _otpSecret = otpSecret;
    if (corsProxyUrl != null) _corsProxyUrl = corsProxyUrl;
  }

  /// Authenticates via JSON-RPC `authenticate`, captures session cookies, and
  /// fetches a Bearer JWT from `/WebUntis/api/token/new` (non-fatal on failure).
  Future<UntisSession> login({
    required String server,
    required String school,
    required String username,
    required String password,
    String? corsProxyUrl,
  }) async {
    _server = server.trim();
    _school = school.trim();
    _username = username.trim();
    _password = password;
    _corsProxyUrl = corsProxyUrl;

    final authUri = Uri.parse(
      '$_baseUrl/WebUntis/jsonrpc.do?school=${Uri.encodeQueryComponent(_activeSchool)}',
    );
    final payload = jsonEncode({
      'id': '${++_rpcCounter}',
      'method': 'authenticate',
      'params': {
        'user': _username,
        'password': _password,
        'client': 'Schulpult',
      },
      'jsonrpc': '2.0',
    });

    final response = await _httpClient.post(
      authUri,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: payload,
    );

    if (response.statusCode >= 400) {
      throw UntisAuthException(
        'Authentication failed with HTTP ${response.statusCode}',
      );
    }

    final decoded = _decodeJsonMap(response.body);
    final error = decoded['error'];
    if (error is Map) {
      final message = error['message']?.toString() ?? 'Authentication failed';
      throw UntisAuthException(message);
    }

    final result = decoded['result'];
    if (result is! Map) {
      throw const UntisAuthException('Missing authenticate result');
    }

    final resultMap = Map<String, dynamic>.from(result);
    final sessionId = resultMap['sessionId']?.toString() ?? '';
    if (sessionId.isEmpty) {
      throw const UntisAuthException('Empty sessionId returned');
    }

    final cookies = _parseSetCookies(response.headers['set-cookie'] ?? response.headers[webSetCookieHeader]);
    cookies.putIfAbsent('JSESSIONID', () => sessionId);

    final jwtToken = await _fetchJwtToken(cookies);

    final newSession = UntisSession(
      server: _server!,
      school: _school!,
      username: _username!,
      sessionId: sessionId,
      personId: _toInt(resultMap['personId']),
      personType: _toInt(resultMap['personType']),
      klasseId: _toInt(resultMap['klasseId']),
      jwtToken: jwtToken,
      cookies: Map<String, String>.unmodifiable(cookies),
    );
    session = newSession;
    return newSession;
  }

  /// Logs in with saved credentials: the app secret (QR login) when there
  /// is one, else username and password.
  Future<UntisSession> loginWithCredentials(SavedCredentials creds, {String? corsProxyUrl}) {
    final proxy = creds.corsProxyUrl.isNotEmpty ? creds.corsProxyUrl : corsProxyUrl;
    if (creds.usesSecret) {
      return loginWithSecret(
        server: creds.server,
        school: creds.school,
        username: creds.username,
        secret: creds.otpSecret,
        corsProxyUrl: proxy,
      );
    }
    return login(
      server: creds.server,
      school: creds.school,
      username: creds.username,
      password: creds.password,
      corsProxyUrl: proxy,
    );
  }

  /// Logs in with the app secret from the WebUntis QR code (works for
  /// schools with Microsoft/SSO login too): sends a fresh one-time code to
  /// `jsonrpc_intern.do?m=getUserData2017` like the Untis Mobile app.
  Future<UntisSession> loginWithSecret({
    required String server,
    required String school,
    required String username,
    required String secret,
    String? corsProxyUrl,
    DateTime? now,
  }) async {
    _server = server.trim();
    _school = school.trim();
    _username = username.trim();
    _otpSecret = secret.trim();
    _password = null;
    _corsProxyUrl = corsProxyUrl;

    final time = now ?? DateTime.now();
    final String otp;
    try {
      otp = Totp.code(_otpSecret!, time);
    } on FormatException {
      throw const UntisAuthException('Invalid app secret');
    }
    final uri = Uri.parse(
      '$_baseUrl/WebUntis/jsonrpc_intern.do?m=getUserData2017'
      '&school=${Uri.encodeQueryComponent(_activeSchool)}&v=i2.2',
    );
    final response = await _httpClient.post(
      uri,
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({
        'id': '${++_rpcCounter}',
        'method': 'getUserData2017',
        'params': [
          {
            'auth': {
              'clientTime': time.millisecondsSinceEpoch,
              'user': _username,
              'otp': int.parse(otp),
            },
          },
        ],
        'jsonrpc': '2.0',
      }),
    );
    if (response.statusCode >= 400) {
      throw UntisAuthException('Authentication failed with HTTP ${response.statusCode}');
    }
    final decoded = _decodeJsonMap(response.body);
    final error = decoded['error'];
    if (error is Map) {
      throw UntisAuthException(error['message']?.toString() ?? 'Authentication failed');
    }
    final result = decoded['result'];
    final userData = result is Map && result['userData'] is Map
        ? Map<String, dynamic>.from(result['userData'] as Map)
        : const <String, dynamic>{};

    final cookies = _parseSetCookies(response.headers['set-cookie'] ?? response.headers[webSetCookieHeader]);
    final sessionId = cookies['JSESSIONID'] ?? '';
    if (sessionId.isEmpty) {
      throw const UntisAuthException('No session returned');
    }
    final jwtToken = await _fetchJwtToken(cookies);

    var personId = _toInt(userData['elemId']);
    var personType = _personTypeOf(userData['elemType']);
    if (personId == 0 && jwtToken != null) {
      // Fallback: the person behind the account from the app data.
      try {
        final appData = await _httpClient.get(
          Uri.parse('$_baseUrl/WebUntis/api/rest/view/v1/app/data'),
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $jwtToken',
            _cookieHeader: _formatCookieHeader(cookies),
          },
        );
        final user = _decodeJsonMap(appData.body)['user'];
        if (user is Map) {
          final person = user['person'];
          if (person is Map) personId = _toInt(person['id']);
          final roles = user['roles'];
          if (roles is List && roles.map((r) => r.toString().toUpperCase()).contains('TEACHER')) {
            personType = 2;
          }
        }
      } catch (_) {
        // Keep what getUserData2017 returned.
      }
    }

    final newSession = UntisSession(
      server: _server!,
      school: _school!,
      username: _username!,
      sessionId: sessionId,
      personId: personId,
      personType: personType,
      klasseId: _toInt(userData['klasseId']),
      jwtToken: jwtToken,
      cookies: Map<String, String>.unmodifiable(cookies),
    );
    session = newSession;
    return newSession;
  }

  static int _personTypeOf(Object? raw) {
    if (raw is num) return raw.toInt();
    return switch (raw?.toString().toUpperCase()) {
      'KLASSE' || 'CLASS' => 1,
      'TEACHER' => 2,
      'SUBJECT' => 3,
      'ROOM' => 4,
      _ => 5,
    };
  }

  /// Fetches timetable lessons for [elementId] / [elementType] within [start]..[end].
  Future<List<UntisLesson>> getTimetable({
    required int elementId,
    required int elementType,
    required DateTime start,
    required DateTime end,
  }) async {
    final result = await _rpcCall('getTimetable', {
      'options': {
        'element': {
          'id': elementId,
          'type': elementType,
        },
        'startDate': formatUntisDate(start),
        'endDate': formatUntisDate(end),
        'showInfo': true,
        'showSubstText': true,
        'showLsText': true,
        'showLsNumber': true,
        'showStudentgroup': true,
        'klasseFields': ['id', 'name', 'longname'],
        'roomFields': ['id', 'name', 'longname'],
        'subjectFields': ['id', 'name', 'longname'],
        'teacherFields': ['id', 'name', 'longname'],
      },
    });

    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((item) => UntisLesson.fromJson(Map<String, dynamic>.from(item)))
        .toList(growable: false);
  }

  /// Fetches teachers, klassen, rooms, subjects, and timegrid slots.
  /// Individual restricted entities (`UntisPermissionException`) degrade to `[]`.
  Future<MasterData> getMasterData() async {
    final results = await Future.wait([
      _fetchEntities('getTeachers', defaultType: 2),
      _fetchEntities('getKlassen', defaultType: 1),
      _fetchEntities('getRooms', defaultType: 4),
      _fetchEntities('getSubjects', defaultType: 3),
      _fetchTimegrid(),
    ]);

    return MasterData(
      teachers: results[0] as List<UntisEntity>,
      klassen: results[1] as List<UntisEntity>,
      rooms: results[2] as List<UntisEntity>,
      subjects: results[3] as List<UntisEntity>,
      timegrid: results[4] as List<TimegridSlot>,
    );
  }

  /// Fetches student absences in [start]..[end].
  Future<List<UntisAbsence>> getAbsences(DateTime start, DateTime end) async {
    final studentId = session?.personId ?? 0;
    final uri = Uri.parse(
      '$_baseUrl/WebUntis/api/classreg/absences/students'
      '?startDate=${formatUntisDate(start)}'
      '&endDate=${formatUntisDate(end)}'
      '&studentId=$studentId'
      '&excuseStatusId=-1',
    );
    final decoded = await _restGetJson(uri);
    final items = _extractList(decoded, const ['absences', 'items', 'rows']);
    return items
        .map((item) => UntisAbsence.fromJson(item))
        .toList(growable: false);
  }

  /// Submits a self-reported absence. Throws [UntisPermissionException] on 403/405.
  Future<void> reportAbsence({
    required DateTime start,
    required DateTime end,
    required String reason,
    String note = '',
    bool wholeDay = true,
  }) async {
    final uri = Uri.parse('$_baseUrl/WebUntis/api/classreg/absences/students');
    final body = jsonEncode({
      'studentId': session?.personId ?? 0,
      'startDate': formatUntisDate(start),
      'endDate': formatUntisDate(end),
      'startTime': wholeDay ? 0 : start.hour * 100 + start.minute,
      'endTime': wholeDay ? 2359 : end.hour * 100 + end.minute,
      'reason': reason,
      'text': note,
    });
    await _restPost(uri, body, allow405AsPermission: true);
  }

  /// Fetches exams in [start]..[end].
  Future<List<UntisExam>> getExams(DateTime start, DateTime end) async {
    final studentId = session?.personId ?? 0;
    final uri = Uri.parse(
      '$_baseUrl/WebUntis/api/exams'
      '?startDate=${formatUntisDate(start)}'
      '&endDate=${formatUntisDate(end)}'
      '${studentId != 0 ? '&studentId=$studentId' : ''}'
      '&klasseId=-1&withGrades=true',
    );
    final decoded = await _restGetJson(uri);
    final items = _extractList(decoded, const ['exams', 'items', 'rows']);
    return items.map((item) => UntisExam.fromJson(item)).toList(growable: false);
  }

  /// Fetches homework assignments in [start]..[end].
  Future<List<UntisHomework>> getHomeworks(DateTime start, DateTime end) async {
    final uri = Uri.parse(
      '$_baseUrl/WebUntis/api/homeworks/lessons'
      '?startDate=${formatUntisDate(start)}'
      '&endDate=${formatUntisDate(end)}',
    );
    final decoded = await _restGetJson(uri);
    final lessonSubjects = _extractLessonSubjectMap(decoded);
    final teacherOf = _extractHomeworkTeachers(decoded);
    final items = _extractList(decoded, const ['homeworks', 'items', 'rows']);
    return items.map((item) {
      if ((item['subject'] == null || item['subject'].toString().isEmpty) &&
          item['lessonId'] != null) {
        final subject = lessonSubjects[_toInt(item['lessonId'])];
        if (subject != null) {
          item = {...item, 'subject': subject};
        }
      }
      final teacher = teacherOf[_toInt(item['id'])];
      if (teacher != null && item['teacher'] == null) item = {...item, 'teacher': teacher};
      return UntisHomework.fromJson(item);
    }).toList(growable: false);
  }

  /// Fetches class register events in [start]..[end].
  ///
  /// WebUntis offers this via JSON-RPC `getClassregEvents`; the REST path
  /// `/WebUntis/api/classreg/events` only exists on some installations and
  /// answers 404 elsewhere. A missing endpoint becomes
  /// [UntisNotAvailableException] instead of a hard error.
  Future<List<UntisClassRegEvent>> getClassRegEvents(
    DateTime start,
    DateTime end,
  ) async {
    Object? rpcError;
    try {
      final result = await _rpcCall('getClassregEvents', {
        'startDate': formatUntisDate(start),
        'endDate': formatUntisDate(end),
      });
      if (result is List) {
        return result
            .whereType<Map>()
            .map((item) {
              final map = Map<String, dynamic>.from(item);
              return UntisClassRegEvent.fromJson({
                ...map,
                'subject': map['subject'] ?? map['subjectname'] ?? '',
                'category': map['category'] ?? map['reason'] ?? '',
              });
            })
            .toList(growable: false);
      }
    } on UntisPermissionException {
      rethrow;
    } on UntisAuthException {
      rethrow;
    } on UntisNetworkException {
      rethrow;
    } catch (e) {
      rpcError = e;
    }

    final uri = Uri.parse(
      '$_baseUrl/WebUntis/api/classreg/events'
      '?startDate=${formatUntisDate(start)}'
      '&endDate=${formatUntisDate(end)}',
    );
    try {
      final decoded = await _restGetJson(uri);
      final items = _extractList(decoded, const ['events', 'items', 'rows']);
      return items
          .map((item) => UntisClassRegEvent.fromJson(item))
          .toList(growable: false);
    } on UntisNotAvailableException {
      throw UntisNotAvailableException(
        'Class register events are not offered by this server'
        '${rpcError != null ? ' ($rpcError)' : ''}',
      );
    }
  }

  /// School holidays via JSON-RPC `getHolidays`.
  Future<List<UntisHoliday>> getHolidays() async {
    final result = await _rpcCall('getHolidays', const <String, dynamic>{});
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => UntisHoliday.fromJson(Map<String, dynamic>.from(e)))
        .where((h) => h.startDate > 0 && h.endDate >= h.startDate)
        .toList(growable: false)
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
  }

  /// "News of the day" of the school (`public/news/newsWidgetData`).
  Future<List<UntisNewsItem>> getNews(DateTime day) async {
    final uri = Uri.parse(
      '$_baseUrl/WebUntis/api/public/news/newsWidgetData?date=${formatUntisDate(day)}',
    );
    final decoded = await _restGetJson(uri);
    final items = _extractList(decoded, const ['messagesOfDay', 'messages', 'items']);
    return items
        .map(UntisNewsItem.fromJson)
        .where((n) => n.subject.trim().isNotEmpty || n.text.trim().isNotEmpty)
        .toList(growable: false);
  }

  /// Topic (Lehrstoff), homework and notes of one lesson from the calendar API
  /// of the WebUntis web app. Undocumented, so parsed defensively.
  Future<LessonExtraInfo> getLessonExtraInfo(UntisLesson lesson) async {
    final current = session;
    String iso(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}T${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}:00';
    final uri = Uri.parse(
      '$_baseUrl/WebUntis/api/rest/view/v2/calendar-entry/detail'
      '?elementId=${current?.personId ?? 0}'
      '&elementType=${(current?.personType ?? 0) != 0 ? current!.personType : 5}'
      '&startDateTime=${Uri.encodeQueryComponent(iso(lesson.startDateTime))}'
      '&endDateTime=${Uri.encodeQueryComponent(iso(lesson.endDateTime))}'
      '&homeworkOption=DUE',
    );
    final decoded = await _restGetJson(uri);
    final entries = _extractList(decoded, const ['calendarEntries', 'entries', 'items']);
    if (entries.isEmpty) return const LessonExtraInfo();
    final entry = entries.first;
    String text(Object? raw) => raw == null ? '' : raw.toString().trim();
    final homework = <String>[];
    final attachments = <UntisAttachment>[
      ...UntisAttachment.listFrom(entry['attachments']),
    ];
    final rawHomework = entry['homeworks'];
    if (rawHomework is List) {
      for (final hw in rawHomework.whereType<Map>()) {
        final t = text(hw['text']);
        final remark = text(hw['remark']);
        if (t.isNotEmpty || remark.isNotEmpty) {
          homework.add([t, remark].where((s) => s.isNotEmpty).join(' – '));
        }
        attachments.addAll(UntisAttachment.listFrom(hw['attachments']));
      }
    }
    return LessonExtraInfo(
      topic: text(entry['teachingContent'] ?? entry['lessonTopic'] ?? entry['topic']),
      homework: homework,
      notes: text(entry['notesAll'] ?? entry['lessonInfo']),
      attachments: attachments,
    );
  }

  /// Current school year via JSON-RPC `getCurrentSchoolyear`.
  Future<SchoolYear?> getCurrentSchoolyear() async {
    final result = await _rpcCall('getCurrentSchoolyear', const <String, dynamic>{});
    if (result is Map) {
      final year = SchoolYear.fromJson(Map<String, dynamic>.from(result));
      if (year.startDate > 0 && year.endDate > 0) return year;
    }
    return null;
  }

  /// Raw `app/data` payload of the logged-in user (display name, school year,
  /// tenant). The structure is undocumented, so callers parse defensively.
  Future<Map<String, dynamic>> getAppData() async {
    final uri = Uri.parse('$_baseUrl/WebUntis/api/rest/view/v1/app/data');
    final decoded = await _restGetJson(uri);
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    return const {};
  }

  /// Raw `getKlassen` result including optional `teacher1` / `teacher2` ids.
  Future<List<Map<String, dynamic>>> getKlassenRaw() async {
    final result = await _rpcCall('getKlassen', const <String, dynamic>{});
    if (result is! List) return const [];
    return result
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  /// Class elements of the public timetable page config. On many servers
  /// these contain `classteacher` / `classteacher2` objects.
  Future<List<Map<String, dynamic>>> getClassPageConfigElements(
    DateTime date,
  ) async {
    final d = date.toIso8601String().substring(0, 10);
    final uri = Uri.parse(
      '$_baseUrl/WebUntis/api/public/timetable/weekly/pageconfig'
      '?type=1&date=$d&isMyTimetableSelected=true',
    );
    final decoded = await _restGetJson(uri);
    Object? candidate = decoded;
    if (candidate is Map && candidate['data'] is Map) {
      candidate = candidate['data'];
    }
    if (candidate is Map && candidate['elements'] is List) {
      return (candidate['elements'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(growable: false);
    }
    return const [];
  }

  /// Grades released to the student. Undocumented; parsed defensively.
  Future<List<UntisGrade>> getGrades(DateTime start, DateTime end) async {
    final studentId = session?.personId ?? 0;
    final uri = Uri.parse(
      '$_baseUrl/WebUntis/api/classreg/grade/gradeList'
      '?personId=$studentId'
      '&startDate=${formatUntisDate(start)}'
      '&endDate=${formatUntisDate(end)}',
    );
    final decoded = await _restGetJson(uri);
    return UntisGrade.collect(decoded);
  }

  /// Checks which optional endpoints this server offers (for diagnostics).
  Future<Map<String, String>> probeEndpoints() async {
    final now = DateTime.now();
    final results = <String, String>{};
    Future<void> probe(String name, Future<Object?> Function() call) async {
      try {
        await call();
        results[name] = 'ok';
      } on UntisPermissionException {
        results[name] = 'forbidden';
      } on UntisNotAvailableException {
        results[name] = 'missing';
      } on UntisNetworkException {
        results[name] = 'offline';
      } catch (e) {
        results[name] = 'error';
      }
    }

    await probe('timetable', () => getTimetable(
          elementId: session?.personId ?? 0,
          elementType: session?.personType ?? 5,
          start: now,
          end: now,
        ));
    await probe('schoolyear', getCurrentSchoolyear);
    await probe('appData', getAppData);
    await probe('absences', () => getAbsences(now.subtract(const Duration(days: 7)), now));
    await probe('exams', () => getExams(now, now.add(const Duration(days: 7))));
    await probe('homeworks', () => getHomeworks(now, now.add(const Duration(days: 7))));
    await probe('classreg', () => getClassRegEvents(now.subtract(const Duration(days: 7)), now));
    await probe('messages', getMessages);
    await probe('grades', () => getGrades(now.subtract(const Duration(days: 180)), now));
    await probe('classTeacher', () => getClassPageConfigElements(now));
    await probe('holidays', getHolidays);
    await probe('news', () => getNews(now));
    return results;
  }

  /// Fetches inbox messages via the v1 messages REST endpoint.
  Future<List<UntisMessage>> getMessages() async {
    final uri = Uri.parse('$_baseUrl/WebUntis/api/rest/view/v1/messages');
    final decoded = await _restGetJson(uri);
    final items = _extractList(
      decoded,
      const ['incomingMessages', 'messages', 'items', 'rows'],
    );
    return items
        .map((item) => UntisMessage.fromJson(item))
        .toList(growable: false);
  }

  /// Loads one message with its full content and attachments. WebUntis marks
  /// a message as read when its detail is requested.
  Future<UntisMessage> getMessageDetail(UntisMessage message) async {
    final uri = Uri.parse('$_baseUrl/WebUntis/api/rest/view/v1/messages/${message.id}');
    final decoded = await _restGetJson(uri);
    final map = decoded is Map ? Map<String, dynamic>.from(decoded) : const <String, dynamic>{};
    final detail = UntisMessage.fromJson({...message.toJson(), ...map, 'id': message.id});
    final content = map['content'] ?? map['body'];
    return message.copyWith(
      body: content?.toString() ?? message.body,
      isRead: true,
      fullLoaded: true,
      attachments: detail.attachments,
    );
  }

  /// Link to the WebUntis web app (fallback for things the API cannot open).
  Uri? webAppUri([String fragment = '']) {
    final srv = (_server ?? session?.server ?? '').trim();
    if (srv.isEmpty) return null;
    final base = srv.startsWith('http') ? srv : 'https://$srv';
    final school = Uri.encodeQueryComponent(_activeSchool);
    return Uri.parse('$base/WebUntis/?school=$school${fragment.isEmpty ? '' : '#$fragment'}');
  }

  /// Logs out via JSON-RPC `logout` and clears the current session state.
  Future<void> logout() async {
    final current = session;
    if (current != null && _activeSchool.isNotEmpty) {
      try {
        final uri = Uri.parse(
          '$_baseUrl/WebUntis/jsonrpc.do?school=${Uri.encodeQueryComponent(_activeSchool)}',
        );
        await _httpClient.post(
          uri,
          headers: _rpcHeaders(),
          body: jsonEncode({
            'id': '${++_rpcCounter}',
            'method': 'logout',
            'params': const <String, dynamic>{},
            'jsonrpc': '2.0',
          }),
        );
      } catch (_) {
        // Best-effort server logout; local session is always cleared.
      }
    }
    session = null;
    _password = null;
    _otpSecret = null;
  }

  /// Closes the underlying HTTP client.
  void close() => _httpClient.close();

  Future<List<UntisEntity>> _fetchEntities(
    String method, {
    required int defaultType,
  }) async {
    try {
      final result = await _rpcCall(method, const <String, dynamic>{});
      if (result is! List) return const [];
      return result
          .whereType<Map>()
          .map(
            (item) => UntisEntity.fromJson(
              Map<String, dynamic>.from(item),
              defaultType: defaultType,
            ),
          )
          .toList(growable: false);
    } on UntisPermissionException {
      return const [];
    }
  }

  Future<List<TimegridSlot>> _fetchTimegrid() async {
    try {
      final result = await _rpcCall('getTimegridUnits', const <String, dynamic>{});
      if (result is! List) return const [];

      final slots = <TimegridSlot>[];
      final seen = <String>{};
      for (final entry in result.whereType<Map>()) {
        final units = entry['timeUnits'];
        if (units is List) {
          for (final unit in units.whereType<Map>()) {
            final slot = TimegridSlot.fromJson(Map<String, dynamic>.from(unit));
            final key = '${slot.name}|${slot.startTime}|${slot.endTime}';
            if (seen.add(key)) {
              slots.add(slot);
            }
          }
        } else if (entry.containsKey('startTime')) {
          final slot = TimegridSlot.fromJson(Map<String, dynamic>.from(entry));
          final key = '${slot.name}|${slot.startTime}|${slot.endTime}';
          if (seen.add(key)) {
            slots.add(slot);
          }
        }
      }
      return List<TimegridSlot>.unmodifiable(slots);
    } on UntisPermissionException {
      return const [];
    }
  }

  Future<Object?> _rpcCall(
    String method,
    Object params, {
    bool retried = false,
  }) async {
    final uri = Uri.parse(
      '$_baseUrl/WebUntis/jsonrpc.do?school=${Uri.encodeQueryComponent(_activeSchool)}',
    );
    final response = await _httpClient.post(
      uri,
      headers: _rpcHeaders(),
      body: jsonEncode({
        'id': '${++_rpcCounter}',
        'method': method,
        'params': params,
        'jsonrpc': '2.0',
      }),
    );

    if (response.statusCode == 401) {
      if (!retried) {
        await _reauthenticate();
        return _rpcCall(method, params, retried: true);
      }
      throw const UntisAuthException('HTTP 401 after re-authentication');
    }

    if (response.statusCode == 403) {
      throw UntisPermissionException('No permission for $method (HTTP 403)');
    }

    if (response.statusCode >= 400) {
      throw UntisApiException(
        'HTTP ${response.statusCode} calling $method',
        code: response.statusCode,
      );
    }

    final decoded = _decodeJsonMap(response.body);
    final error = decoded['error'];
    if (error is Map) {
      final code = _toInt(error['code']);
      final message = error['message']?.toString() ?? 'WebUntis RPC error';
      if (code == -8520) {
        if (!retried) {
          await _reauthenticate();
          return _rpcCall(method, params, retried: true);
        }
        throw UntisAuthException(message);
      }
      if (code == -8509) {
        throw UntisPermissionException(message);
      }
      if (code == -32601) {
        throw UntisNotAvailableException('$method: $message');
      }
      throw UntisApiException(message, code: code);
    }

    return decoded['result'];
  }

  Future<Object?> _restGetJson(Uri uri, {bool retried = false}) async {
    final response = await _httpClient.get(uri, headers: _restHeaders());

    if (response.statusCode == 401) {
      if (!retried) {
        await _reauthenticate();
        return _restGetJson(uri, retried: true);
      }
      throw const UntisAuthException('HTTP 401 after re-authentication');
    }

    if (response.statusCode == 403) {
      throw UntisPermissionException('No permission for ${uri.path}');
    }

    if (response.statusCode == 404 || response.statusCode == 501) {
      throw UntisNotAvailableException(
        'HTTP ${response.statusCode} for ${uri.path}',
      );
    }

    if (response.statusCode >= 400) {
      throw UntisApiException(
        'HTTP ${response.statusCode} for ${uri.path}',
        code: response.statusCode,
      );
    }

    final body = response.body.trim();
    if (body.isEmpty) return const <String, dynamic>{};
    try {
      return jsonDecode(body);
    } on FormatException {
      // HTML login pages or proxies instead of JSON: endpoint not usable.
      throw UntisNotAvailableException('Unexpected non-JSON reply for ${uri.path}');
    }
  }

  Future<void> _restPost(
    Uri uri,
    String body, {
    bool retried = false,
    bool allow405AsPermission = false,
  }) async {
    final headers = {
      ..._restHeaders(),
      'Content-Type': 'application/json',
    };
    final response = await _httpClient.post(uri, headers: headers, body: body);

    if (response.statusCode == 401) {
      if (!retried) {
        await _reauthenticate();
        return _restPost(
          uri,
          body,
          retried: true,
          allow405AsPermission: allow405AsPermission,
        );
      }
      throw const UntisAuthException('HTTP 401 after re-authentication');
    }

    if (response.statusCode == 403 ||
        (allow405AsPermission && response.statusCode == 405)) {
      throw UntisPermissionException(
        'No permission for ${uri.path} (HTTP ${response.statusCode})',
      );
    }

    if (response.statusCode >= 400) {
      throw UntisApiException(
        'HTTP ${response.statusCode} for ${uri.path}',
        code: response.statusCode,
      );
    }
  }

  Future<UntisSession> _reauthenticate() {
    final inFlight = _reauthInFlight;
    if (inFlight != null) return inFlight;

    final server = _server ?? session?.server;
    final school = _school ?? session?.school;
    final username = _username ?? session?.username;
    final password = _password;
    final secret = _otpSecret;
    if (secret != null &&
        secret.isNotEmpty &&
        server != null &&
        school != null &&
        username != null) {
      final future = loginWithSecret(
        server: server,
        school: school,
        username: username,
        secret: secret,
        corsProxyUrl: _corsProxyUrl,
      ).whenComplete(() {
        _reauthInFlight = null;
      });
      _reauthInFlight = future;
      return future;
    }
    if (server == null ||
        server.isEmpty ||
        school == null ||
        school.isEmpty ||
        username == null ||
        username.isEmpty ||
        password == null) {
      throw const UntisAuthException('Cannot re-authenticate without credentials');
    }

    final future = login(
      server: server,
      school: school,
      username: username,
      password: password,
      corsProxyUrl: _corsProxyUrl,
    ).whenComplete(() {
      _reauthInFlight = null;
    });
    _reauthInFlight = future;
    return future;
  }

  Future<String?> _fetchJwtToken(Map<String, String> cookies) async {
    try {
      final tokenUri = Uri.parse('$_baseUrl/WebUntis/api/token/new');
      final headers = <String, String>{'Accept': 'text/plain, application/json'};
      final cookieValue = _formatCookieHeader(cookies);
      if (cookieValue.isNotEmpty) {
        headers[_cookieHeader] = cookieValue;
      }

      final response = await _httpClient.get(tokenUri, headers: headers);
      if (response.statusCode != 200) return null;

      final body = response.body.trim();
      if (body.isEmpty) return null;

      if (body.startsWith('{')) {
        final decoded = _decodeJsonMap(body);
        final token = decoded['token'] ?? decoded['jwt'] ?? decoded['result'];
        final text = token?.toString().trim() ?? '';
        return text.isEmpty ? null : text;
      }

      if (body.startsWith('"') && body.endsWith('"') && body.length >= 2) {
        final unquoted = body.substring(1, body.length - 1).trim();
        return unquoted.isEmpty ? null : unquoted;
      }
      return body;
    } catch (_) {
      return null;
    }
  }

  Map<String, String> _rpcHeaders() {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    final cookie = _formatCookieHeader(session?.cookies ?? const {});
    if (cookie.isNotEmpty) {
      headers[_cookieHeader] = cookie;
    }
    return headers;
  }

  Map<String, String> _restHeaders() {
    final headers = <String, String>{'Accept': 'application/json'};
    final cookie = _formatCookieHeader(session?.cookies ?? const {});
    if (cookie.isNotEmpty) {
      headers[_cookieHeader] = cookie;
    }
    final jwt = session?.jwtToken;
    if (jwt != null && jwt.isNotEmpty) {
      headers['Authorization'] = 'Bearer $jwt';
    }
    return headers;
  }
}

Map<String, String> _parseSetCookies(String? header) {
  if (header == null || header.trim().isEmpty) return {};
  final cookies = <String, String>{};
  // Split multiple Set-Cookie headers joined by comma without splitting Expires dates.
  final parts = header.split(RegExp(r',(?=\s*[^;=,\s]+=)'));
  for (final rawCookie in parts) {
    final firstSegment = rawCookie.split(';').first.trim();
    final eqIndex = firstSegment.indexOf('=');
    if (eqIndex <= 0) continue;
    final name = firstSegment.substring(0, eqIndex).trim();
    var value = firstSegment.substring(eqIndex + 1).trim();
    if (value.startsWith('"') && value.endsWith('"') && value.length >= 2) {
      value = value.substring(1, value.length - 1);
    }
    if (name.isNotEmpty) {
      cookies[name] = value;
    }
  }
  return cookies;
}

String _formatCookieHeader(Map<String, String> cookies) {
  if (cookies.isEmpty) return '';
  return cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
}

Map<String, dynamic> _decodeJsonMap(String body) {
  final decoded = jsonDecode(body);
  if (decoded is Map) {
    return Map<String, dynamic>.from(decoded);
  }
  return const <String, dynamic>{};
}

List<Map<String, dynamic>> _extractList(Object? decoded, List<String> keys) {
  Object? candidate = decoded;
  if (candidate is Map && candidate['data'] != null) {
    candidate = candidate['data'];
  }
  if (candidate is List) {
    return candidate
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }
  if (candidate is Map) {
    for (final key in keys) {
      final list = candidate[key];
      if (list is List) {
        return list
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(growable: false);
      }
    }
  }
  return const [];
}

Map<int, String> _extractLessonSubjectMap(Object? decoded) {
  Object? candidate = decoded;
  if (candidate is Map && candidate['data'] != null) {
    candidate = candidate['data'];
  }
  if (candidate is! Map || candidate['lessons'] is! List) {
    return const {};
  }
  final result = <int, String>{};
  for (final entry in (candidate['lessons'] as List).whereType<Map>()) {
    final id = _toInt(entry['id']);
    final subject = entry['subject']?.toString() ?? '';
    if (id != 0 && subject.isNotEmpty) {
      result[id] = subject;
    }
  }
  return result;
}

/// Homework id → teacher name from the `records`/`teachers` lists of the
/// homework endpoint.
Map<int, String> _extractHomeworkTeachers(Object? decoded) {
  Object? data = decoded;
  if (data is Map && data['data'] != null) data = data['data'];
  if (data is! Map || data['records'] is! List || data['teachers'] is! List) return const {};
  final names = <int, String>{
    for (final t in (data['teachers'] as List).whereType<Map>())
      _toInt(t['id']): (t['name'] ?? t['longName'] ?? '').toString(),
  };
  final result = <int, String>{};
  for (final r in (data['records'] as List).whereType<Map>()) {
    final name = names[_toInt(r['teacherId'])];
    final hw = _toInt(r['homeworkId']);
    if (name != null && name.isNotEmpty && hw != 0) result[hw] = name;
  }
  return result;
}

int _toInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

/// Wraps an [http.Client] with a per-request timeout and maps transport
/// failures to [UntisNetworkException].
class _TimeoutClient {
  _TimeoutClient(this._inner, this._timeout);

  final http.Client _inner;
  final Duration Function() _timeout;

  Future<http.Response> get(Uri url, {Map<String, String>? headers}) =>
      _guard(url, () => _inner.get(url, headers: headers));

  Future<http.Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
  }) =>
      _guard(url, () => _inner.post(url, headers: headers, body: body));

  void close() => _inner.close();

  Future<http.Response> _guard(
    Uri url,
    Future<http.Response> Function() send,
  ) async {
    try {
      return await send().timeout(_timeout());
    } on TimeoutException {
      throw UntisNetworkException('Timeout after ${_timeout().inSeconds}s (${url.host})');
    } on http.ClientException catch (e) {
      throw UntisNetworkException(e.message);
    }
  }
}
