import 'package:schulpult_school/models/untis_models.dart';

/// One step of a to-do (e.g. "chapter 3" of a study plan).
class ChecklistItem {
  const ChecklistItem({required this.text, this.done = false});

  final String text;
  final bool done;

  factory ChecklistItem.fromJson(Map<String, dynamic> json) => ChecklistItem(
        text: json['text']?.toString() ?? '',
        done: json['done'] == true,
      );

  Map<String, dynamic> toJson() => {'text': text, 'done': done};

  ChecklistItem copyWith({String? text, bool? done}) =>
      ChecklistItem(text: text ?? this.text, done: done ?? this.done);
}

/// A personal task ("Meine Aufgaben"), stored only on the device.
class TodoItem {
  const TodoItem({
    required this.id,
    required this.title,
    required this.createdAt,
    this.subject = '',
    this.due,
    this.remindAt,
    this.done = false,
    this.doneAt,
    this.note = '',
    this.checklist = const [],
    this.examId,
  });

  final String id;
  final String title;

  /// Short subject code (e.g. "M"), empty for general tasks.
  final String subject;

  /// Due day (time part ignored).
  final DateTime? due;

  /// Optional reminder time (local notification).
  final DateTime? remindAt;
  final bool done;
  final DateTime? doneAt;
  final String note;
  final List<ChecklistItem> checklist;

  /// Set for study-plan steps created for a WebUntis exam.
  final int? examId;
  final DateTime createdAt;

  bool isOverdue(DateTime now) {
    final d = due;
    if (done || d == null) return false;
    return DateTime(d.year, d.month, d.day).isBefore(DateTime(now.year, now.month, now.day));
  }

  bool isDueOn(DateTime day) {
    final d = due;
    return d != null && d.year == day.year && d.month == day.month && d.day == day.day;
  }

  /// Done/total of the checklist, or null without a checklist.
  (int, int)? get progress => checklist.isEmpty
      ? null
      : (checklist.where((c) => c.done).length, checklist.length);

  factory TodoItem.fromJson(Map<String, dynamic> json) {
    DateTime? date(Object? raw) => raw == null ? null : DateTime.tryParse(raw.toString());
    final rawChecklist = json['checklist'];
    return TodoItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      subject: json['subject']?.toString() ?? '',
      due: date(json['due']),
      remindAt: date(json['remindAt']),
      done: json['done'] == true,
      doneAt: date(json['doneAt']),
      note: json['note']?.toString() ?? '',
      checklist: rawChecklist is List
          ? rawChecklist
              .whereType<Map>()
              .map((e) => ChecklistItem.fromJson(Map<String, dynamic>.from(e)))
              .toList(growable: false)
          : const [],
      examId: (json['examId'] as num?)?.toInt(),
      createdAt: date(json['createdAt']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (subject.isNotEmpty) 'subject': subject,
        if (due != null) 'due': due!.toIso8601String(),
        if (remindAt != null) 'remindAt': remindAt!.toIso8601String(),
        'done': done,
        if (doneAt != null) 'doneAt': doneAt!.toIso8601String(),
        if (note.isNotEmpty) 'note': note,
        if (checklist.isNotEmpty) 'checklist': checklist.map((c) => c.toJson()).toList(),
        if (examId != null) 'examId': examId,
        'createdAt': createdAt.toIso8601String(),
      };

  TodoItem copyWith({
    String? title,
    String? subject,
    DateTime? due,
    bool clearDue = false,
    DateTime? remindAt,
    bool clearRemind = false,
    bool? done,
    DateTime? doneAt,
    String? note,
    List<ChecklistItem>? checklist,
  }) =>
      TodoItem(
        id: id,
        title: title ?? this.title,
        subject: subject ?? this.subject,
        due: clearDue ? null : (due ?? this.due),
        remindAt: clearRemind ? null : (remindAt ?? this.remindAt),
        done: done ?? this.done,
        doneAt: (done ?? this.done) ? (doneAt ?? this.doneAt) : null,
        note: note ?? this.note,
        checklist: checklist ?? this.checklist,
        examId: examId,
        createdAt: createdAt,
      );
}

/// Keys for private notes: per lesson occurrence or per subject.
abstract final class NoteKeys {
  static String lesson(UntisLesson lesson) =>
      'L:${lesson.date}:${lesson.subjectKey}:${lesson.startTime}';

  static String subject(String subject) => 'S:${subject.toUpperCase()}';

  /// Parses a lesson key into (date, subject, start), or null.
  static (int, String, int)? parseLesson(String key) {
    final parts = key.split(':');
    if (parts.length != 4 || parts[0] != 'L') return null;
    final date = int.tryParse(parts[1]);
    final start = int.tryParse(parts[3]);
    if (date == null || start == null) return null;
    return (date, parts[2], start);
  }
}

/// Everything the planner keeps per profile.
class PlannerData {
  const PlannerData({
    this.todos = const [],
    this.notes = const {},
    this.homeworkDone = const {},
  });

  final List<TodoItem> todos;

  /// [NoteKeys] → text.
  final Map<String, String> notes;

  /// WebUntis homework ids ticked off on this device.
  final Set<int> homeworkDone;

  factory PlannerData.fromJson(Map<String, dynamic> json) {
    final rawTodos = json['todos'];
    final rawNotes = json['notes'];
    final rawDone = json['homeworkDone'];
    return PlannerData(
      todos: rawTodos is List
          ? rawTodos
              .whereType<Map>()
              .map((e) => TodoItem.fromJson(Map<String, dynamic>.from(e)))
              .where((t) => t.id.isNotEmpty)
              .toList(growable: false)
          : const [],
      notes: rawNotes is Map
          ? {
              for (final e in rawNotes.entries)
                if (e.value.toString().trim().isNotEmpty) e.key.toString(): e.value.toString(),
            }
          : const {},
      homeworkDone: rawDone is List ? rawDone.whereType<num>().map((n) => n.toInt()).toSet() : const {},
    );
  }

  Map<String, dynamic> toJson() => {
        'todos': todos.map((t) => t.toJson()).toList(),
        'notes': notes,
        'homeworkDone': homeworkDone.toList()..sort(),
      };

  PlannerData copyWith({
    List<TodoItem>? todos,
    Map<String, String>? notes,
    Set<int>? homeworkDone,
  }) =>
      PlannerData(
        todos: todos ?? this.todos,
        notes: notes ?? this.notes,
        homeworkDone: homeworkDone ?? this.homeworkDone,
      );
}

/// School holidays from WebUntis (`getHolidays`).
class UntisHoliday {
  const UntisHoliday({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
  });

  final int id;
  final String name;

  /// `yyyymmdd`, inclusive.
  final int startDate;
  final int endDate;

  DateTime get start => parseUntisDate(startDate);
  DateTime get end => parseUntisDate(endDate);

  bool contains(DateTime day) {
    final d = formatUntisDate(day);
    return d >= startDate && d <= endDate;
  }

  factory UntisHoliday.fromJson(Map<String, dynamic> json) {
    int date(Object? raw) => raw is num ? raw.toInt() : int.tryParse('$raw') ?? 0;
    final long = json['longName']?.toString() ?? '';
    return UntisHoliday(
      id: date(json['id']),
      name: long.isNotEmpty ? long : json['name']?.toString() ?? '',
      startDate: date(json['startDate']),
      endDate: date(json['endDate']),
    );
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'longName': name, 'startDate': startDate, 'endDate': endDate};
}

/// "News of the day" from the school (`newsWidgetData`).
class UntisNewsItem {
  const UntisNewsItem({this.subject = '', this.text = ''});

  final String subject;

  /// May contain simple HTML.
  final String text;

  factory UntisNewsItem.fromJson(Map<String, dynamic> json) => UntisNewsItem(
        subject: json['subject']?.toString() ?? '',
        text: json['text']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {'subject': subject, 'text': text};
}

/// Extra lesson information from the WebUntis calendar API (topic, homework).
class LessonExtraInfo {
  const LessonExtraInfo({
    this.topic = '',
    this.homework = const [],
    this.notes = '',
    this.attachments = const [],
  });

  /// Lehrstoff / teaching content.
  final String topic;
  final List<String> homework;

  /// Lesson notes visible to students.
  final String notes;
  final List<UntisAttachment> attachments;

  bool get isEmpty => topic.isEmpty && homework.isEmpty && notes.isEmpty && attachments.isEmpty;
}
