DateTime parseUntisDate(int yyyymmdd) {
  final year = yyyymmdd ~/ 10000;
  final month = (yyyymmdd % 10000) ~/ 100;
  final day = yyyymmdd % 100;
  return DateTime(year, month, day);
}

int formatUntisDate(DateTime date) {
  return date.year * 10000 + date.month * 100 + date.day;
}

int parseUntisTime(int hhmm) {
  final hours = hhmm ~/ 100;
  final minutes = hhmm % 100;
  return hours * 60 + minutes;
}

String formatUntisTime(int hhmm) {
  final hours = (hhmm ~/ 100).toString().padLeft(2, '0');
  final minutes = (hhmm % 100).toString().padLeft(2, '0');
  return '$hours:$minutes';
}

int _asInt(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

String _asString(Object? value, [String fallback = '']) {
  if (value == null) return fallback;
  return value.toString();
}

String? _asNullableString(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

bool _asBool(Object? value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  return fallback;
}

DateTime? _parseDateTime(Object? value) {
  if (value == null) return null;
  if (value is int && value > 10000000) return parseUntisDate(value);
  return DateTime.tryParse(value.toString());
}

List<UntisEntity> _entityList(Object? value, {int defaultType = 0}) {
  if (value is! List) return const [];
  return value
      .whereType<Map>()
      .map(
        (item) => UntisEntity.fromJson(
          Map<String, dynamic>.from(item),
          defaultType: defaultType,
        ),
      )
      .toList(growable: false);
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return value
      .map((item) {
        if (item is Map) {
          return _asString(item['name'] ?? item['longname'] ?? item['longName']);
        }
        return _asString(item);
      })
      .where((s) => s.isNotEmpty)
      .toList(growable: false);
}

class UntisSession {
  const UntisSession({
    required this.server,
    required this.school,
    required this.username,
    required this.sessionId,
    required this.personId,
    required this.personType,
    this.klasseId = 0,
    this.jwtToken,
    this.cookies = const {},
  });

  final String server;
  final String school;
  final String username;
  final String sessionId;
  final int personId;
  final int personType;
  final int klasseId;
  final String? jwtToken;
  final Map<String, String> cookies;

  factory UntisSession.fromJson(Map<String, dynamic> json) {
    final rawCookies = json['cookies'];
    final cookies = <String, String>{};
    if (rawCookies is Map) {
      for (final entry in rawCookies.entries) {
        cookies[entry.key.toString()] = _asString(entry.value);
      }
    }
    return UntisSession(
      server: _asString(json['server']),
      school: _asString(json['school']),
      username: _asString(json['username']),
      sessionId: _asString(json['sessionId']),
      personId: _asInt(json['personId']),
      personType: _asInt(json['personType']),
      klasseId: _asInt(json['klasseId']),
      jwtToken: _asNullableString(json['jwtToken']),
      cookies: cookies,
    );
  }

  Map<String, dynamic> toJson() => {
        'server': server,
        'school': school,
        'username': username,
        'sessionId': sessionId,
        'personId': personId,
        'personType': personType,
        'klasseId': klasseId,
        'jwtToken': jwtToken,
        'cookies': cookies,
      };
}

class SavedCredentials {
  const SavedCredentials({
    required this.server,
    required this.school,
    required this.username,
    required this.password,
    this.corsProxyUrl = '',
  });

  final String server;
  final String school;
  final String username;
  final String password;
  final String corsProxyUrl;

  factory SavedCredentials.fromJson(Map<String, dynamic> json) {
    return SavedCredentials(
      server: _asString(json['server']),
      school: _asString(json['school']),
      username: _asString(json['username']),
      password: _asString(json['password']),
      corsProxyUrl: _asString(json['corsProxyUrl']),
    );
  }

  Map<String, dynamic> toJson() => {
        'server': server,
        'school': school,
        'username': username,
        'password': password,
        'corsProxyUrl': corsProxyUrl,
      };
}

/// WebUntis entity reference (`type`: 1=klasse, 2=teacher, 3=subject, 4=room, 5=student).
class UntisEntity {
  const UntisEntity({
    required this.id,
    required this.name,
    this.longName = '',
    this.type = 0,
  });

  final int id;
  final String name;
  final String longName;
  final int type;

  factory UntisEntity.fromJson(Map<String, dynamic> json, {int defaultType = 0}) {
    return UntisEntity(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      longName: _asString(json['longName'] ?? json['longname']),
      type: _asInt(json['type'], defaultType),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'longName': longName,
        'type': type,
      };
}

class TimegridSlot {
  const TimegridSlot({
    required this.name,
    required this.startTime,
    required this.endTime,
  });

  final String name;
  final int startTime;
  final int endTime;

  factory TimegridSlot.fromJson(Map<String, dynamic> json) {
    return TimegridSlot(
      name: _asString(json['name']),
      startTime: _asInt(json['startTime']),
      endTime: _asInt(json['endTime']),
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'startTime': startTime,
        'endTime': endTime,
      };
}

class MasterData {
  const MasterData({
    this.teachers = const [],
    this.klassen = const [],
    this.rooms = const [],
    this.subjects = const [],
    this.timegrid = const [],
  });

  final List<UntisEntity> teachers;
  final List<UntisEntity> klassen;
  final List<UntisEntity> rooms;
  final List<UntisEntity> subjects;
  final List<TimegridSlot> timegrid;

  factory MasterData.fromJson(Map<String, dynamic> json) {
    final rawGrid = json['timegrid'];
    final timegrid = <TimegridSlot>[];
    if (rawGrid is List) {
      for (final item in rawGrid) {
        if (item is Map) {
          timegrid.add(TimegridSlot.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return MasterData(
      teachers: _entityList(json['teachers'], defaultType: 2),
      klassen: _entityList(json['klassen'], defaultType: 1),
      rooms: _entityList(json['rooms'], defaultType: 4),
      subjects: _entityList(json['subjects'], defaultType: 3),
      timegrid: timegrid,
    );
  }

  Map<String, dynamic> toJson() => {
        'teachers': teachers.map((e) => e.toJson()).toList(growable: false),
        'klassen': klassen.map((e) => e.toJson()).toList(growable: false),
        'rooms': rooms.map((e) => e.toJson()).toList(growable: false),
        'subjects': subjects.map((e) => e.toJson()).toList(growable: false),
        'timegrid': timegrid.map((e) => e.toJson()).toList(growable: false),
      };
}

class UntisLesson {
  const UntisLesson({
    required this.id,
    required this.date,
    required this.startTime,
    required this.endTime,
    this.subjects = const [],
    this.teachers = const [],
    this.rooms = const [],
    this.classes = const [],
    this.code,
    this.substText,
    this.lessonText,
    this.info,
    this.lstype,
  });

  final int id;
  final int date;
  final int startTime;
  final int endTime;
  final List<UntisEntity> subjects;
  final List<UntisEntity> teachers;
  final List<UntisEntity> rooms;
  final List<UntisEntity> classes;
  final String? code;
  final String? substText;
  final String? lessonText;
  final String? info;
  final String? lstype;

  bool get isCancelled => code == 'cancelled';
  bool get isIrregular => code == 'irregular';
  bool get isExam => lstype == 'exam';

  factory UntisLesson.fromJson(Map<String, dynamic> json) {
    return UntisLesson(
      id: _asInt(json['id']),
      date: _asInt(json['date']),
      startTime: _asInt(json['startTime']),
      endTime: _asInt(json['endTime']),
      subjects: _entityList(json['su'] ?? json['subjects'], defaultType: 3),
      teachers: _entityList(json['te'] ?? json['teachers'], defaultType: 2),
      rooms: _entityList(json['ro'] ?? json['rooms'], defaultType: 4),
      classes: _entityList(json['kl'] ?? json['classes'], defaultType: 1),
      code: _asNullableString(json['code']),
      substText: _asNullableString(json['substText']),
      lessonText: _asNullableString(json['lessonText'] ?? json['lstext']),
      info: _asNullableString(json['info']),
      lstype: _asNullableString(json['lstype']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'startTime': startTime,
        'endTime': endTime,
        'subjects': subjects.map((e) => e.toJson()).toList(growable: false),
        'teachers': teachers.map((e) => e.toJson()).toList(growable: false),
        'rooms': rooms.map((e) => e.toJson()).toList(growable: false),
        'classes': classes.map((e) => e.toJson()).toList(growable: false),
        'code': code,
        'substText': substText,
        'lessonText': lessonText,
        'info': info,
        'lstype': lstype,
      };
}

class UntisAbsence {
  const UntisAbsence({
    required this.id,
    required this.startDate,
    required this.endDate,
    required this.startTime,
    required this.endTime,
    this.reason = '',
    this.text = '',
    this.isExcused = false,
    this.excuseStatus = '',
    this.deadline,
  });

  final int id;
  final int startDate;
  final int endDate;
  final int startTime;
  final int endTime;
  final String reason;
  final String text;
  final bool isExcused;
  final String excuseStatus;
  final DateTime? deadline;

  factory UntisAbsence.fromJson(Map<String, dynamic> json) {
    final rawStatus = json['excuseStatus'];
    final status = rawStatus is Map
        ? _asString(rawStatus['name'] ?? rawStatus['longname'])
        : _asString(rawStatus);
    return UntisAbsence(
      id: _asInt(json['id']),
      startDate: _asInt(json['startDate']),
      endDate: _asInt(json['endDate']),
      startTime: _asInt(json['startTime']),
      endTime: _asInt(json['endTime']),
      reason: _asString(json['reason'] ?? json['reasonName']),
      text: _asString(json['text']),
      isExcused: _asBool(json['isExcused'] ?? json['excused']),
      excuseStatus: status,
      deadline: _parseDateTime(json['deadline']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'startDate': startDate,
        'endDate': endDate,
        'startTime': startTime,
        'endTime': endTime,
        'reason': reason,
        'text': text,
        'isExcused': isExcused,
        'excuseStatus': excuseStatus,
        'deadline': deadline?.toIso8601String(),
      };
}

class UntisExam {
  const UntisExam({
    required this.id,
    required this.name,
    this.examType = '',
    required this.date,
    required this.startTime,
    required this.endTime,
    this.subject = '',
    this.teachers = const [],
    this.rooms = const [],
    this.text = '',
  });

  final int id;
  final String name;
  final String examType;
  final int date;
  final int startTime;
  final int endTime;
  final String subject;
  final List<String> teachers;
  final List<String> rooms;
  final String text;

  factory UntisExam.fromJson(Map<String, dynamic> json) {
    final rawSubject = json['subject'];
    final subject = rawSubject is Map
        ? _asString(rawSubject['name'] ?? rawSubject['longName'])
        : _asString(rawSubject);
    return UntisExam(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      examType: _asString(json['examType']),
      date: _asInt(json['date'] ?? json['examDate']),
      startTime: _asInt(json['startTime']),
      endTime: _asInt(json['endTime']),
      subject: subject,
      teachers: _stringList(json['teachers']),
      rooms: _stringList(json['rooms']),
      text: _asString(json['text']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'examType': examType,
        'date': date,
        'startTime': startTime,
        'endTime': endTime,
        'subject': subject,
        'teachers': teachers,
        'rooms': rooms,
        'text': text,
      };
}

class UntisHomework {
  const UntisHomework({
    required this.id,
    required this.date,
    required this.dueDate,
    this.subject = '',
    this.text = '',
    this.completed = false,
  });

  final int id;
  final int date;
  final int dueDate;
  final String subject;
  final String text;
  final bool completed;

  factory UntisHomework.fromJson(Map<String, dynamic> json) {
    return UntisHomework(
      id: _asInt(json['id']),
      date: _asInt(json['date']),
      dueDate: _asInt(json['dueDate']),
      subject: _asString(json['subject']),
      text: _asString(json['text']),
      completed: _asBool(json['completed']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'dueDate': dueDate,
        'subject': subject,
        'text': text,
        'completed': completed,
      };
}

class UntisClassRegEvent {
  const UntisClassRegEvent({
    required this.id,
    required this.date,
    this.subject = '',
    this.category = '',
    this.text = '',
  });

  final int id;
  final int date;
  final String subject;
  final String category;
  final String text;

  factory UntisClassRegEvent.fromJson(Map<String, dynamic> json) {
    final rawCategory = json['category'];
    final category = rawCategory is Map
        ? _asString(rawCategory['name'] ?? rawCategory['label'])
        : _asString(rawCategory);
    return UntisClassRegEvent(
      id: _asInt(json['id']),
      date: _asInt(json['date']),
      subject: _asString(json['subject']),
      category: category,
      text: _asString(json['text']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'subject': subject,
        'category': category,
        'text': text,
      };
}

class UntisMessage {
  const UntisMessage({
    required this.id,
    this.subject = '',
    this.sender = '',
    this.sentDateTime,
    this.body = '',
    this.isRead = false,
  });

  final int id;
  final String subject;
  final String sender;
  final DateTime? sentDateTime;
  final String body;
  final bool isRead;

  factory UntisMessage.fromJson(Map<String, dynamic> json) {
    final rawSender = json['sender'];
    final sender = rawSender is Map
        ? _asString(rawSender['displayName'] ?? rawSender['name'])
        : _asString(rawSender);
    return UntisMessage(
      id: _asInt(json['id']),
      subject: _asString(json['subject']),
      sender: sender,
      sentDateTime: _parseDateTime(json['sentDateTime']),
      body: _asString(json['body'] ?? json['contentPreview']),
      isRead: _asBool(json['isRead']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject': subject,
        'sender': sender,
        'sentDateTime': sentDateTime?.toIso8601String(),
        'body': body,
        'isRead': isRead,
      };
}

class UserSettings {
  const UserSettings({
    this.themeMode = 'system',
    this.excuseDeadlineDays = 7,
    this.classTeacherName = '',
    this.studentFullName = '',
    this.isSelfAuthorized = false,
    this.backgroundSyncEnabled = true,
    this.syncIntervalMinutes = 30,
    this.corsProxyUrl = '',
  });

  final String themeMode;
  final int excuseDeadlineDays;
  final String classTeacherName;
  final String studentFullName;
  final bool isSelfAuthorized;
  final bool backgroundSyncEnabled;
  final int syncIntervalMinutes;
  final String corsProxyUrl;

  factory UserSettings.fromJson(Map<String, dynamic> json) {
    final mode = _asString(json['themeMode'], 'system');
    return UserSettings(
      themeMode: (mode == 'light' || mode == 'dark' || mode == 'system')
          ? mode
          : 'system',
      excuseDeadlineDays: _asInt(json['excuseDeadlineDays'], 7),
      classTeacherName: _asString(json['classTeacherName']),
      studentFullName: _asString(json['studentFullName']),
      isSelfAuthorized: _asBool(json['isSelfAuthorized']),
      backgroundSyncEnabled: _asBool(json['backgroundSyncEnabled'], true),
      syncIntervalMinutes: _asInt(json['syncIntervalMinutes'], 30),
      corsProxyUrl: _asString(json['corsProxyUrl']),
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode,
        'excuseDeadlineDays': excuseDeadlineDays,
        'classTeacherName': classTeacherName,
        'studentFullName': studentFullName,
        'isSelfAuthorized': isSelfAuthorized,
        'backgroundSyncEnabled': backgroundSyncEnabled,
        'syncIntervalMinutes': syncIntervalMinutes,
        'corsProxyUrl': corsProxyUrl,
      };

  UserSettings copyWith({
    String? themeMode,
    int? excuseDeadlineDays,
    String? classTeacherName,
    String? studentFullName,
    bool? isSelfAuthorized,
    bool? backgroundSyncEnabled,
    int? syncIntervalMinutes,
    String? corsProxyUrl,
  }) {
    return UserSettings(
      themeMode: themeMode ?? this.themeMode,
      excuseDeadlineDays: excuseDeadlineDays ?? this.excuseDeadlineDays,
      classTeacherName: classTeacherName ?? this.classTeacherName,
      studentFullName: studentFullName ?? this.studentFullName,
      isSelfAuthorized: isSelfAuthorized ?? this.isSelfAuthorized,
      backgroundSyncEnabled:
          backgroundSyncEnabled ?? this.backgroundSyncEnabled,
      syncIntervalMinutes: syncIntervalMinutes ?? this.syncIntervalMinutes,
      corsProxyUrl: corsProxyUrl ?? this.corsProxyUrl,
    );
  }
}
