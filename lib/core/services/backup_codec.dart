import 'dart:convert';

import 'package:units/core/models/grades.dart';
import 'package:units/core/models/planner.dart';

/// What a backup file contained.
class BackupContents {
  const BackupContents({this.gradeBook, this.planner});

  final GradeBook? gradeBook;
  final PlannerData? planner;

  int get itemCount =>
      (gradeBook?.entries.length ?? 0) +
      (planner?.todos.length ?? 0) +
      (planner?.notes.length ?? 0);
}

/// Device-only data (grade book, planner, notes) as one JSON file. Also reads
/// the grades-only export of earlier versions.
abstract final class BackupCodec {
  static const format = 'units-backup';
  static const version = 2;

  static String encode({required GradeBook gradeBook, required PlannerData planner, DateTime? now}) =>
      const JsonEncoder.withIndent('  ').convert({
        'format': format,
        'version': version,
        if (now != null) 'exportedAt': now.toIso8601String(),
        'gradeBook': gradeBook.toJson(),
        'planner': planner.toJson(),
      });

  /// Throws [FormatException] for anything that is not a Schulpult backup.
  static BackupContents decode(String raw) {
    final Object? decoded = jsonDecode(raw.trim().replaceFirst('\uFEFF', ''));
    if (decoded is! Map) throw const FormatException('not an object');
    GradeBook? book;
    PlannerData? planner;
    final rawBook = decoded['gradeBook'] is Map
        ? decoded['gradeBook']
        : (decoded['entries'] is List ? decoded : null);
    if (rawBook is Map) {
      if (rawBook['entries'] is! List) throw const FormatException('no entries');
      book = GradeBook.fromJson(Map<String, dynamic>.from(rawBook));
    }
    final rawPlanner = decoded['planner'];
    if (rawPlanner is Map) planner = PlannerData.fromJson(Map<String, dynamic>.from(rawPlanner));
    if (book == null && planner == null) throw const FormatException('empty');
    return BackupContents(gradeBook: book, planner: planner);
  }

  /// Imported entries win; settings of [current] are kept unless the backup
  /// has them.
  static GradeBook mergeGrades(GradeBook current, GradeBook imported) {
    var book = current;
    for (final entry in imported.entries) {
      book = book.upsert(entry);
    }
    return book.copyWith(
      gradeKey: imported.gradeKey,
      defaultWeights: imported.defaultWeights,
      subjectWeights: {...book.subjectWeights, ...imported.subjectWeights},
      subjectGradeKeys: {...book.subjectGradeKeys, ...imported.subjectGradeKeys},
      dismissedExamIds: {...book.dismissedExamIds, ...imported.dismissedExamIds},
      targetGrades: {...book.targetGrades, ...imported.targetGrades},
    );
  }

  static PlannerData mergePlanner(PlannerData current, PlannerData imported) {
    final todos = {for (final t in current.todos) t.id: t};
    for (final t in imported.todos) {
      todos[t.id] = t;
    }
    return PlannerData(
      todos: todos.values.toList(),
      notes: {...current.notes, ...imported.notes},
      homeworkDone: {...current.homeworkDone, ...imported.homeworkDone},
    );
  }
}
