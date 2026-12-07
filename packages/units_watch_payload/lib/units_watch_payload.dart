/// The timetable snapshot shared between the Schulpult phone app and its watch
/// apps. See README.md for the JSON format (also decoded by the watchOS app).
library;

import 'dart:convert';

/// Lesson state as the watch shows it.
enum WatchLessonState {
  normal,
  cancelled,
  changed,
  exam,
  extra;

  static WatchLessonState parse(Object? value) =>
      WatchLessonState.values.firstWhere(
        (s) => s.name == value,
        orElse: () => WatchLessonState.normal,
      );
}

String _two(int v) => v.toString().padLeft(2, '0');

String _date(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String _dateTime(DateTime d) => '${_date(d)}T${_two(d.hour)}:${_two(d.minute)}';

DateTime? _parse(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

class WatchLesson {
  const WatchLesson({
    required this.start,
    required this.end,
    required this.subject,
    this.subjectName = '',
    this.room = '',
    this.teacher = '',
    this.state = WatchLessonState.normal,
    this.color,
    this.note = '',
  });

  final DateTime start;
  final DateTime end;

  /// Short subject name (e.g. `AM`).
  final String subject;

  /// Long subject name (e.g. `Angewandte Mathematik`), may be empty.
  final String subjectName;
  final String room;
  final String teacher;
  final WatchLessonState state;

  /// Subject color (ARGB), as on the phone.
  final int? color;

  /// Substitution text or lesson info, may be empty.
  final String note;

  bool get isCancelled => state == WatchLessonState.cancelled;

  bool isCurrentAt(DateTime now) => !start.isAfter(now) && end.isAfter(now);

  /// Progress through the lesson at [now], 0…1.
  double progressAt(DateTime now) {
    final total = end.difference(start).inSeconds;
    if (total <= 0) return 0;
    return (now.difference(start).inSeconds / total).clamp(0.0, 1.0);
  }

  Map<String, Object?> toJson() => {
    's': _dateTime(start),
    'e': _dateTime(end),
    'sub': subject,
    if (subjectName.isNotEmpty) 'name': subjectName,
    if (room.isNotEmpty) 'room': room,
    if (teacher.isNotEmpty) 'teacher': teacher,
    'st': state.name,
    if (color != null) 'c': color,
    if (note.isNotEmpty) 'note': note,
  };

  static WatchLesson? fromJson(Object? json) {
    if (json is! Map) return null;
    final start = _parse(json['s']);
    final end = _parse(json['e']);
    if (start == null || end == null) return null;
    return WatchLesson(
      start: start,
      end: end,
      subject: json['sub']?.toString() ?? '',
      subjectName: json['name']?.toString() ?? '',
      room: json['room']?.toString() ?? '',
      teacher: json['teacher']?.toString() ?? '',
      state: WatchLessonState.parse(json['st']),
      color: (json['c'] as num?)?.toInt(),
      note: json['note']?.toString() ?? '',
    );
  }
}

class WatchDay {
  const WatchDay({required this.date, required this.lessons});

  final DateTime date;
  final List<WatchLesson> lessons;

  bool get allCancelled => lessons.every((l) => l.isCancelled);

  Map<String, Object?> toJson() => {
    'date': _date(date),
    'lessons': [for (final l in lessons) l.toJson()],
  };

  static WatchDay? fromJson(Object? json) {
    if (json is! Map) return null;
    final date = _parse(json['date']);
    if (date == null) return null;
    final lessons = [
      for (final raw in (json['lessons'] as List? ?? const []))
        ?WatchLesson.fromJson(raw),
    ]..sort((a, b) => a.start.compareTo(b.start));
    return WatchDay(date: _day(date), lessons: lessons);
  }
}

class WatchAbsence {
  const WatchAbsence({required this.hours, required this.limit});

  /// Unexcused hours this school year.
  final int hours;

  /// The warning limit (default 32).
  final int limit;

  /// 0 = fine, 1 = attention (≥ 50 %), 2 = warning (≥ 75 %), 3 = limit reached.
  int get level {
    if (limit <= 0) return 0;
    final ratio = hours / limit;
    if (ratio >= 1) return 3;
    if (ratio >= .75) return 2;
    if (ratio >= .5) return 1;
    return 0;
  }

  Map<String, Object?> toJson() => {'h': hours, 'max': limit};

  static WatchAbsence? fromJson(Object? json) {
    if (json is! Map) return null;
    return WatchAbsence(
      hours: (json['h'] as num?)?.toInt() ?? 0,
      limit: (json['max'] as num?)?.toInt() ?? 32,
    );
  }
}

class WatchExam {
  const WatchExam({required this.date, required this.subject, this.title = ''});

  final DateTime date;
  final String subject;
  final String title;

  Map<String, Object?> toJson() => {
    'date': _date(date),
    'sub': subject,
    if (title.isNotEmpty) 'title': title,
  };

  static WatchExam? fromJson(Object? json) {
    if (json is! Map) return null;
    final date = _parse(json['date']);
    if (date == null) return null;
    return WatchExam(
      date: _day(date),
      subject: json['sub']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
    );
  }
}

/// What the watch shows at a given moment.
class WatchNow {
  const WatchNow({this.current, this.next, this.day});

  /// Lesson running right now (not cancelled).
  final WatchLesson? current;

  /// Next lesson that is not cancelled, today or on a later day.
  final WatchLesson? next;

  /// The day the screen should list: today while lessons are left,
  /// otherwise the next school day.
  final WatchDay? day;
}

class WatchPayload {
  const WatchPayload({
    required this.generatedAt,
    this.language = 'en',
    this.profile = '',
    this.days = const [],
    this.absence,
    this.nextExam,
    this.nextDeadline,
  });

  /// Format version (the `v` field).
  static const version = 1;

  /// Key in the application context.
  static const contextKey = 'units';

  final DateTime generatedAt;

  /// `de` or `en`: the phone app's language.
  final String language;

  /// School and class, for the header.
  final String profile;

  /// Today and the next school days, sorted, each with lessons.
  final List<WatchDay> days;
  final WatchAbsence? absence;
  final WatchExam? nextExam;

  /// Next open Eduvidual deadline (`subject` = course, `title` = assignment).
  final WatchExam? nextDeadline;

  Map<String, Object?> toJson() => {
    'v': version,
    'at': _dateTime(generatedAt),
    'lang': language,
    if (profile.isNotEmpty) 'profile': profile,
    'days': [for (final d in days) d.toJson()],
    if (absence != null) 'abs': absence!.toJson(),
    if (nextExam != null) 'exam': nextExam!.toJson(),
    if (nextDeadline != null) 'due': nextDeadline!.toJson(),
  };

  String encode() => jsonEncode(toJson());

  /// The map handed to `updateApplicationContext`.
  Map<String, Object> toContext() => {contextKey: encode(), 'v': version};

  static WatchPayload? fromJson(Object? json) {
    if (json is! Map) return null;
    final v = (json['v'] as num?)?.toInt() ?? 0;
    if (v < 1 || v > version) return null;
    final days = [
      for (final raw in (json['days'] as List? ?? const []))
        ?WatchDay.fromJson(raw),
    ]..sort((a, b) => a.date.compareTo(b.date));
    return WatchPayload(
      generatedAt: _parse(json['at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      language: json['lang'] == 'de' ? 'de' : 'en',
      profile: json['profile']?.toString() ?? '',
      days: days,
      absence: WatchAbsence.fromJson(json['abs']),
      nextExam: WatchExam.fromJson(json['exam']),
      nextDeadline: WatchExam.fromJson(json['due']),
    );
  }

  static WatchPayload? decode(String? text) {
    if (text == null || text.isEmpty) return null;
    try {
      return fromJson(jsonDecode(text));
    } on FormatException {
      return null;
    }
  }

  /// Reads the payload from a received application context.
  static WatchPayload? fromContext(Map<Object?, Object?> context) {
    final raw = context[contextKey];
    return raw is String ? decode(raw) : null;
  }

  /// Current/next lesson and the day to list at [now].
  WatchNow at(DateTime now) {
    final today = _day(now);
    WatchLesson? current;
    WatchLesson? next;
    WatchDay? listDay;
    for (final day in days) {
      if (day.date.isBefore(today)) continue;
      final isToday = day.date == today;
      for (final lesson in day.lessons) {
        if (lesson.isCancelled) continue;
        if (isToday && lesson.isCurrentAt(now)) {
          current ??= lesson;
        } else if (lesson.start.isAfter(now)) {
          next ??= lesson;
        }
      }
      final hasLeft = day.lessons.any(
        (l) => !l.isCancelled && l.end.isAfter(now),
      );
      if (listDay == null && (isToday ? hasLeft : !day.allCancelled)) {
        listDay = day;
      }
      if (next != null && listDay != null) break;
    }
    return WatchNow(current: current, next: next, day: listDay);
  }

  /// Days from today on (past days dropped).
  List<WatchDay> daysFrom(DateTime now) {
    final today = _day(now);
    return [
      for (final d in days)
        if (!d.date.isBefore(today)) d,
    ];
  }
}
