import 'dart:math' as math;
import 'dart:ui' show Color;

import '../models/planner.dart';
import '../models/untis_models.dart';

/// Aggregated absence numbers for the current school year.
class AbsenceSummary {
  const AbsenceSummary({
    required this.unexcusedHours,
    required this.excusedHours,
    required this.openEntries,
    required this.unexcusedMinutes,
    required this.threshold,
  });

  /// Unexcused school hours (Unterrichtseinheiten) this school year.
  final int unexcusedHours;
  final int excusedHours;

  /// Absence records that still need an excuse.
  final int openEntries;
  final int unexcusedMinutes;
  final int threshold;

  int get totalHours => unexcusedHours + excusedHours;

  /// 0..1 share of the threshold (clamped).
  double get ratio =>
      threshold <= 0 ? 0 : (unexcusedHours / threshold).clamp(0.0, 1.0);

  AbsenceSeverity get severity => AbsenceSeverity.of(unexcusedHours, threshold);
}

/// Warning level for unexcused hours relative to the threshold.
enum AbsenceSeverityLevel { none, low, elevated, high, critical }

class AbsenceSeverity {
  const AbsenceSeverity(this.level, this.ratio);

  final AbsenceSeverityLevel level;
  final double ratio;

  static const _green = Color(0xFF16A34A);
  static const _yellow = Color(0xFFEAB308);
  static const _orange = Color(0xFFF97316);
  static const _red = Color(0xFFDC2626);
  static const _deepRed = Color(0xFFB91C1C);

  factory AbsenceSeverity.of(int hours, int threshold) {
    final ratio = threshold <= 0 ? 0.0 : hours / threshold;
    final AbsenceSeverityLevel level;
    if (hours <= 0) {
      level = AbsenceSeverityLevel.none;
    } else if (ratio >= 1) {
      level = AbsenceSeverityLevel.critical;
    } else if (ratio >= 0.75) {
      level = AbsenceSeverityLevel.high;
    } else if (ratio >= 0.4) {
      level = AbsenceSeverityLevel.elevated;
    } else {
      level = AbsenceSeverityLevel.low;
    }
    return AbsenceSeverity(level, ratio.clamp(0.0, 1.0).toDouble());
  }

  /// Continuous color: green → yellow → orange → red; deep red at/over 100 %.
  Color get color {
    if (level == AbsenceSeverityLevel.none) return _green;
    if (level == AbsenceSeverityLevel.critical) return _deepRed;
    final r = ratio;
    if (r < 0.4) return Color.lerp(_green, _yellow, r / 0.4)!;
    if (r < 0.75) return Color.lerp(_yellow, _orange, (r - 0.4) / 0.35)!;
    return Color.lerp(_orange, _red, (r - 0.75) / 0.25)!;
  }

  bool get isWarning =>
      level == AbsenceSeverityLevel.high || level == AbsenceSeverityLevel.critical;
  bool get isCritical => level == AbsenceSeverityLevel.critical;

  /// 0..4 for widgets/notifications.
  int get index => level.index;
}

class AbsenceStats {
  const AbsenceStats._();

  /// Counts school hours (timegrid units) covered by [absence]. A unit counts
  /// when at least half of it was missed. Without a timegrid, 50 minutes are
  /// one unit. Weekends and school [holidays] are skipped.
  static int lessonUnits(
    UntisAbsence absence,
    List<TimegridSlot> grid, {
    List<UntisHoliday> holidays = const [],
  }) {
    final startDay = parseUntisDate(absence.startDate);
    final endDay = parseUntisDate(
      absence.endDate >= absence.startDate ? absence.endDate : absence.startDate,
    );
    final startMin = parseUntisTime(absence.startTime);
    final endMin = absence.endTime > 0 ? parseUntisTime(absence.endTime) : 24 * 60;

    var units = 0;
    var day = startDay;
    var guard = 0;
    while (!day.isAfter(endDay) && guard < 400) {
      guard++;
      final isFirst = day == startDay;
      final isLast = day == endDay;
      if (day.weekday <= DateTime.friday && !holidays.any((h) => h.contains(day))) {
        final from = isFirst ? startMin : 0;
        final to = isLast ? endMin : 24 * 60;
        units += _unitsBetween(from, to, grid);
      }
      day = DateTime(day.year, day.month, day.day + 1);
    }
    return units;
  }

  static int _unitsBetween(int from, int to, List<TimegridSlot> grid) {
    if (to <= from) return 0;
    if (grid.isEmpty) {
      final minutes = math.min(to, 17 * 60) - math.max(from, 8 * 60);
      if (minutes <= 0) return 0;
      return math.max(1, (minutes / 50).round());
    }
    var units = 0;
    for (final slot in grid) {
      final s = parseUntisTime(slot.startTime);
      final e = parseUntisTime(slot.endTime);
      final overlap = math.min(to, e) - math.max(from, s);
      if (overlap > 0 && overlap * 2 >= (e - s)) units++;
    }
    return units;
  }

  static int minutes(UntisAbsence absence) {
    if (absence.endDate > absence.startDate) {
      // Multi-day: approximate with 6 units à 50 minutes per school day.
      return lessonUnits(absence, const []) * 50;
    }
    return math.max(
      0,
      parseUntisTime(absence.endTime) - parseUntisTime(absence.startTime),
    );
  }

  static AbsenceSummary summarize({
    required List<UntisAbsence> absences,
    required List<TimegridSlot> timegrid,
    required SchoolYear schoolYear,
    required int threshold,
    List<UntisHoliday> holidays = const [],
  }) {
    var unexcused = 0;
    var excused = 0;
    var open = 0;
    var unexcusedMinutes = 0;
    for (final absence in absences) {
      if (absence.startDate < schoolYear.startDate ||
          absence.startDate > schoolYear.endDate) {
        continue;
      }
      final units = lessonUnits(absence, timegrid, holidays: holidays);
      if (absence.isExcused) {
        excused += units;
      } else {
        unexcused += units;
        unexcusedMinutes += minutes(absence);
        open++;
      }
    }
    return AbsenceSummary(
      unexcusedHours: unexcused,
      excusedHours: excused,
      openEntries: open,
      unexcusedMinutes: unexcusedMinutes,
      threshold: threshold,
    );
  }
}
