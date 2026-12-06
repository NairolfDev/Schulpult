import 'dart:math' as math;

import '../models/grades.dart';
import '../models/untis_models.dart';

/// Weighted average for one subject.
class SubjectAverage {
  const SubjectAverage({
    required this.subject,
    required this.subjectLongName,
    required this.average,
    required this.categoryAverages,
    required this.gradedCount,
    required this.pendingCount,
  });

  final String subject;
  final String subjectLongName;

  /// Weighted average 1..5, or `null` when no graded entry exists.
  final double? average;
  final Map<GradeCategory, double> categoryAverages;
  final int gradedCount;
  final int pendingCount;

  /// Rounded Austrian grade (x.5 rounds to the worse grade).
  int? get roundedGrade =>
      average == null ? null : math.min(5, math.max(1, (average! + 0.5).floor()));
}

/// Result of the "what do I need?" calculator.
class RequiredGradeResult {
  const RequiredGradeResult({
    required this.target,
    required this.category,
    required this.requiredGrade,
    required this.requiredPercent,
    required this.alreadySafe,
    required this.unreachable,
  });

  final int target;
  final GradeCategory category;

  /// Worst grade (highest number, 1..5) that still reaches the target.
  final double? requiredGrade;
  final double? requiredPercent;

  /// Target is reached even with a 5.
  final bool alreadySafe;

  /// Target cannot be reached even with a 1.
  final bool unreachable;
}

/// How well the student estimates their own grades.
class SelfAssessmentStats {
  const SelfAssessmentStats({
    required this.pairs,
    required this.meanError,
    required this.meanAbsoluteError,
    required this.hitRate,
    required this.perSubjectMeanAbsoluteError,
  });

  /// (estimate, actual, entry) for all entries with both values.
  final List<(double, double, GradeEntry)> pairs;

  /// Positive = estimates were worse than reality (too pessimistic).
  final double meanError;
  final double meanAbsoluteError;

  /// Share of estimates within ±0.5 grades.
  final double hitRate;
  final Map<String, double> perSubjectMeanAbsoluteError;

  bool get isEmpty => pairs.isEmpty;

  /// 0..100 accuracy score derived from the mean absolute error.
  double get accuracyScore =>
      isEmpty ? 0 : (100 * (1 - meanAbsoluteError / 4)).clamp(0, 100).toDouble();
}

/// A question Schulpult should ask when the app opens.
class GradePrompt {
  const GradePrompt.estimate(this.entry) : isResult = false;
  const GradePrompt.result(this.entry) : isResult = true;

  final GradeEntry entry;

  /// `false`: "How did it go?" – `true`: "Did you get it back?"
  final bool isResult;
}

class GradeCalculator {
  const GradeCalculator._();

  /// Weighted average of [entries] for [subject].
  static SubjectAverage subjectAverage(
    GradeBook book,
    String subject, {
    List<GradeEntry>? extra,
  }) {
    final key = book.keyFor(subject);
    final weights = book.weightsFor(subject);
    final relevant = [
      ...book.entries.where((e) => e.subject == subject),
      ...?extra,
    ];
    final byCategory = <GradeCategory, List<double>>{};
    var pending = 0;
    var longName = '';
    for (final entry in relevant) {
      if (longName.isEmpty && entry.subjectLongName.isNotEmpty) {
        longName = entry.subjectLongName;
      }
      if (entry.status == GradeEntryStatus.skipped) continue;
      final grade = entry.resultGrade(key);
      if (grade == null) {
        pending++;
        continue;
      }
      byCategory.putIfAbsent(entry.category, () => []).add(grade);
    }

    final categoryAverages = <GradeCategory, double>{
      for (final e in byCategory.entries)
        e.key: e.value.reduce((a, b) => a + b) / e.value.length,
    };

    double? average;
    var weightSum = 0.0;
    var weighted = 0.0;
    for (final e in categoryAverages.entries) {
      final w = weights.of(e.key);
      weightSum += w;
      weighted += w * e.value;
    }
    if (categoryAverages.isNotEmpty) {
      average = weightSum > 0
          ? weighted / weightSum
          : categoryAverages.values.reduce((a, b) => a + b) /
              categoryAverages.length;
    }

    return SubjectAverage(
      subject: subject,
      subjectLongName: longName,
      average: average,
      categoryAverages: categoryAverages,
      gradedCount: byCategory.values.fold(0, (sum, l) => sum + l.length),
      pendingCount: pending,
    );
  }

  /// Averages for every subject that has at least one entry.
  static List<SubjectAverage> allSubjectAverages(GradeBook book) {
    final subjects = book.entries.map((e) => e.subject).toSet().toList()..sort();
    return subjects.map((s) => subjectAverage(book, s)).toList();
  }

  /// Plain mean of all subject averages.
  static double? overallAverage(GradeBook book) {
    final values = allSubjectAverages(book)
        .map((a) => a.average)
        .whereType<double>()
        .toList();
    if (values.isEmpty) return null;
    return values.reduce((a, b) => a + b) / values.length;
  }

  /// Which grade is needed in the next [category] assessment so the subject
  /// average rounds to [target] or better (average < target + 0.5).
  static RequiredGradeResult requiredGrade(
    GradeBook book,
    String subject, {
    required int target,
    required GradeCategory category,
  }) {
    double averageWith(double grade) {
      final probe = GradeEntry(
        id: '__probe__',
        subject: subject,
        date: DateTime(2100),
        category: category,
        actualGrade: grade,
      );
      return subjectAverage(book, subject, extra: [probe]).average ?? grade;
    }

    // The average is linear in the probe grade -> solve a*x + b = limit.
    final limit = target + 0.5 - 1e-9;
    final at1 = averageWith(1);
    final at5 = averageWith(5);
    final key = book.keyFor(subject);

    if (at5 < limit) {
      return RequiredGradeResult(
        target: target,
        category: category,
        requiredGrade: 5,
        requiredPercent: 0,
        alreadySafe: true,
        unreachable: false,
      );
    }
    if (at1 >= limit) {
      return RequiredGradeResult(
        target: target,
        category: category,
        requiredGrade: null,
        requiredPercent: null,
        alreadySafe: false,
        unreachable: true,
      );
    }
    final slope = (at5 - at1) / 4;
    final needed = 1 + (limit - at1) / slope;
    final clamped = needed.clamp(1.0, 5.0).toDouble();
    final wholeGrade = clamped.floor().clamp(1, 5);
    return RequiredGradeResult(
      target: target,
      category: category,
      requiredGrade: clamped,
      requiredPercent: key.minPercentFor(wholeGrade),
      alreadySafe: false,
      unreachable: false,
    );
  }

  /// Mean result per category (only categories with results), best first.
  static List<(GradeCategory, double, int)> categoryAverages(GradeBook book) {
    final sums = <GradeCategory, (double, int)>{};
    for (final entry in book.entries) {
      if (entry.status == GradeEntryStatus.skipped) continue;
      final grade = entry.resultGrade(book.keyFor(entry.subject));
      if (grade == null) continue;
      final (sum, n) = sums[entry.category] ?? (0.0, 0);
      sums[entry.category] = (sum + grade, n + 1);
    }
    return [
      for (final e in sums.entries) (e.key, e.value.$1 / e.value.$2, e.value.$2),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
  }

  static SelfAssessmentStats selfAssessment(GradeBook book) {
    final pairs = <(double, double, GradeEntry)>[];
    for (final entry in book.entries) {
      if (entry.status == GradeEntryStatus.skipped) continue;
      final key = book.keyFor(entry.subject);
      final estimate = entry.estimatedGrade(key);
      final actual = entry.resultGrade(key);
      if (estimate != null && actual != null) {
        pairs.add((estimate, actual, entry));
      }
    }
    if (pairs.isEmpty) {
      return const SelfAssessmentStats(
        pairs: [],
        meanError: 0,
        meanAbsoluteError: 0,
        hitRate: 0,
        perSubjectMeanAbsoluteError: {},
      );
    }
    pairs.sort((a, b) => a.$3.date.compareTo(b.$3.date));
    var errorSum = 0.0;
    var absSum = 0.0;
    var hits = 0;
    final perSubject = <String, List<double>>{};
    for (final (estimate, actual, entry) in pairs) {
      final err = estimate - actual;
      errorSum += err;
      absSum += err.abs();
      if (err.abs() <= 0.5) hits++;
      perSubject.putIfAbsent(entry.subject, () => []).add(err.abs());
    }
    return SelfAssessmentStats(
      pairs: pairs,
      meanError: errorSum / pairs.length,
      meanAbsoluteError: absSum / pairs.length,
      hitRate: hits / pairs.length,
      perSubjectMeanAbsoluteError: {
        for (final e in perSubject.entries)
          e.key: e.value.reduce((a, b) => a + b) / e.value.length,
      },
    );
  }

  /// Creates grade book entries for finished exams that are not tracked yet.
  /// Returns the updated book (unchanged when nothing is new).
  static GradeBook syncExams(
    GradeBook book,
    List<UntisExam> exams,
    DateTime now, {
    Map<String, String> subjectLongNames = const {},
  }) {
    var next = book;
    final tracked = book.entries
        .map((e) => e.examId)
        .whereType<int>()
        .toSet();
    for (final exam in exams) {
      if (exam.id == 0 ||
          tracked.contains(exam.id) ||
          book.dismissedExamIds.contains(exam.id)) {
        continue;
      }
      final examDay = parseUntisDate(exam.date);
      final end = DateTime(
        examDay.year,
        examDay.month,
        examDay.day,
        exam.endTime ~/ 100,
        exam.endTime % 100,
      );
      if (end.isAfter(now)) continue;
      final subject = exam.subject.trim().toUpperCase();
      if (subject.isEmpty) continue;
      next = next.upsert(
        GradeEntry(
          id: 'exam-${exam.id}',
          subject: subject,
          subjectLongName: subjectLongNames[subject] ?? '',
          category: GradeCategory.infer('${exam.examType} ${exam.name}'),
          title: exam.name.isNotEmpty ? exam.name : exam.examType,
          date: end,
          examId: exam.id,
          status: GradeEntryStatus.awaitingEstimate,
          source: 'exam',
        ),
      );
    }
    return next;
  }

  /// Fills real results from grades released in WebUntis. A grade matches an
  /// entry of the same subject on the same day; unmatched grades become new
  /// entries. Entries that already have a result are left alone.
  static GradeBook applyUntisGrades(
    GradeBook book,
    List<UntisGrade> grades, {
    Map<String, String> subjectLongNames = const {},
  }) {
    var next = book;
    for (final grade in grades) {
      final subject = grade.subject.trim().toUpperCase();
      if (subject.isEmpty || grade.date == 0 || grade.grade <= 0) continue;
      final id = 'wu-$subject-${grade.date}-${grade.text.hashCode}';
      final match = next.entries.where(
        (e) =>
            e.id == id ||
            (e.subject == subject &&
                formatUntisDate(e.date) == grade.date &&
                e.status != GradeEntryStatus.skipped),
      );
      if (match.isNotEmpty) {
        final entry = match.first;
        if (entry.hasResult) continue;
        next = next.upsert(entry.copyWith(
          actualGrade: grade.grade,
          status: GradeEntryStatus.done,
        ));
        continue;
      }
      final label = grade.text.isNotEmpty ? grade.text : grade.examType;
      next = next.upsert(GradeEntry(
        id: id,
        subject: subject,
        subjectLongName: subjectLongNames[subject] ?? '',
        category: GradeCategory.infer('${grade.examType} ${grade.text}'),
        title: label,
        date: parseUntisDate(grade.date),
        actualGrade: grade.grade,
        status: GradeEntryStatus.done,
        source: 'webuntis',
      ));
    }
    return next;
  }

  /// Pending questions for the app start. Result prompts only appear once a
  /// lesson of the same subject took place after the assessment (and after
  /// the last "not returned yet" answer).
  static List<GradePrompt> pendingPrompts(
    GradeBook book,
    List<UntisLesson> knownLessons,
    DateTime now,
  ) {
    final prompts = <GradePrompt>[];
    for (final entry in book.entries) {
      if (entry.status == GradeEntryStatus.awaitingEstimate &&
          !entry.date.isAfter(now)) {
        prompts.add(GradePrompt.estimate(entry));
        continue;
      }
      if (entry.status != GradeEntryStatus.awaitingResult) continue;
      final lessonAfter = knownLessons.any((lesson) {
        if (lesson.isCancelled) return false;
        if (lesson.subjectKey != entry.subject) return false;
        final start = lesson.startDateTime;
        if (!start.isAfter(entry.date) || start.isAfter(now)) return false;
        final askedAfter = entry.lastResultPromptDate;
        return askedAfter == null || lesson.date > askedAfter;
      });
      if (lessonAfter) prompts.add(GradePrompt.result(entry));
    }
    prompts.sort((a, b) => a.entry.date.compareTo(b.entry.date));
    return prompts;
  }
}

/// Formats an Austrian grade with up to two decimals (`2,35` / `2.35`).
String formatGradeValue(double value, String localeName) {
  final fixed = value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
  return localeName.startsWith('de') ? fixed.replaceAll('.', ',') : fixed;
}
