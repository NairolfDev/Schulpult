export 'school_profile.dart';
export 'user_settings.dart';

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
    this.otpSecret = '',
  });

  final String server;
  final String school;
  final String username;
  final String password;
  final String corsProxyUrl;

  /// App secret from the WebUntis QR code (instead of a password).
  final String otpSecret;

  bool get usesSecret => otpSecret.isNotEmpty;

  factory SavedCredentials.fromJson(Map<String, dynamic> json) {
    return SavedCredentials(
      server: _asString(json['server']),
      school: _asString(json['school']),
      username: _asString(json['username']),
      password: _asString(json['password']),
      corsProxyUrl: _asString(json['corsProxyUrl']),
      otpSecret: _asString(json['otpSecret']),
    );
  }

  Map<String, dynamic> toJson() => {
        'server': server,
        'school': school,
        'username': username,
        'password': password,
        'corsProxyUrl': corsProxyUrl,
        if (otpSecret.isNotEmpty) 'otpSecret': otpSecret,
      };
}

/// WebUntis entity reference (`type`: 1=klasse, 2=teacher, 3=subject, 4=room, 5=student).
class UntisEntity {
  const UntisEntity({
    required this.id,
    required this.name,
    this.longName = '',
    this.type = 0,
    this.orgName = '',
    this.foreColor = '',
    this.backColor = '',
  });

  final int id;
  final String name;
  final String longName;
  final int type;

  /// Original (planned) name when WebUntis reports a substitution/room change.
  final String orgName;

  /// Hex colors (without `#`) as configured in WebUntis, e.g. for subjects.
  final String foreColor;
  final String backColor;

  /// True when WebUntis reports a different originally planned entity.
  bool get isReplaced => orgName.isNotEmpty && orgName != name;

  /// Preferred human readable label.
  String get displayName => name.isNotEmpty ? name : longName;

  factory UntisEntity.fromJson(Map<String, dynamic> json, {int defaultType = 0}) {
    return UntisEntity(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      longName: _asString(json['longName'] ?? json['longname']),
      type: _asInt(json['type'], defaultType),
      orgName: _asString(json['orgName'] ?? json['orgname']),
      foreColor: _asString(json['foreColor']),
      backColor: _asString(json['backColor']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'longName': longName,
        'type': type,
        if (orgName.isNotEmpty) 'orgName': orgName,
        if (foreColor.isNotEmpty) 'foreColor': foreColor,
        if (backColor.isNotEmpty) 'backColor': backColor,
      };
}

/// The school year as reported by WebUntis (`getCurrentSchoolyear`).
class SchoolYear {
  const SchoolYear({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
  });

  final int id;
  final String name;

  /// `yyyymmdd`
  final int startDate;

  /// `yyyymmdd`
  final int endDate;

  DateTime get start => parseUntisDate(startDate);
  DateTime get end => parseUntisDate(endDate);

  /// Fallback when WebUntis reports no school year: a deliberately wide
  /// window (1 September .. 15 July) so no absence of the year is missed.
  factory SchoolYear.fallbackFor(DateTime now) {
    final startYear = now.month >= 9 ? now.year : now.year - 1;
    return SchoolYear(
      id: 0,
      name: '$startYear/${startYear + 1}',
      startDate: startYear * 10000 + 901,
      endDate: (startYear + 1) * 10000 + 715,
    );
  }

  factory SchoolYear.fromJson(Map<String, dynamic> json) {
    int parseDate(Object? raw) {
      if (raw is int) return raw;
      if (raw is String) {
        final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
        if (digits.length >= 8) return int.parse(digits.substring(0, 8));
      }
      return 0;
    }

    final range = json['dateRange'];
    return SchoolYear(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      startDate: parseDate(json['startDate'] ?? (range is Map ? range['start'] : null)),
      endDate: parseDate(json['endDate'] ?? (range is Map ? range['end'] : null)),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'startDate': startDate,
        'endDate': endDate,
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
    this.lessonNumber = 0,
    this.studentGroup,
    this.activityType,
    this.partIds = const [],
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

  /// WebUntis lesson number (`lsnumber`), shared by all periods of one lesson.
  final int lessonNumber;

  /// Student group (`sg`), e.g. `4AHIF_POS_1`.
  final String? studentGroup;

  /// Activity type, e.g. `Unterricht`.
  final String? activityType;

  /// Period ids merged into this block (empty or single = not merged).
  final List<int> partIds;

  bool get isCancelled => code == 'cancelled';
  bool get isIrregular => code == 'irregular';

  /// JSON-RPC reports `ex`, some REST views `exam`.
  bool get isExam => lstype == 'ex' || lstype == 'exam';

  /// Office hour / standby / break supervision etc.
  bool get isSpecialType =>
      lstype == 'oh' || lstype == 'sb' || lstype == 'bs';

  bool get isRoomChanged => rooms.any((r) => r.isReplaced);
  bool get isTeacherSubstituted => teachers.any((t) => t.isReplaced);

  /// Number of periods in this (possibly merged) block.
  int get periodCount => partIds.length > 1 ? partIds.length : 1;
  bool get isMerged => partIds.length > 1;

  int get startMinutes => parseUntisTime(startTime);
  int get endMinutes => parseUntisTime(endTime);
  int get durationMinutes => endMinutes - startMinutes;
  DateTime get day => parseUntisDate(date);

  DateTime get startDateTime {
    final d = day;
    return DateTime(d.year, d.month, d.day, startTime ~/ 100, startTime % 100);
  }

  DateTime get endDateTime {
    final d = day;
    return DateTime(d.year, d.month, d.day, endTime ~/ 100, endTime % 100);
  }

  /// Short subject label, falling back to the lesson text.
  String get subjectLabel {
    final names = subjects
        .map((s) => s.displayName)
        .where((s) => s.isNotEmpty)
        .join('/');
    if (names.isNotEmpty) return names;
    return lessonText?.trim() ?? '';
  }

  /// Key used for subject colors and grade matching.
  String get subjectKey =>
      subjects.isNotEmpty ? subjects.first.displayName.toUpperCase() : '';

  UntisLesson copyWith({
    int? endTime,
    int? startTime,
    String? lstype,
    List<int>? partIds,
  }) {
    return UntisLesson(
      id: id,
      date: date,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      subjects: subjects,
      teachers: teachers,
      rooms: rooms,
      classes: classes,
      code: code,
      substText: substText,
      lessonText: lessonText,
      info: info,
      lstype: lstype ?? this.lstype,
      lessonNumber: lessonNumber,
      studentGroup: studentGroup,
      activityType: activityType,
      partIds: partIds ?? this.partIds,
    );
  }

  factory UntisLesson.fromJson(Map<String, dynamic> json) {
    final rawParts = json['partIds'];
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
      lessonNumber: _asInt(json['lsnumber'] ?? json['lessonNumber']),
      studentGroup: _asNullableString(json['sg'] ?? json['studentGroup']),
      activityType: _asNullableString(json['activityType']),
      partIds: rawParts is List
          ? rawParts.map((e) => _asInt(e)).toList(growable: false)
          : const [],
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
        if (lessonNumber != 0) 'lessonNumber': lessonNumber,
        if (studentGroup != null) 'studentGroup': studentGroup,
        if (activityType != null) 'activityType': activityType,
        if (partIds.isNotEmpty) 'partIds': partIds,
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
    this.grade = '',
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

  /// Grade entered by the teacher (`exams?withGrades=true`), empty if none.
  final String grade;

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
      grade: _examGrade(json['grade']),
    );
  }

  static String _examGrade(Object? raw) {
    if (raw is Map) return _asString(raw['mark'] is Map ? raw['mark']['name'] : raw['name'] ?? raw['markDisplayValue']).trim();
    return _asString(raw).trim();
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
        if (grade.isNotEmpty) 'grade': grade,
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
    this.remark = '',
    this.teacher = '',
    this.attachments = const [],
  });

  final int id;
  final int date;
  final int dueDate;
  final String subject;
  final String text;
  final bool completed;
  final String remark;
  final String teacher;
  final List<UntisAttachment> attachments;

  factory UntisHomework.fromJson(Map<String, dynamic> json) {
    return UntisHomework(
      id: _asInt(json['id']),
      date: _asInt(json['date']),
      dueDate: _asInt(json['dueDate']),
      subject: _asString(json['subject']),
      text: _asString(json['text']),
      completed: _asBool(json['completed']),
      remark: _asString(json['remark']),
      teacher: _asString(json['teacher']),
      attachments: UntisAttachment.listFrom(json['attachments']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'date': date,
        'dueDate': dueDate,
        'subject': subject,
        'text': text,
        'completed': completed,
        if (remark.isNotEmpty) 'remark': remark,
        if (teacher.isNotEmpty) 'teacher': teacher,
        if (attachments.isNotEmpty) 'attachments': attachments.map((a) => a.toJson()).toList(),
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

/// A file attached to a message, homework or lesson (all fields optional).
class UntisAttachment {
  const UntisAttachment({this.id = 0, this.name = '', this.url = ''});

  final int id;
  final String name;

  /// Absolute download URL, empty when WebUntis does not send one.
  final String url;

  factory UntisAttachment.fromJson(Map<String, dynamic> json) => UntisAttachment(
        id: _asInt(json['id']),
        name: _asString(json['name'] ?? json['fileName'] ?? json['displayName']),
        url: _asString(json['src'] ?? json['url'] ?? json['downloadUrl'] ?? json['link']),
      );

  static List<UntisAttachment> listFrom(Object? raw) => raw is List
      ? raw
          .whereType<Map>()
          .map((e) => UntisAttachment.fromJson(Map<String, dynamic>.from(e)))
          .where((a) => a.name.isNotEmpty || a.url.isNotEmpty)
          .toList(growable: false)
      : const [];

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'url': url};
}

class UntisMessage {
  const UntisMessage({
    required this.id,
    this.subject = '',
    this.sender = '',
    this.sentDateTime,
    this.body = '',
    this.isRead = false,
    this.fullLoaded = false,
    this.hasAttachments = false,
    this.attachments = const [],
  });

  final int id;
  final String subject;
  final String sender;
  final DateTime? sentDateTime;

  /// Full content once [fullLoaded], otherwise the list preview. May be HTML.
  final String body;
  final bool isRead;
  final bool fullLoaded;
  final bool hasAttachments;
  final List<UntisAttachment> attachments;

  factory UntisMessage.fromJson(Map<String, dynamic> json) {
    final rawSender = json['sender'];
    final sender = rawSender is Map
        ? _asString(rawSender['displayName'] ?? rawSender['name'])
        : _asString(rawSender);
    final attachments = UntisAttachment.listFrom(
      json['attachments'] ?? json['storageAttachments'],
    );
    final content = json['content'] ?? json['body'];
    return UntisMessage(
      id: _asInt(json['id']),
      subject: _asString(json['subject']),
      sender: sender,
      sentDateTime: _parseDateTime(json['sentDateTime']),
      body: _asString(content ?? json['contentPreview']),
      // The v1 API calls it isMessageRead; older payloads and our cache isRead.
      isRead: _asBool(json['isMessageRead'] ?? json['isRead']),
      fullLoaded: _asBool(json['fullLoaded'], content != null && json['contentPreview'] == null),
      hasAttachments: _asBool(json['hasAttachments'], attachments.isNotEmpty),
      attachments: attachments,
    );
  }

  UntisMessage copyWith({
    String? body,
    bool? isRead,
    bool? fullLoaded,
    List<UntisAttachment>? attachments,
  }) =>
      UntisMessage(
        id: id,
        subject: subject,
        sender: sender,
        sentDateTime: sentDateTime,
        body: body ?? this.body,
        isRead: isRead ?? this.isRead,
        fullLoaded: fullLoaded ?? this.fullLoaded,
        hasAttachments: hasAttachments || (attachments ?? this.attachments).isNotEmpty,
        attachments: attachments ?? this.attachments,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject': subject,
        'sender': sender,
        'sentDateTime': sentDateTime?.toIso8601String(),
        'body': body,
        'isRead': isRead,
        'fullLoaded': fullLoaded,
        'hasAttachments': hasAttachments,
        if (attachments.isNotEmpty)
          'attachments': attachments.map((a) => a.toJson()).toList(),
      };
}


/// A grade released in WebUntis (structure is undocumented; parsed defensively).
class UntisGrade {
  const UntisGrade({
    required this.subject,
    required this.date,
    required this.grade,
    this.text = '',
    this.examType = '',
  });

  final String subject;

  /// `yyyymmdd`
  final int date;

  /// Austrian grade 1..5 (may contain decimals for +/- marks).
  final double grade;
  final String text;
  final String examType;

  /// Parses a displayed mark such as "2", "2,5", "2+" or "3-" (1..5).
  static double? parseMark(String raw) {
    final text = raw.trim();
    final number = double.tryParse(
      text.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), ''),
    );
    if (number == null || number < 1 || number > 5) return null;
    if (text.endsWith('+')) return (number - 0.25).clamp(1, 5).toDouble();
    if (text.endsWith('-') || text.endsWith('–')) return (number + 0.25).clamp(1, 5).toDouble();
    return number;
  }

  /// The grade of [exam] as a WebUntis grade, or null without a usable mark.
  static UntisGrade? fromExam(UntisExam exam) {
    final value = parseMark(exam.grade);
    if (value == null || exam.subject.isEmpty) return null;
    return UntisGrade(
      subject: exam.subject.toUpperCase(),
      date: exam.date,
      grade: value,
      text: exam.name,
      examType: exam.examType,
    );
  }

  /// Walks any JSON structure and collects objects that look like grades
  /// (`mark` + `date`), inheriting the subject from enclosing `lesson` objects.
  static List<UntisGrade> collect(Object? json) {
    final result = <UntisGrade>[];

    String subjectOf(Object? raw) {
      if (raw is String) return raw.split(',').first.trim();
      if (raw is Map) {
        return (raw['name'] ?? raw['shortName'] ?? raw['subjects'] ?? '')
            .toString()
            .split(',')
            .first
            .trim();
      }
      if (raw is List && raw.isNotEmpty) return subjectOf(raw.first);
      return '';
    }

    double? markValue(Object? mark) {
      if (mark is num) return mark.toDouble();
      if (mark is String) {
        return double.tryParse(mark.replaceAll(',', '.').replaceAll(RegExp(r'[^0-9.]'), ''));
      }
      if (mark is Map) {
        final display = mark['markDisplayValue'];
        if (display is num && display > 0) return display.toDouble();
        final name = mark['name']?.toString() ?? '';
        final fromName = double.tryParse(name.replaceAll(',', '.'));
        if (fromName != null) return fromName;
        final value = mark['markValue'];
        if (value is num && value > 0) return value > 10 ? value / 100 : value.toDouble();
      }
      return null;
    }

    void walk(Object? node, String inheritedSubject) {
      if (node is List) {
        for (final item in node) {
          walk(item, inheritedSubject);
        }
        return;
      }
      if (node is! Map) return;
      var subject = inheritedSubject;
      final lesson = node['lesson'];
      if (lesson is Map) {
        final s = subjectOf(lesson['subjects'] ?? lesson['subject']);
        if (s.isNotEmpty) subject = s;
      }
      final ownSubject = subjectOf(node['subject']);
      if (ownSubject.isNotEmpty) subject = ownSubject;

      if (node.containsKey('mark') && node['date'] != null) {
        final value = markValue(node['mark']);
        final rawDate = node['date'];
        final date = rawDate is int
            ? rawDate
            : int.tryParse(rawDate.toString().replaceAll('-', '').padRight(8, '0').substring(0, 8)) ?? 0;
        if (value != null && value >= 1 && value <= 5 && subject.isNotEmpty) {
          final examType = node['examType'];
          result.add(UntisGrade(
            subject: subject.toUpperCase(),
            date: date,
            grade: value,
            text: node['text']?.toString() ?? '',
            examType: examType is Map
                ? (examType['longname'] ?? examType['name'] ?? '').toString()
                : examType?.toString() ?? '',
          ));
        }
      }
      for (final value in node.values) {
        if (value is Map || value is List) walk(value, subject);
      }
    }

    walk(json, '');
    return result;
  }
}
