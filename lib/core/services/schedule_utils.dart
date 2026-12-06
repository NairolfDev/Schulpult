import 'package:units/core/models/untis_models.dart';

/// Rules shared by the app and the background job, so both behave the same.
abstract final class ScheduleUtils {
  /// First day to load year-long data (absences, exams, grades) from. When the
  /// reported school year has not started yet, the last 180 days are used.
  static DateTime yearFetchStart(SchoolYear year, DateTime today) {
    final day = DateTime(today.year, today.month, today.day);
    // Calendar days, not Duration: 180 × 24 h would cross a DST switch.
    return year.start.isAfter(day) ? DateTime(day.year, day.month, day.day - 180) : year.start;
  }

  /// The next day (today or later) with lessons that are not all cancelled.
  /// Today only counts while a non-cancelled lesson is still to come.
  static (DateTime, List<UntisLesson>)? nextSchoolDay(
    Iterable<UntisLesson> lessons,
    DateTime now,
  ) {
    final today = formatUntisDate(now);
    final byDate = <int, List<UntisLesson>>{};
    for (final lesson in lessons) {
      if (lesson.date < today) continue;
      byDate.putIfAbsent(lesson.date, () => []).add(lesson);
    }
    final dates = byDate.keys.toList()..sort();
    for (final date in dates) {
      final dayLessons = byDate[date]!;
      if (date == today &&
          !dayLessons.any((l) => !l.isCancelled && l.endDateTime.isAfter(now))) {
        continue;
      }
      if (dayLessons.every((l) => l.isCancelled)) continue;
      dayLessons.sort((a, b) => a.startTime.compareTo(b.startTime));
      return (parseUntisDate(date), List<UntisLesson>.unmodifiable(dayLessons));
    }
    return null;
  }

  /// Replaces the exams from [from] on with [fresh] and keeps older cached
  /// ones, so a short refresh window does not drop past exams of the year.
  static List<UntisExam> mergeExams(
    List<UntisExam> cached,
    List<UntisExam> fresh,
    DateTime from,
  ) {
    final cutoff = formatUntisDate(from);
    final merged = [
      ...cached.where((e) => e.date < cutoff),
      ...fresh,
    ]..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.startTime.compareTo(b.startTime);
      });
    return merged;
  }

  /// `{'items': [...]}` snapshot body used by the local cache.
  static Map<String, Object> itemsJson(Iterable<dynamic> items) => {
        'items': [for (final item in items) (item as dynamic).toJson()],
      };

  /// Decodes an `{'items': [...]}` snapshot; tolerant of missing/odd data.
  static List<T> decodeItems<T>(
    Map<String, dynamic>? snapshot,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final raw = snapshot?['items'];
    if (raw is! List) return <T>[];
    return raw
        .whereType<Map>()
        .map((e) => fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}
