import 'package:units/core/models/grades.dart';
import 'package:units/core/models/untis_models.dart';

/// CSV for spreadsheets: `;`-separated with a UTF-8 BOM, so Excel in German
/// locales opens it correctly.
abstract final class CsvExport {
  static String _cell(Object? value) {
    final text = value?.toString() ?? '';
    if (text.contains(RegExp('[;"\n\r]'))) return '"${text.replaceAll('"', '""')}"';
    return text;
  }

  static String _number(double? value, String decimal) =>
      value == null ? '' : value.toStringAsFixed(2).replaceAll('.', decimal);

  static String table(List<String> header, Iterable<List<Object?>> rows) {
    final buffer = StringBuffer('\uFEFF')..writeln(header.map(_cell).join(';'));
    for (final row in rows) {
      buffer.writeln(row.map(_cell).join(';'));
    }
    return buffer.toString();
  }

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// [header]: date, subject, category, title, estimate, result, status.
  static String grades(
    GradeBook book, {
    required List<String> header,
    required String Function(GradeEntry) category,
    required String Function(GradeEntry) status,
    String decimal = ',',
  }) {
    final entries = [...book.entries]..sort((a, b) => a.date.compareTo(b.date));
    return table(header, [
      for (final e in entries)
        [
          _date(e.date),
          e.subjectLongName.isNotEmpty ? '${e.subjectLongName} (${e.subject})' : e.subject,
          category(e),
          e.title,
          _number(e.estimatedGrade(book.keyFor(e.subject)), decimal),
          _number(e.resultGrade(book.keyFor(e.subject)), decimal),
          status(e),
        ],
    ]);
  }

  /// [header]: date, from, to, until (date), hours, reason, note, excused.
  static String absences(
    List<UntisAbsence> absences, {
    required List<String> header,
    required int Function(UntisAbsence) hours,
    required String yes,
    required String no,
  }) {
    final sorted = [...absences]..sort((a, b) => a.startDate.compareTo(b.startDate));
    return table(header, [
      for (final a in sorted)
        [
          _date(parseUntisDate(a.startDate)),
          formatUntisTime(a.startTime),
          formatUntisTime(a.endTime),
          _date(parseUntisDate(a.endDate >= a.startDate ? a.endDate : a.startDate)),
          hours(a),
          a.reason,
          a.text,
          a.isExcused ? yes : no,
        ],
    ]);
  }
}
