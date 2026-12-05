import 'dart:math' as math;

/// Category of an assessment. Weights are configured per category.
enum GradeCategory {
  schoolwork,
  test,
  oral,
  participation,
  homework,
  project,
  other;

  static GradeCategory fromName(String? name) {
    for (final value in GradeCategory.values) {
      if (value.name == name) return value;
    }
    return GradeCategory.other;
  }

  /// Guesses a category from a WebUntis exam name / type.
  static GradeCategory infer(String text) {
    final t = text.toLowerCase();
    if (t.contains('schularbeit') ||
        RegExp(r'\bsa\b').hasMatch(t) ||
        t.contains('klausur')) {
      return GradeCategory.schoolwork;
    }
    if (t.contains('mündlich') ||
        t.contains('muendlich') ||
        t.contains('wiederholung') ||
        t.contains('oral')) {
      return GradeCategory.oral;
    }
    if (t.contains('projekt') || t.contains('project')) {
      return GradeCategory.project;
    }
    if (t.contains('hausübung') ||
        t.contains('hü') ||
        t.contains('homework')) {
      return GradeCategory.homework;
    }
    if (t.contains('mitarbeit') || t.contains('participation')) {
      return GradeCategory.participation;
    }
    return GradeCategory.test;
  }
}

enum GradeEntryStatus {
  /// Exam is over, the student has not rated it yet.
  awaitingEstimate,

  /// Estimate given, waiting for the real result.
  awaitingResult,

  /// Real result known.
  done,

  /// The student chose not to track this entry.
  skipped;

  static GradeEntryStatus fromName(String? name) {
    for (final value in GradeEntryStatus.values) {
      if (value.name == name) return value;
    }
    return GradeEntryStatus.done;
  }
}

double? _toDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.replaceAll(',', '.'));
  return null;
}

/// One graded (or to-be-graded) assessment.
class GradeEntry {
  const GradeEntry({
    required this.id,
    required this.subject,
    required this.date,
    this.subjectLongName = '',
    this.category = GradeCategory.test,
    this.title = '',
    this.examId,
    this.estimateGrade,
    this.estimatePercent,
    this.actualGrade,
    this.actualPercent,
    this.status = GradeEntryStatus.done,
    this.source = 'manual',
    this.lastResultPromptDate,
    this.note = '',
  });

  final String id;

  /// Short subject key, upper case (e.g. `AM`).
  final String subject;
  final String subjectLongName;
  final GradeCategory category;
  final String title;

  /// Date (and end time) of the assessment.
  final DateTime date;

  /// WebUntis exam id this entry was created from.
  final int? examId;

  /// Self-assessment: grade 1..5 and/or percent 0..100.
  final double? estimateGrade;
  final double? estimatePercent;

  /// Real result: grade 1..5 and/or percent 0..100.
  final double? actualGrade;
  final double? actualPercent;
  final GradeEntryStatus status;

  /// `manual`, `exam` (created from a WebUntis exam) or `webuntis` (imported grade).
  final String source;

  /// `yyyymmdd` of the last lesson after which the result prompt was answered
  /// with "not returned yet".
  final int? lastResultPromptDate;
  final String note;

  bool get hasEstimate => estimateGrade != null || estimatePercent != null;
  bool get hasResult => actualGrade != null || actualPercent != null;

  /// Effective real grade using [key] to convert percent when needed.
  double? resultGrade(GradeKey key) =>
      actualGrade ?? (actualPercent != null ? key.gradeFor(actualPercent!) : null);

  /// Effective estimated grade using [key] to convert percent when needed.
  double? estimatedGrade(GradeKey key) => estimateGrade ??
      (estimatePercent != null ? key.gradeFor(estimatePercent!) : null);

  factory GradeEntry.fromJson(Map<String, dynamic> json) {
    final rawExam = json['examId'];
    final rawPrompt = json['lastResultPromptDate'];
    return GradeEntry(
      id: json['id']?.toString() ?? '',
      subject: json['subject']?.toString() ?? '',
      subjectLongName: json['subjectLongName']?.toString() ?? '',
      category: GradeCategory.fromName(json['category']?.toString()),
      title: json['title']?.toString() ?? '',
      date: DateTime.tryParse(json['date']?.toString() ?? '') ?? DateTime(2000),
      examId: rawExam is num ? rawExam.toInt() : null,
      estimateGrade: _toDouble(json['estimateGrade']),
      estimatePercent: _toDouble(json['estimatePercent']),
      actualGrade: _toDouble(json['actualGrade']),
      actualPercent: _toDouble(json['actualPercent']),
      status: GradeEntryStatus.fromName(json['status']?.toString()),
      source: json['source']?.toString() ?? 'manual',
      lastResultPromptDate: rawPrompt is num ? rawPrompt.toInt() : null,
      note: json['note']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject': subject,
        'subjectLongName': subjectLongName,
        'category': category.name,
        'title': title,
        'date': date.toIso8601String(),
        'examId': examId,
        'estimateGrade': estimateGrade,
        'estimatePercent': estimatePercent,
        'actualGrade': actualGrade,
        'actualPercent': actualPercent,
        'status': status.name,
        'source': source,
        'lastResultPromptDate': lastResultPromptDate,
        'note': note,
      };

  GradeEntry copyWith({
    String? subject,
    String? subjectLongName,
    GradeCategory? category,
    String? title,
    DateTime? date,
    double? estimateGrade,
    double? estimatePercent,
    double? actualGrade,
    double? actualPercent,
    GradeEntryStatus? status,
    String? source,
    int? lastResultPromptDate,
    String? note,
    bool clearEstimate = false,
    bool clearActual = false,
  }) {
    return GradeEntry(
      id: id,
      subject: subject ?? this.subject,
      subjectLongName: subjectLongName ?? this.subjectLongName,
      category: category ?? this.category,
      title: title ?? this.title,
      date: date ?? this.date,
      examId: examId,
      estimateGrade:
          clearEstimate ? estimateGrade : (estimateGrade ?? this.estimateGrade),
      estimatePercent: clearEstimate
          ? estimatePercent
          : (estimatePercent ?? this.estimatePercent),
      actualGrade: clearActual ? actualGrade : (actualGrade ?? this.actualGrade),
      actualPercent:
          clearActual ? actualPercent : (actualPercent ?? this.actualPercent),
      status: status ?? this.status,
      source: source ?? this.source,
      lastResultPromptDate: lastResultPromptDate ?? this.lastResultPromptDate,
      note: note ?? this.note,
    );
  }
}

/// Percent → grade key (Notenschlüssel). [thresholds] are the minimum percent
/// for grades 1, 2, 3 and 4; anything below the last one is a 5.
class GradeKey {
  const GradeKey({this.thresholds = defaultThresholds});

  static const defaultThresholds = <double>[87.5, 75, 62.5, 50];

  final List<double> thresholds;

  double gradeFor(double percent) {
    for (var i = 0; i < thresholds.length; i++) {
      if (percent >= thresholds[i]) return (i + 1).toDouble();
    }
    return 5;
  }

  /// Minimum percent needed for [grade] (1..4); 0 for a 5.
  double minPercentFor(int grade) {
    if (grade >= 5) return 0;
    return thresholds[(grade - 1).clamp(0, thresholds.length - 1)];
  }

  factory GradeKey.fromJson(Object? json) {
    if (json is List && json.length == 4) {
      final values = json.map(_toDouble).toList();
      if (values.every((v) => v != null)) {
        return GradeKey(thresholds: values.cast<double>());
      }
    }
    return const GradeKey();
  }

  List<double> toJson() => thresholds;
}

/// Category weights in percent. Missing categories fall back to defaults.
class CategoryWeights {
  const CategoryWeights(this.values);

  static const defaults = CategoryWeights({
    GradeCategory.schoolwork: 50,
    GradeCategory.test: 20,
    GradeCategory.oral: 10,
    GradeCategory.participation: 10,
    GradeCategory.homework: 5,
    GradeCategory.project: 5,
    GradeCategory.other: 5,
  });

  final Map<GradeCategory, double> values;

  double of(GradeCategory category) =>
      values[category] ?? defaults.values[category] ?? 0;

  CategoryWeights copyWithWeight(GradeCategory category, double weight) {
    return CategoryWeights({...values, category: math.max(0, weight)});
  }

  factory CategoryWeights.fromJson(Object? json) {
    if (json is! Map) return defaults;
    final result = <GradeCategory, double>{};
    for (final entry in json.entries) {
      final value = _toDouble(entry.value);
      if (value != null) {
        result[GradeCategory.fromName(entry.key.toString())] = value;
      }
    }
    return CategoryWeights({...defaults.values, ...result});
  }

  Map<String, double> toJson() => {
        for (final category in GradeCategory.values) category.name: of(category),
      };
}

/// Everything the grade book stores for one profile.
class GradeBook {
  const GradeBook({
    this.entries = const [],
    this.gradeKey = const GradeKey(),
    this.defaultWeights = CategoryWeights.defaults,
    this.subjectWeights = const {},
    this.subjectGradeKeys = const {},
    this.dismissedExamIds = const {},
    this.targetGrades = const {},
  });

  final List<GradeEntry> entries;
  final GradeKey gradeKey;
  final CategoryWeights defaultWeights;
  final Map<String, CategoryWeights> subjectWeights;
  final Map<String, GradeKey> subjectGradeKeys;
  final Set<int> dismissedExamIds;

  /// Target grade per subject for the "what do I need" calculator.
  final Map<String, int> targetGrades;

  CategoryWeights weightsFor(String subject) =>
      subjectWeights[subject] ?? defaultWeights;

  GradeKey keyFor(String subject) => subjectGradeKeys[subject] ?? gradeKey;

  GradeBook copyWith({
    List<GradeEntry>? entries,
    GradeKey? gradeKey,
    CategoryWeights? defaultWeights,
    Map<String, CategoryWeights>? subjectWeights,
    Map<String, GradeKey>? subjectGradeKeys,
    Set<int>? dismissedExamIds,
    Map<String, int>? targetGrades,
  }) {
    return GradeBook(
      entries: entries ?? this.entries,
      gradeKey: gradeKey ?? this.gradeKey,
      defaultWeights: defaultWeights ?? this.defaultWeights,
      subjectWeights: subjectWeights ?? this.subjectWeights,
      subjectGradeKeys: subjectGradeKeys ?? this.subjectGradeKeys,
      dismissedExamIds: dismissedExamIds ?? this.dismissedExamIds,
      targetGrades: targetGrades ?? this.targetGrades,
    );
  }

  GradeBook upsert(GradeEntry entry) {
    final next = [...entries];
    final index = next.indexWhere((e) => e.id == entry.id);
    if (index >= 0) {
      next[index] = entry;
    } else {
      next.add(entry);
    }
    next.sort((a, b) => b.date.compareTo(a.date));
    return copyWith(entries: next);
  }

  GradeBook remove(String id) =>
      copyWith(entries: entries.where((e) => e.id != id).toList());

  factory GradeBook.fromJson(Map<String, dynamic> json) {
    final rawEntries = json['entries'];
    final rawSubjectWeights = json['subjectWeights'];
    final rawSubjectKeys = json['subjectGradeKeys'];
    final rawDismissed = json['dismissedExamIds'];
    final rawTargets = json['targetGrades'];
    return GradeBook(
      entries: rawEntries is List
          ? (rawEntries
                .whereType<Map>()
                .map((e) => GradeEntry.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            ..sort((a, b) => b.date.compareTo(a.date)))
          : const [],
      gradeKey: GradeKey.fromJson(json['gradeKey']),
      defaultWeights: CategoryWeights.fromJson(json['defaultWeights']),
      subjectWeights: rawSubjectWeights is Map
          ? {
              for (final e in rawSubjectWeights.entries)
                e.key.toString(): CategoryWeights.fromJson(e.value),
            }
          : const {},
      subjectGradeKeys: rawSubjectKeys is Map
          ? {
              for (final e in rawSubjectKeys.entries)
                e.key.toString(): GradeKey.fromJson(e.value),
            }
          : const {},
      dismissedExamIds: rawDismissed is List
          ? rawDismissed.whereType<num>().map((e) => e.toInt()).toSet()
          : const {},
      targetGrades: rawTargets is Map
          ? {
              for (final e in rawTargets.entries)
                if (e.value is num) e.key.toString(): (e.value as num).toInt(),
            }
          : const {},
    );
  }

  Map<String, dynamic> toJson() => {
        'entries': entries.map((e) => e.toJson()).toList(),
        'gradeKey': gradeKey.toJson(),
        'defaultWeights': defaultWeights.toJson(),
        'subjectWeights': {
          for (final e in subjectWeights.entries) e.key: e.value.toJson(),
        },
        'subjectGradeKeys': {
          for (final e in subjectGradeKeys.entries) e.key: e.value.toJson(),
        },
        'dismissedExamIds': dismissedExamIds.toList(),
        'targetGrades': targetGrades,
      };
}
