import '../models/untis_models.dart';

/// Builds iCalendar (RFC 5545) files from lessons and exams.
class IcsExportService {
  const IcsExportService._();

  /// Creates a VCALENDAR. Times are written as floating local times with the
  /// `Europe/Vienna` TZID, which calendar apps resolve to the school's zone.
  static String build({
    required List<UntisLesson> lessons,
    List<UntisExam> exams = const [],
    bool skipCancelled = true,
    String calendarName = 'Schulpult',
    String timeZone = 'Europe/Vienna',
    Map<String, String> subjectLongNames = const {},
    DateTime? stamp,
  }) {
    final now = (stamp ?? DateTime.now()).toUtc();
    final buffer = StringBuffer()
      ..writeln('BEGIN:VCALENDAR')
      ..writeln('VERSION:2.0')
      ..writeln('PRODID:-//Schulpult//Timetable//DE')
      ..writeln('CALSCALE:GREGORIAN')
      ..writeln('METHOD:PUBLISH')
      ..writeln(_fold('X-WR-CALNAME:${_escape(calendarName)}'))
      ..writeln('X-WR-TIMEZONE:$timeZone');

    for (final lesson in lessons) {
      if (skipCancelled && lesson.isCancelled) continue;
      final subject = lesson.subjectLabel;
      final longName = lesson.subjects.isNotEmpty &&
              lesson.subjects.first.longName.isNotEmpty
          ? lesson.subjects.first.longName
          : (subjectLongNames[lesson.subjectKey] ?? '');
      final rooms = lesson.rooms.map((r) => r.displayName).join(', ');
      final teachers = lesson.teachers.map((t) => t.displayName).join(', ');
      final title = [
        longName.isNotEmpty ? longName : subject,
        if (lesson.isCancelled) '(Entfall)',
        if (lesson.isExam) '★',
      ].join(' ');
      final description = [
        if (teachers.isNotEmpty) teachers,
        if ((lesson.substText ?? '').isNotEmpty) lesson.substText!,
        if ((lesson.info ?? '').isNotEmpty) lesson.info!,
        if ((lesson.lessonText ?? '').isNotEmpty) lesson.lessonText!,
      ].join('\n');
      _writeEvent(
        buffer,
        uid: 'lesson-${lesson.id}-${lesson.date}-${lesson.startTime}@units',
        start: lesson.startDateTime,
        end: lesson.endDateTime,
        summary: title,
        location: rooms,
        description: description,
        stamp: now,
        timeZone: timeZone,
        status: lesson.isCancelled ? 'CANCELLED' : null,
      );
    }

    for (final exam in exams) {
      final day = parseUntisDate(exam.date);
      final hasTime = exam.startTime > 0 && exam.endTime > exam.startTime;
      final start = hasTime
          ? DateTime(day.year, day.month, day.day, exam.startTime ~/ 100,
              exam.startTime % 100)
          : day;
      final end = hasTime
          ? DateTime(day.year, day.month, day.day, exam.endTime ~/ 100,
              exam.endTime % 100)
          : day.add(const Duration(days: 1));
      final name = exam.name.isNotEmpty ? exam.name : exam.examType;
      _writeEvent(
        buffer,
        uid: 'exam-${exam.id}-${exam.date}@units',
        start: start,
        end: end,
        allDay: !hasTime,
        summary: '★ ${exam.subject.isNotEmpty ? '${exam.subject}: ' : ''}$name',
        location: exam.rooms.join(', '),
        description: [exam.examType, exam.text, exam.teachers.join(', ')]
            .where((s) => s.isNotEmpty)
            .join('\n'),
        stamp: now,
        timeZone: timeZone,
        alarmMinutes: hasTime ? 24 * 60 : null,
      );
    }

    buffer.writeln('END:VCALENDAR');
    // RFC 5545 requires CRLF line endings.
    return buffer.toString().replaceAll('\r\n', '\n').replaceAll('\n', '\r\n');
  }

  static void _writeEvent(
    StringBuffer buffer, {
    required String uid,
    required DateTime start,
    required DateTime end,
    required String summary,
    required DateTime stamp,
    required String timeZone,
    String location = '',
    String description = '',
    bool allDay = false,
    String? status,
    int? alarmMinutes,
  }) {
    buffer
      ..writeln('BEGIN:VEVENT')
      ..writeln(_fold('UID:$uid'))
      ..writeln('DTSTAMP:${_utc(stamp)}');
    if (allDay) {
      buffer
        ..writeln('DTSTART;VALUE=DATE:${_date(start)}')
        ..writeln('DTEND;VALUE=DATE:${_date(end)}');
    } else {
      buffer
        ..writeln('DTSTART;TZID=$timeZone:${_local(start)}')
        ..writeln('DTEND;TZID=$timeZone:${_local(end)}');
    }
    buffer.writeln(_fold('SUMMARY:${_escape(summary)}'));
    if (location.isNotEmpty) {
      buffer.writeln(_fold('LOCATION:${_escape(location)}'));
    }
    if (description.isNotEmpty) {
      buffer.writeln(_fold('DESCRIPTION:${_escape(description)}'));
    }
    if (status != null) buffer.writeln('STATUS:$status');
    if (alarmMinutes != null) {
      buffer
        ..writeln('BEGIN:VALARM')
        ..writeln('ACTION:DISPLAY')
        ..writeln(_fold('DESCRIPTION:${_escape(summary)}'))
        ..writeln('TRIGGER:-PT${alarmMinutes}M')
        ..writeln('END:VALARM');
    }
    buffer.writeln('END:VEVENT');
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}${_two(d.month)}${_two(d.day)}';

  static String _local(DateTime d) =>
      '${_date(d)}T${_two(d.hour)}${_two(d.minute)}00';

  static String _utc(DateTime d) {
    final u = d.toUtc();
    return '${_date(u)}T${_two(u.hour)}${_two(u.minute)}${_two(u.second)}Z';
  }

  static String _escape(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll(';', r'\;')
      .replaceAll(',', r'\,')
      .replaceAll('\r\n', r'\n')
      .replaceAll('\n', r'\n');

  /// Folds lines longer than 75 octets (approximated by UTF-16 units).
  static String _fold(String line) {
    if (line.length <= 74) return line;
    final parts = <String>[];
    var rest = line;
    parts.add(rest.substring(0, 74));
    rest = rest.substring(74);
    while (rest.length > 73) {
      parts.add(' ${rest.substring(0, 73)}');
      rest = rest.substring(73);
    }
    if (rest.isNotEmpty) parts.add(' $rest');
    return parts.join('\n');
  }
}
