import 'dart:math' as math;

import '../models/untis_models.dart';

class CurrentLessonStatus {
  const CurrentLessonStatus({
    this.currentLesson,
    this.nextLesson,
    this.remainingMinutes,
    this.minutesUntilNext,
    this.progress = 0.0,
    this.isSchoolOver = false,
    this.isInBreak = false,
  });

  final UntisLesson? currentLesson;
  final UntisLesson? nextLesson;
  final int? remainingMinutes;
  final int? minutesUntilNext;
  final double progress;
  final bool isSchoolOver;
  final bool isInBreak;
}

class FreeRoomResult {
  const FreeRoomResult({
    required this.room,
    this.freeUntilHhmm,
  });

  final UntisEntity room;

  /// Next occupied start time in `HHMM` format, or `null` if free for the rest of the day.
  final int? freeUntilHhmm;
}

class TeacherLocation {
  const TeacherLocation({
    required this.teacher,
    this.currentLesson,
    this.nextLesson,
  });

  final UntisEntity teacher;
  final UntisLesson? currentLesson;
  final UntisLesson? nextLesson;
}

enum TimetableChangeType {
  cancelled,
  substituted,
  roomChanged,
}

class TimetableChange {
  const TimetableChange({
    required this.lesson,
    required this.type,
    required this.summary,
  });

  final UntisLesson lesson;
  final TimetableChangeType type;
  final String summary;
}

class DailyAbsenceGroup {
  const DailyAbsenceGroup({
    required this.date,
    required this.items,
    required this.schoolHours,
    required this.totalMinutes,
    required this.combinedReason,
    required this.allExcused,
    required this.anyOpen,
  });

  final DateTime date;
  final List<UntisAbsence> items;
  final int schoolHours;
  final int totalMinutes;
  final String combinedReason;
  final bool allExcused;
  final bool anyOpen;

  /// Earliest excuse deadline of the open entries (server value if WebUntis
  /// sends one, otherwise [defaultDays] after the absence). Null if all excused.
  DateTime? openDeadline({int defaultDays = 7}) {
    DateTime? earliest;
    for (final a in items.where((a) => !a.isExcused)) {
      final d = TimetableAnalyzer.computeAbsenceDeadline(a, defaultDays: defaultDays);
      final day = DateTime(d.year, d.month, d.day);
      if (earliest == null || day.isBefore(earliest)) earliest = day;
    }
    return earliest;
  }

  /// Excuse states reported by WebUntis (e.g. "entsch."), without duplicates.
  String get excuseStatuses => items
      .map((a) => a.excuseStatus.trim())
      .where((s) => s.isNotEmpty)
      .toSet()
      .join(', ');

  String get formattedDuration {
    final hours = totalMinutes ~/ 60;
    final mins = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$hours:$mins';
  }
}

class TimetableAnalyzer {
  const TimetableAnalyzer._();

  static CurrentLessonStatus resolveCurrentStatus(
    List<UntisLesson> todayLessons,
    DateTime now,
  ) {
    final active = _sortedActiveLessons(todayLessons);
    if (active.isEmpty) {
      return const CurrentLessonStatus();
    }

    final nowMin = now.hour * 60 + now.minute;

    UntisLesson? current;
    for (final lesson in active) {
      final startMin = parseUntisTime(lesson.startTime);
      final endMin = parseUntisTime(lesson.endTime);
      if (startMin <= nowMin && nowMin < endMin) {
        current = lesson;
        break;
      }
    }

    if (current != null) {
      final startMin = parseUntisTime(current.startTime);
      final endMin = parseUntisTime(current.endTime);
      final duration = endMin - startMin;
      // Seconds precision keeps the progress bar moving smoothly.
      final nowExact = nowMin + now.second / 60.0;
      final progress = duration <= 0
          ? 1.0
          : ((nowExact - startMin) / duration).clamp(0.0, 1.0);
      final next = _firstStartingAtOrAfter(active, endMin);

      return CurrentLessonStatus(
        currentLesson: current,
        nextLesson: next,
        remainingMinutes: (endMin - nowExact).ceil(),
        minutesUntilNext:
            next != null ? parseUntisTime(next.startTime) - nowMin : null,
        progress: progress,
        isSchoolOver: false,
        isInBreak: false,
      );
    }

    final next = _firstStartingAfter(active, nowMin);
    if (next != null) {
      final hasEndedLesson =
          active.any((lesson) => parseUntisTime(lesson.endTime) <= nowMin);
      return CurrentLessonStatus(
        nextLesson: next,
        minutesUntilNext: parseUntisTime(next.startTime) - nowMin,
        progress: 0.0,
        isSchoolOver: false,
        isInBreak: hasEndedLesson,
      );
    }

    return const CurrentLessonStatus(
      progress: 0.0,
      isSchoolOver: true,
      isInBreak: false,
    );
  }

  static List<FreeRoomResult> findFreeRooms({
    required List<UntisEntity> allRooms,
    required List<UntisLesson> dayLessons,
    required List<TimegridSlot> timegrid,
    required DateTime at,
  }) {
    final active = _sortedActiveLessons(dayLessons);
    final atMin = at.hour * 60 + at.minute;

    TimegridSlot? currentSlot;
    for (final slot in timegrid) {
      final slotStart = parseUntisTime(slot.startTime);
      final slotEnd = parseUntisTime(slot.endTime);
      if (slotStart <= atMin && atMin < slotEnd) {
        currentSlot = slot;
        break;
      }
    }

    final slotStartMin =
        currentSlot != null ? parseUntisTime(currentSlot.startTime) : null;
    final slotEndMin =
        currentSlot != null ? parseUntisTime(currentSlot.endTime) : null;

    final results = <FreeRoomResult>[];
    for (final room in allRooms) {
      final roomLessons = active
          .where((lesson) => lesson.rooms.any((r) => _sameEntity(r, room)))
          .toList(growable: false);

      final isOccupiedNow = roomLessons.any((lesson) {
        final startMin = parseUntisTime(lesson.startTime);
        final endMin = parseUntisTime(lesson.endTime);
        if (startMin <= atMin && atMin < endMin) {
          return true;
        }
        if (slotStartMin != null && slotEndMin != null) {
          return startMin < slotEndMin && endMin > slotStartMin;
        }
        return false;
      });

      if (isOccupiedNow) {
        continue;
      }

      UntisLesson? nextRoomLesson;
      for (final lesson in roomLessons) {
        if (parseUntisTime(lesson.startTime) > atMin) {
          nextRoomLesson = lesson;
          break;
        }
      }

      results.add(
        FreeRoomResult(
          room: room,
          freeUntilHhmm: nextRoomLesson?.startTime,
        ),
      );
    }

    results.sort((a, b) {
      if (a.freeUntilHhmm == null && b.freeUntilHhmm != null) return -1;
      if (a.freeUntilHhmm != null && b.freeUntilHhmm == null) return 1;
      if (a.freeUntilHhmm != null && b.freeUntilHhmm != null) {
        final cmp = b.freeUntilHhmm!.compareTo(a.freeUntilHhmm!);
        if (cmp != 0) return cmp;
      }
      return a.room.name.compareTo(b.room.name);
    });

    return results;
  }

  static TeacherLocation findTeacher({
    required UntisEntity teacher,
    required List<UntisLesson> dayLessons,
    required DateTime at,
  }) {
    final teacherLessons = _sortedActiveLessons(dayLessons)
        .where(
          (lesson) => lesson.teachers.any((t) => _sameEntity(t, teacher)),
        )
        .toList(growable: false);

    final atMin = at.hour * 60 + at.minute;

    UntisLesson? current;
    for (final lesson in teacherLessons) {
      final startMin = parseUntisTime(lesson.startTime);
      final endMin = parseUntisTime(lesson.endTime);
      if (startMin <= atMin && atMin < endMin) {
        current = lesson;
        break;
      }
    }

    final next = current != null
        ? _firstStartingAtOrAfter(
            teacherLessons,
            parseUntisTime(current.endTime),
          )
        : _firstStartingAfter(teacherLessons, atMin);

    return TeacherLocation(
      teacher: teacher,
      currentLesson: current,
      nextLesson: next,
    );
  }

  static List<TimetableChange> diffLessons(
    List<UntisLesson> previous,
    List<UntisLesson> current,
  ) {
    final prevById = <int, UntisLesson>{
      for (final lesson in previous) lesson.id: lesson,
    };
    final currById = <int, UntisLesson>{
      for (final lesson in current) lesson.id: lesson,
    };

    final changes = <TimetableChange>[];

    for (final curr in current) {
      final prev = prevById[curr.id];
      final label = _lessonLabel(curr);
      final timeRange =
          '${formatUntisTime(curr.startTime)}-${formatUntisTime(curr.endTime)}';

      if (prev == null) {
        if (curr.isCancelled) {
          changes.add(
            TimetableChange(
              lesson: curr,
              type: TimetableChangeType.cancelled,
              summary: '$label entfällt ($timeRange)',
            ),
          );
        } else if (curr.isIrregular ||
            (curr.substText != null && curr.substText!.isNotEmpty)) {
          changes.add(
            TimetableChange(
              lesson: curr,
              type: TimetableChangeType.substituted,
              summary: _substitutionSummary(curr, label, timeRange, null),
            ),
          );
        }
        continue;
      }

      if (!prev.isCancelled && curr.isCancelled) {
        changes.add(
          TimetableChange(
            lesson: curr,
            type: TimetableChangeType.cancelled,
            summary: '$label entfällt ($timeRange)',
          ),
        );
        continue;
      }

      if (curr.isCancelled) {
        continue;
      }

      final teacherChanged = !_sameEntityList(prev.teachers, curr.teachers);
      final subjectChanged = !_sameEntityList(prev.subjects, curr.subjects);
      final becameIrregular = !prev.isIrregular && curr.isIrregular;

      if (teacherChanged || becameIrregular || subjectChanged) {
        changes.add(
          TimetableChange(
            lesson: curr,
            type: TimetableChangeType.substituted,
            summary: _substitutionSummary(curr, label, timeRange, prev),
          ),
        );
      }

      final roomChanged = !_sameEntityList(prev.rooms, curr.rooms);
      if (roomChanged) {
        final oldRooms = _formatEntities(prev.rooms);
        final newRooms = _formatEntities(curr.rooms);
        final roomDetail = oldRooms.isNotEmpty && newRooms.isNotEmpty
            ? '$oldRooms -> $newRooms'
            : newRooms.isNotEmpty
                ? 'neu $newRooms'
                : 'Raum entfernt';
        changes.add(
          TimetableChange(
            lesson: curr,
            type: TimetableChangeType.roomChanged,
            summary: '$label: Raumänderung $roomDetail ($timeRange)',
          ),
        );
      }
    }

    for (final prev in previous) {
      if (!prev.isCancelled && !currById.containsKey(prev.id)) {
        final label = _lessonLabel(prev);
        final timeRange =
            '${formatUntisTime(prev.startTime)}-${formatUntisTime(prev.endTime)}';
        changes.add(
          TimetableChange(
            lesson: prev,
            type: TimetableChangeType.cancelled,
            summary: '$label entfällt ($timeRange)',
          ),
        );
      }
    }

    return changes;
  }

  static DateTime computeAbsenceDeadline(
    UntisAbsence absence, {
    int defaultDays = 7,
  }) {
    if (absence.deadline != null) {
      return absence.deadline!;
    }
    final rawDate = absence.endDate > 0 ? absence.endDate : absence.startDate;
    final baseDate = parseUntisDate(rawDate);
    return DateTime(baseDate.year, baseDate.month, baseDate.day + defaultDays);
  }

  static List<DailyAbsenceGroup> groupAbsencesByDay(
    List<UntisAbsence> absences,
  ) {
    if (absences.isEmpty) return const [];

    final byDay = <DateTime, List<UntisAbsence>>{};
    for (final absence in absences) {
      final parsed = parseUntisDate(absence.startDate);
      final dayKey = DateTime(parsed.year, parsed.month, parsed.day);
      byDay.putIfAbsent(dayKey, () => []).add(absence);
    }

    final sortedDates = byDay.keys.toList()..sort();
    return sortedDates.map((day) {
      final items = List<UntisAbsence>.from(byDay[day]!)
        ..sort((a, b) {
          final startCmp = a.startTime.compareTo(b.startTime);
          if (startCmp != 0) return startCmp;
          final endCmp = a.endTime.compareTo(b.endTime);
          if (endCmp != 0) return endCmp;
          return a.id.compareTo(b.id);
        });

      var schoolHours = 0;
      var totalMinutes = 0;
      final reasons = <String>[];
      final seenReasons = <String>{};

      for (final item in items) {
        final minutes = math.max(
          0,
          parseUntisTime(item.endTime) - parseUntisTime(item.startTime),
        );
        totalMinutes += minutes;
        schoolHours += minutes > 0 ? (minutes / 50).round().clamp(1, 14) : 1;

        final reasonText = item.reason.trim();
        final noteText = item.text.trim();
        final candidate = reasonText.isNotEmpty ? reasonText : noteText;
        if (candidate.isNotEmpty && seenReasons.add(candidate)) {
          reasons.add(candidate);
        }
      }

      return DailyAbsenceGroup(
        date: day,
        items: List<UntisAbsence>.unmodifiable(items),
        schoolHours: schoolHours,
        totalMinutes: totalMinutes,
        combinedReason: reasons.join(', '),
        allExcused: items.every((a) => a.isExcused),
        anyOpen: items.any((a) => !a.isExcused),
      );
    }).toList(growable: false);
  }

  /// Joins back-to-back periods of the same lesson (same subject, teachers,
  /// rooms, classes, status and texts) into one block, e.g. a double period.
  /// Periods separated by more than [maxGapMinutes] stay separate.
  static List<UntisLesson> mergeConsecutiveLessons(
    List<UntisLesson> lessons, {
    int maxGapMinutes = 15,
  }) {
    if (lessons.length < 2) return lessons;
    final sorted = List<UntisLesson>.from(lessons)
      ..sort((a, b) {
        final dateCmp = a.date.compareTo(b.date);
        if (dateCmp != 0) return dateCmp;
        final startCmp = a.startTime.compareTo(b.startTime);
        if (startCmp != 0) return startCmp;
        final endCmp = a.endTime.compareTo(b.endTime);
        if (endCmp != 0) return endCmp;
        return a.id.compareTo(b.id);
      });

    final result = <UntisLesson>[];
    for (final lesson in sorted) {
      // Try to extend any block of the same day that ends right before.
      var merged = false;
      for (var i = result.length - 1; i >= 0; i--) {
        final candidate = result[i];
        if (candidate.date != lesson.date) break;
        final gap = lesson.startMinutes - candidate.endMinutes;
        if (gap < 0 || gap > maxGapMinutes) continue;
        if (!_canMerge(candidate, lesson)) continue;
        final parts = candidate.partIds.isNotEmpty
            ? [...candidate.partIds, lesson.id]
            : [candidate.id, lesson.id];
        result[i] = candidate.copyWith(endTime: lesson.endTime, partIds: parts);
        merged = true;
        break;
      }
      if (!merged) result.add(lesson);
    }
    return result;
  }

  static bool _canMerge(UntisLesson a, UntisLesson b) {
    String norm(String? value) => value?.trim() ?? '';
    return a.code == b.code &&
        a.lstype == b.lstype &&
        norm(a.substText) == norm(b.substText) &&
        norm(a.info) == norm(b.info) &&
        norm(a.studentGroup) == norm(b.studentGroup) &&
        _sameEntityList(a.subjects, b.subjects) &&
        _sameEntityList(a.teachers, b.teachers) &&
        _sameEntityList(a.rooms, b.rooms) &&
        _sameEntityList(a.classes, b.classes) &&
        (a.subjects.isNotEmpty || norm(a.lessonText) == norm(b.lessonText));
  }

  /// Timegrid period numbers covered by [lesson] (e.g. `[3, 4]`).
  static List<int> periodNumbers(UntisLesson lesson, List<TimegridSlot> grid) {
    final start = lesson.startMinutes;
    final end = lesson.endMinutes;
    final result = <int>[];
    for (var i = 0; i < grid.length; i++) {
      final slotStart = parseUntisTime(grid[i].startTime);
      final slotEnd = parseUntisTime(grid[i].endTime);
      final overlap = math.min(end, slotEnd) - math.max(start, slotStart);
      if (overlap > (slotEnd - slotStart) / 2) {
        result.add(int.tryParse(grid[i].name) ?? (i + 1));
      }
    }
    return result;
  }

  static List<UntisLesson> _sortedActiveLessons(List<UntisLesson> lessons) {
    final active = lessons.where((l) => !l.isCancelled).toList(growable: false);
    active.sort((a, b) {
      final dateCmp = a.date.compareTo(b.date);
      if (dateCmp != 0) return dateCmp;
      final startCmp = a.startTime.compareTo(b.startTime);
      if (startCmp != 0) return startCmp;
      final endCmp = a.endTime.compareTo(b.endTime);
      if (endCmp != 0) return endCmp;
      return a.id.compareTo(b.id);
    });
    return active;
  }

  static UntisLesson? _firstStartingAtOrAfter(
    List<UntisLesson> sortedLessons,
    int minutesSinceMidnight,
  ) {
    for (final lesson in sortedLessons) {
      if (parseUntisTime(lesson.startTime) >= minutesSinceMidnight) {
        return lesson;
      }
    }
    return null;
  }

  static UntisLesson? _firstStartingAfter(
    List<UntisLesson> sortedLessons,
    int minutesSinceMidnight,
  ) {
    for (final lesson in sortedLessons) {
      if (parseUntisTime(lesson.startTime) > minutesSinceMidnight) {
        return lesson;
      }
    }
    return null;
  }

  static bool _sameEntity(UntisEntity a, UntisEntity b) {
    if (a.id != 0 && b.id != 0) {
      return a.id == b.id;
    }
    return a.name == b.name;
  }

  static bool _sameEntityList(List<UntisEntity> a, List<UntisEntity> b) {
    if (a.length != b.length) return false;
    final keysA = a.map(_entityKey).toList()..sort();
    final keysB = b.map(_entityKey).toList()..sort();
    for (var i = 0; i < keysA.length; i++) {
      if (keysA[i] != keysB[i]) return false;
    }
    return true;
  }

  static String _entityKey(UntisEntity entity) {
    return entity.id != 0 ? 'id:${entity.id}' : 'name:${entity.name}';
  }

  static String _lessonLabel(UntisLesson lesson) {
    if (lesson.subjects.isNotEmpty) {
      return lesson.subjects.map((s) => s.name).join('/');
    }
    if (lesson.lessonText != null && lesson.lessonText!.isNotEmpty) {
      return lesson.lessonText!;
    }
    return 'Stunde';
  }

  static String _formatEntities(List<UntisEntity> entities) {
    return entities
        .map((e) => e.name.isNotEmpty ? e.name : e.longName)
        .where((s) => s.isNotEmpty)
        .join(', ');
  }

  static String _substitutionSummary(
    UntisLesson curr,
    String label,
    String timeRange,
    UntisLesson? prev,
  ) {
    final newTeachers = _formatEntities(curr.teachers);
    if (prev != null && !_sameEntityList(prev.teachers, curr.teachers)) {
      final oldTeachers = _formatEntities(prev.teachers);
      if (newTeachers.isNotEmpty && oldTeachers.isNotEmpty) {
        return '$label: Vertretung durch $newTeachers statt $oldTeachers ($timeRange)';
      }
      if (newTeachers.isNotEmpty) {
        return '$label: Vertretung durch $newTeachers ($timeRange)';
      }
    }
    if (curr.substText != null && curr.substText!.isNotEmpty) {
      return '$label: ${curr.substText} ($timeRange)';
    }
    return '$label: Änderung/Vertretung ($timeRange)';
  }
}
