import 'dart:convert';

import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/untis_models.dart';

/// One entry Schulpult wants in its own device calendar.
class CalendarEvent {
  const CalendarEvent({
    required this.key,
    required this.title,
    required this.start,
    required this.end,
    this.description = '',
    this.location = '',
    this.allDay = false,
    this.alarmMinutes,
  });

  /// Stable identity across syncs, e.g. `untis-exam-12-20261210`.
  final String key;
  final String title;
  final String description;
  final String location;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final int? alarmMinutes;

  Map<String, Object?> toJson() => {
        'title': title,
        'description': description,
        'location': location,
        'start': start.millisecondsSinceEpoch,
        'end': end.millisecondsSinceEpoch,
        'allDay': allDay,
        'alarmMinutes': alarmMinutes,
      };

  String get hash => jsonEncode(toJson());

  /// The entry once its source withdrew it ("Abgesagt: …", no alarm).
  CalendarEvent cancelled(bool de) => CalendarEvent(
        key: key,
        title: '${de ? 'Abgesagt' : 'Cancelled'}: $title',
        description: de ? 'Von der Quelle abgesagt bzw. zurückgenommen.' : 'Withdrawn by the source.',
        location: location,
        start: start,
        end: end,
        allDay: allDay,
      );
}

/// What we know about an entry we wrote. `id == null`: the user deleted it,
/// so it is never recreated.
class TrackedEvent {
  const TrackedEvent({required this.id, required this.hash, required this.event, this.cancelled = false});

  final String? id;
  final String hash;
  final CalendarEvent event;
  final bool cancelled;

  Map<String, Object?> toJson() => {'id': id, 'hash': hash, 'cancelled': cancelled, ...event.toJson()};

  static TrackedEvent fromJson(String key, Map<String, dynamic> j) => TrackedEvent(
        id: j['id'] as String?,
        hash: j['hash'] as String? ?? '',
        cancelled: j['cancelled'] == true,
        event: CalendarEvent(
          key: key,
          title: j['title'] as String? ?? '',
          description: j['description'] as String? ?? '',
          location: j['location'] as String? ?? '',
          start: DateTime.fromMillisecondsSinceEpoch(j['start'] as int? ?? 0),
          end: DateTime.fromMillisecondsSinceEpoch(j['end'] as int? ?? 0),
          allDay: j['allDay'] == true,
          alarmMinutes: j['alarmMinutes'] as int?,
        ),
      );
}

/// Turns school data into calendar entries (rules ported from SchulSync):
/// exams, cancelled and substituted lessons, a later school start, WebUntis
/// homework and Eduvidual deadlines. Only entries that have not ended yet.
List<CalendarEvent> desiredCalendarEvents({
  required DateTime now,
  required bool de,
  List<UntisLesson> lessons = const [],
  List<UntisExam> exams = const [],
  List<UntisHomework> homework = const [],
  List<EduvidualAssignment> assignments = const [],
  Map<String, String> subjectNames = const {},
  String eduvidualSite = 'https://www.eduvidual.at',
}) {
  String subjectName(String short) => (subjectNames[short.toUpperCase()] ?? '').isNotEmpty ? subjectNames[short.toUpperCase()]! : short;
  String lines(List<String?> parts) => parts.where((p) => p != null && p.trim().isNotEmpty).join('\n');
  final source = de ? 'Quelle' : 'Source';
  final out = <CalendarEvent>[];

  for (final l in lessons) {
    final cancelled = l.isCancelled;
    if (!cancelled && !l.isTeacherSubstituted) continue;
    final subject = subjectName(l.subjectLabel);
    out.add(CalendarEvent(
      key: 'untis-${cancelled ? 'cancel' : 'subst'}-${l.date}-${l.startTime}-${l.subjectKey}',
      title: '${cancelled ? (de ? 'Entfall' : 'Cancelled') : (de ? 'Supplierung' : 'Substitution')}: $subject',
      start: l.startDateTime,
      end: l.endDateTime,
      location: l.rooms.map((r) => r.displayName).join(', '),
      description: lines([
        if (!cancelled) '${de ? 'Lehrkraft' : 'Teacher'}: ${l.teachers.map((t) => t.displayName).join(', ')}',
        l.substText,
        l.info,
        '$source: WebUntis',
      ]),
    ));
  }

  // Later school start: the first held lesson of a day begins after the
  // earliest start seen on any day (the first period).
  final byDay = <int, List<UntisLesson>>{};
  for (final l in lessons) {
    if (!l.isSpecialType) byDay.putIfAbsent(l.date, () => []).add(l);
  }
  if (byDay.isNotEmpty) {
    final first = byDay.values.expand((d) => d).map((l) => l.startTime).reduce((a, b) => a < b ? a : b);
    for (final day in byDay.values) {
      final held = day.where((l) => !l.isCancelled).toList();
      if (held.isEmpty) continue; // no lessons at all: a day off, not "later"
      final begin = held.reduce((a, b) => a.startTime <= b.startTime ? a : b);
      if (begin.startTime <= first) continue;
      final d = begin.day;
      final start = DateTime(d.year, d.month, d.day, first ~/ 100, first % 100);
      final at = '${begin.startTime ~/ 100}:${(begin.startTime % 100).toString().padLeft(2, '0')}';
      out.add(CalendarEvent(
        key: 'untis-late-${begin.date}',
        title: de ? 'Später Schule' : 'Later start',
        start: start,
        end: begin.startDateTime,
        alarmMinutes: 60,
        description: lines([de ? 'Der Unterricht beginnt erst um $at Uhr.' : 'Lessons start at $at.', '$source: WebUntis']),
      ));
    }
  }

  for (final e in exams) {
    final d = parseUntisDate(e.date);
    final timed = e.startTime > 0 && e.endTime > e.startTime;
    final name = e.name.isNotEmpty ? e.name : subjectName(e.subject);
    final type = e.examType.isNotEmpty ? e.examType : (de ? 'Prüfung' : 'Exam');
    out.add(CalendarEvent(
      key: 'untis-exam-${e.id}-${e.date}',
      title: '$type: $name',
      start: timed ? DateTime(d.year, d.month, d.day, e.startTime ~/ 100, e.startTime % 100) : d,
      end: timed ? DateTime(d.year, d.month, d.day, e.endTime ~/ 100, e.endTime % 100) : d.add(const Duration(days: 1)),
      allDay: !timed,
      location: e.rooms.join(', '),
      description: lines([
        '${de ? 'Fach' : 'Subject'}: ${subjectName(e.subject)}',
        if (e.teachers.isNotEmpty) '${de ? 'Lehrkraft' : 'Teacher'}: ${e.teachers.join(', ')}',
        e.text,
        '$source: WebUntis',
      ]),
    ));
  }

  for (final h in homework) {
    if (h.dueDate == 0) continue;
    final d = parseUntisDate(h.dueDate);
    final subject = subjectName(h.subject);
    out.add(CalendarEvent(
      key: 'untis-hw-${h.id}',
      title: '${de ? 'Abgabe' : 'Due'}: ${h.text.split('\n').first.trim().isEmpty ? subject : '$subject – ${h.text.split('\n').first.trim()}'}',
      start: d,
      end: d.add(const Duration(days: 1)),
      allDay: true,
      description: lines([h.text, if (h.teacher.isNotEmpty) '${de ? 'Lehrkraft' : 'Teacher'}: ${h.teacher}', '$source: WebUntis']),
    ));
  }

  for (final a in assignments) {
    final due = a.due;
    if (due == null) continue;
    out.add(CalendarEvent(
      key: 'edu-${a.cmid}',
      title: '${de ? 'Abgabe' : 'Due'}: ${a.name}',
      start: due,
      end: due.add(const Duration(minutes: 1)), // a deadline marker
      description: lines([
        '${de ? 'Kurs' : 'Course'}: ${a.courseName}',
        'Link: ${a.viewUri(eduvidualSite)}',
        '$source: Eduvidual',
      ]),
    ));
  }

  return [for (final e in out) if (e.end.isAfter(now)) e];
}

/// Brings the calendar in line with [desired] and returns the new tracking
/// state. Never touches events it did not create; one the user deleted stays
/// deleted. An entry whose source dropped it becomes "Abgesagt: …" while it
/// still lies ahead, but only for a source that delivered anything at all
/// (an empty list usually means "not loaded", not "all withdrawn") and, for
/// lesson-based entries, only on days covered by [lessonDays].
///
/// [upsert] creates (id `null`) or updates an event and returns its id, or
/// `null` when the event to update no longer exists. If it throws, that entry
/// is left as it was and retried on the next sync; the others still go through.
Future<Map<String, TrackedEvent>> syncCalendar({
  required List<CalendarEvent> desired,
  required Map<String, TrackedEvent> tracked,
  required DateTime now,
  required bool de,
  required Future<String?> Function(CalendarEvent event, String? id) upsert,
  Set<int> lessonDays = const {},
}) async {
  final next = <String, TrackedEvent>{};
  final wanted = {for (final e in desired) e.key: e};
  String sourceOf(String key) => key.split('-').first;
  final delivered = {for (final k in wanted.keys) sourceOf(k)};

  Future<void> apply(CalendarEvent event, TrackedEvent? old, {bool cancelled = false}) async {
    if (old != null && old.id == null) {
      next[event.key] = old; // deleted by the user
      return;
    }
    if (old != null && old.hash == event.hash) {
      next[event.key] = old;
      return;
    }
    final String? id;
    try {
      id = await upsert(event, old?.id);
    } catch (_) {
      if (old != null) next[event.key] = old; // try again next time
      return;
    }
    next[event.key] = TrackedEvent(id: id, hash: event.hash, event: event, cancelled: cancelled);
  }

  for (final e in wanted.values) {
    await apply(e, tracked[e.key]);
  }

  for (final MapEntry(key: key, value: old) in tracked.entries) {
    if (wanted.containsKey(key)) continue;
    if (!old.event.end.isAfter(now)) continue; // past: stop tracking, leave it be
    final lessonBased = key.startsWith('untis-cancel') || key.startsWith('untis-subst') || key.startsWith('untis-late');
    final known = delivered.contains(sourceOf(key)) && (!lessonBased || lessonDays.contains(int.tryParse(key.split('-')[2])));
    if (!known || old.cancelled) {
      next[key] = old;
      continue;
    }
    await apply(old.event.cancelled(de), old, cancelled: true);
  }
  return next;
}
