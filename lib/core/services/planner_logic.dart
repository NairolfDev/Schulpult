import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';

/// Pure planner rules (holidays, study plans, sorting), shared and tested.
abstract final class PlannerLogic {
  /// The holiday that contains [day], if any.
  static UntisHoliday? holidayOn(DateTime day, List<UntisHoliday> holidays) {
    for (final h in holidays) {
      if (h.contains(day)) return h;
    }
    return null;
  }

  /// The current holiday, or else the next one that starts after [today].
  static UntisHoliday? currentOrNextHoliday(DateTime today, List<UntisHoliday> holidays) {
    final d = formatUntisDate(today);
    UntisHoliday? best;
    for (final h in holidays) {
      if (h.endDate < d) continue;
      if (best == null || h.startDate < best.startDate) best = h;
    }
    return best;
  }

  /// Weekdays from [today] (inclusive) up to [until] (exclusive) that are not
  /// inside one of [holidays].
  static int schoolDaysBetween(DateTime today, DateTime until, List<UntisHoliday> holidays) {
    var day = DateTime(today.year, today.month, today.day);
    final end = DateTime(until.year, until.month, until.day);
    var count = 0;
    var guard = 0;
    while (day.isBefore(end) && guard < 800) {
      guard++;
      if (day.weekday <= DateTime.friday && holidayOn(day, holidays) == null) count++;
      day = DateTime(day.year, day.month, day.day + 1);
    }
    return count;
  }

  /// Days (offsets from [today]) for [sessions] study sessions before [exam]:
  /// spread evenly, the last one on the day before the exam.
  static List<DateTime> studyDays(DateTime today, DateTime exam, {int sessions = 4}) {
    final start = DateTime(today.year, today.month, today.day);
    final examDay = DateTime(exam.year, exam.month, exam.day);
    final days = examDay.difference(start).inDays;
    if (days <= 0) return const [];
    final n = sessions.clamp(1, days);
    final result = <DateTime>[];
    for (var i = 0; i < n; i++) {
      final offset = ((i + 1) * days / n).floor() - 1;
      final day = DateTime(start.year, start.month, start.day + offset);
      if (result.isEmpty || result.last != day) result.add(day);
    }
    return result;
  }

  /// To-dos that prepare for [exam]. [title] builds the text of step i of n.
  static List<TodoItem> studyPlan({
    required UntisExam exam,
    required DateTime today,
    required String Function(int step, int total) title,
    required String Function() newId,
    int sessions = 4,
  }) {
    final days = studyDays(today, parseUntisDate(exam.date), sessions: sessions);
    return [
      for (var i = 0; i < days.length; i++)
        TodoItem(
          id: newId(),
          title: title(i + 1, days.length),
          subject: exam.subject,
          due: days[i],
          note: exam.text,
          examId: exam.id,
          createdAt: today,
        ),
    ];
  }

  /// Open to-dos first (overdue, then by due date, undated last), then done
  /// ones, most recently finished first.
  static List<TodoItem> sortTodos(Iterable<TodoItem> todos) {
    final list = todos.toList();
    list.sort((a, b) {
      if (a.done != b.done) return a.done ? 1 : -1;
      if (a.done) {
        return (b.doneAt ?? b.createdAt).compareTo(a.doneAt ?? a.createdAt);
      }
      final ad = a.due, bd = b.due;
      if (ad != null && bd != null) {
        final c = ad.compareTo(bd);
        if (c != 0) return c;
      } else if (ad != null) {
        return -1;
      } else if (bd != null) {
        return 1;
      }
      return a.createdAt.compareTo(b.createdAt);
    });
    return list;
  }
}
