import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/timetable/lesson_style.dart';
import 'package:units/l10n/l10n.dart';

/// Callback with the lesson and its on-screen rectangle (for popovers).
typedef LessonTapCallback = void Function(UntisLesson lesson, Rect rect);

/// Options shared by grid and day list.
class TimetableDisplayOptions {
  const TimetableDisplayOptions({
    this.dimPast = true,
    this.showPeriodNumbers = false,
    this.longTeacherNames = false,
    this.webUntisColors,
    this.homeworkKeys = const {},
    this.examKeys = const {},
    this.noteKeys = const {},
  });

  final bool dimPast;
  final bool showPeriodNumbers;
  final bool longTeacherNames;
  final Map<String, String>? webUntisColors;

  /// `date:subject` keys of lessons with homework due.
  final Set<String> homeworkKeys;

  /// `date:subject` keys of lessons with an exam (in addition to `lstype`).
  final Set<String> examKeys;

  /// [NoteKeys.lesson] keys of lessons with a private note.
  final Set<String> noteKeys;

  static String keyOf(int date, String subject) => '$date:$subject';
}

/// Compact week grid: fixed day header, time axis, absolutely positioned
/// lesson blocks. Columns flex to the available width (no horizontal scroll).
class WeekGrid extends StatelessWidget {
  const WeekGrid({
    super.key,
    required this.monday,
    required this.lessons,
    required this.timegrid,
    required this.options,
    this.onLessonTap,
    this.onLessonSecondary,
    this.loading = false,
    this.scrollController,
  });

  final DateTime monday;

  /// Display lessons (already merged if wanted).
  final List<UntisLesson> lessons;
  final List<TimegridSlot> timegrid;
  final TimetableDisplayOptions options;
  final LessonTapCallback? onLessonTap;
  final LessonTapCallback? onLessonSecondary;
  final bool loading;
  final ScrollController? scrollController;

  int get _dayCount {
    final saturday = formatUntisDate(monday.add(const Duration(days: 5)));
    return lessons.any((l) => l.date == saturday) ? 6 : 5;
  }

  @override
  Widget build(BuildContext context) {
    final now = NowScope.of(context);
    final compact = context.windowSize == WindowSize.compact;
    final axisWidth = compact ? 38.0 : 54.0;
    final baseMinuteHeight = compact ? 1.12 : 1.3;
    final days = [
      for (var i = 0; i < _dayCount; i++)
        DateTime(monday.year, monday.month, monday.day + i),
    ];

    var startMin = 8 * 60;
    var endMin = 16 * 60;
    if (timegrid.isNotEmpty) {
      startMin = timegrid
          .map((s) => parseUntisTime(s.startTime))
          .reduce(math.min);
      endMin = timegrid.map((s) => parseUntisTime(s.endTime)).reduce(math.max);
    }
    if (lessons.isNotEmpty) {
      startMin = math.min(
        startMin,
        lessons.map((l) => l.startMinutes).reduce(math.min),
      );
      endMin = math.max(
        endMin,
        lessons.map((l) => l.endMinutes).reduce(math.max),
      );
    }
    if (timegrid.isEmpty && lessons.isNotEmpty) {
      // Without a timegrid only show the hours with lessons.
      startMin = lessons.map((l) => l.startMinutes).reduce(math.min);
      endMin = lessons.map((l) => l.endMinutes).reduce(math.max);
    }
    startMin = (startMin ~/ 15) * 15;
    endMin = ((endMin + 14) ~/ 15) * 15;

    final byDay = <int, List<UntisLesson>>{};
    for (final lesson in lessons) {
      byDay.putIfAbsent(lesson.date, () => []).add(lesson);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DayHeaderRow(
          days: days,
          axisWidth: axisWidth,
          now: now,
          lessons: byDay,
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, constraints) {
          // Wide windows stretch the day to the window height (up to 2.2 px per minute).
          final minuteHeight = compact || !constraints.hasBoundedHeight
              ? baseMinuteHeight
              : math.max(baseMinuteHeight, math.min(2.2, (constraints.maxHeight - 32) / (endMin - startMin)));
          final totalHeight = (endMin - startMin) * minuteHeight + 8;
          return SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.only(bottom: 24),
            child: SizedBox(
              height: totalHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: axisWidth,
                    child: CustomPaint(
                      painter: _AxisPainter(
                        timegrid: timegrid,
                        startMin: startMin,
                        endMin: endMin,
                        minuteHeight: minuteHeight,
                        showPeriodNumbers: options.showPeriodNumbers,
                        textColor: context.colors.textTertiary,
                        lineColor: context.colors.border,
                        compact: compact,
                      ),
                    ),
                  ),
                  for (final day in days)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: _DayColumn(
                          day: day,
                          lessons: byDay[formatUntisDate(day)] ?? const [],
                          timegrid: timegrid,
                          startMin: startMin,
                          minuteHeight: minuteHeight,
                          now: now,
                          options: options,
                          loading: loading,
                          compact: compact,
                          onLessonTap: onLessonTap,
                          onLessonSecondary: onLessonSecondary,
                        ),
                      ),
                    ),
                  SizedBox(width: compact ? 4 : 8),
                ],
              ),
            ),
          );
          }),
        ),
      ],
    );
  }
}

class _DayHeaderRow extends StatelessWidget {
  const _DayHeaderRow({
    required this.days,
    required this.axisWidth,
    required this.now,
    required this.lessons,
  });

  final List<DateTime> days;
  final double axisWidth;
  final DateTime now;
  final Map<int, List<UntisLesson>> lessons;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dates = Dates.of(context);
    final today = DateTime(now.year, now.month, now.day);
    return Container(
      padding: const EdgeInsets.only(bottom: 6, top: 2),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.border)),
      ),
      child: Row(
        children: [
          SizedBox(width: axisWidth),
          for (final day in days)
            Expanded(
              child: Builder(
                builder: (context) {
                  final isToday = day == today;
                  final isPast = day.isBefore(today);
                  final dayLessons = lessons[formatUntisDate(day)] ?? const [];
                  final hasExam = dayLessons.any((l) => l.isExam);
                  final allCancelled =
                      dayLessons.isNotEmpty &&
                      dayLessons.every((l) => l.isCancelled);
                  return Opacity(
                    opacity: isPast ? 0.5 : 1,
                    child: Column(
                      children: [
                        Text(
                          dates.weekdayShort(day).toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                            color: isToday
                                ? colors.accent
                                : colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isToday ? colors.accent : Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            dates.dayMonth(day),
                            style: tabularStyle(
                              TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: isToday
                                    ? colors.onAccent
                                    : colors.textPrimary,
                                decoration: allCancelled
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        SizedBox(
                          height: 5,
                          child: hasExam
                              ? Container(
                                  width: 5,
                                  decoration: BoxDecoration(
                                    color: colors.statusExam,
                                    shape: BoxShape.circle,
                                  ),
                                )
                              : null,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _AxisPainter extends CustomPainter {
  _AxisPainter({
    required this.timegrid,
    required this.startMin,
    required this.endMin,
    required this.minuteHeight,
    required this.showPeriodNumbers,
    required this.textColor,
    required this.lineColor,
    required this.compact,
  });

  final List<TimegridSlot> timegrid;
  final int startMin;
  final int endMin;
  final double minuteHeight;
  final bool showPeriodNumbers;
  final Color textColor;
  final Color lineColor;
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    void label(
      String text,
      double y, {
      bool bold = false,
      double fontSize = 10.5,
    }) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: textColor,
            fontSize: fontSize,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: width);
      painter.paint(canvas, Offset((width - painter.width) / 2, y));
    }

    if (timegrid.isEmpty) {
      for (var m = ((startMin + 59) ~/ 60) * 60; m < endMin; m += 60) {
        label(
          '${(m ~/ 60).toString().padLeft(2, '0')}:00',
          (m - startMin) * minuteHeight + 2,
        );
      }
      return;
    }
    for (var i = 0; i < timegrid.length; i++) {
      final slot = timegrid[i];
      final y = (parseUntisTime(slot.startTime) - startMin) * minuteHeight + 2;
      if (showPeriodNumbers) {
        final name = slot.name.isNotEmpty && slot.name.length <= 3
            ? slot.name
            : '${i + 1}';
        label(name, y, bold: true, fontSize: 13);
        label(
          formatUntisTime(slot.startTime),
          y + 16,
          fontSize: compact ? 9 : 10,
        );
      } else {
        label(formatUntisTime(slot.startTime), y);
        // The end time only adds information before a break (or at the end
        // of the day); otherwise it equals the next start label.
        final endsBeforeBreak = i == timegrid.length - 1 ||
            parseUntisTime(timegrid[i + 1].startTime) -
                    parseUntisTime(slot.endTime) >=
                5;
        if (!compact && endsBeforeBreak) {
          label(
            formatUntisTime(slot.endTime),
            (parseUntisTime(slot.endTime) - startMin) * minuteHeight - 14,
            fontSize: 9.5,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_AxisPainter old) =>
      old.timegrid != timegrid ||
      old.startMin != startMin ||
      old.endMin != endMin ||
      old.minuteHeight != minuteHeight ||
      old.showPeriodNumbers != showPeriodNumbers ||
      old.textColor != textColor;
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.lessons,
    required this.timegrid,
    required this.startMin,
    required this.minuteHeight,
    required this.now,
    required this.options,
    required this.loading,
    required this.compact,
    this.onLessonTap,
    this.onLessonSecondary,
  });

  final DateTime day;
  final List<UntisLesson> lessons;
  final List<TimegridSlot> timegrid;
  final int startMin;
  final double minuteHeight;
  final DateTime now;
  final TimetableDisplayOptions options;
  final bool loading;
  final bool compact;
  final LessonTapCallback? onLessonTap;
  final LessonTapCallback? onLessonSecondary;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final today = DateTime(now.year, now.month, now.day);
    final isToday = day == today;
    final lanes = _assignLanes(lessons);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Slot bands.
            for (final slot in timegrid)
              Positioned(
                top: (parseUntisTime(slot.startTime) - startMin) * minuteHeight,
                height:
                    (parseUntisTime(slot.endTime) -
                        parseUntisTime(slot.startTime)) *
                    minuteHeight,
                left: 0,
                right: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: isToday
                        ? colors.accent.withValues(alpha: 0.04)
                        : colors.surfaceNested.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            if (loading && lessons.isEmpty)
              for (final slot in timegrid.take(6))
                Positioned(
                  top:
                      (parseUntisTime(slot.startTime) - startMin) *
                          minuteHeight +
                      2,
                  height:
                      (parseUntisTime(slot.endTime) -
                              parseUntisTime(slot.startTime)) *
                          minuteHeight -
                      4,
                  left: 2,
                  right: 2,
                  child: const SkeletonBox(radius: 10),
                ),
            for (final lesson in lessons)
              Builder(
                builder: (context) {
                  final lane = lanes[lesson]!;
                  final laneWidth = width / lane.$2;
                  return Positioned(
                    key: ValueKey(
                      '${lesson.id}-${lesson.date}-${lesson.startTime}',
                    ),
                    top: (lesson.startMinutes - startMin) * minuteHeight + 1,
                    height: math.max(
                      18,
                      lesson.durationMinutes * minuteHeight - 2,
                    ),
                    left: laneWidth * lane.$1 + 1,
                    width: laneWidth - 2,
                    child: LessonBlock(
                      lesson: lesson,
                      now: now,
                      options: options,
                      compact: compact,
                      onTap: onLessonTap,
                      onSecondary: onLessonSecondary,
                    ),
                  );
                },
              ),
            if (isToday)
              _NowLine(
                now: now,
                startMin: startMin,
                minuteHeight: minuteHeight,
              ),
          ],
        );
      },
    );
  }

  /// Greedy lane assignment for overlapping lessons: (lane, laneCount).
  static Map<UntisLesson, (int, int)> _assignLanes(List<UntisLesson> lessons) {
    final sorted = [...lessons]
      ..sort((a, b) {
        final s = a.startMinutes.compareTo(b.startMinutes);
        return s != 0 ? s : b.durationMinutes.compareTo(a.durationMinutes);
      });
    final result = <UntisLesson, (int, int)>{};
    var cluster = <UntisLesson>[];
    var clusterEnd = -1;
    final laneEnds = <int>[];

    void flush() {
      final count = math.max(1, laneEnds.length);
      for (final l in cluster) {
        result[l] = (result[l]!.$1, count);
      }
      cluster = [];
      laneEnds.clear();
    }

    for (final lesson in sorted) {
      if (lesson.startMinutes >= clusterEnd && cluster.isNotEmpty) flush();
      var lane = laneEnds.indexWhere((end) => end <= lesson.startMinutes);
      if (lane == -1) {
        lane = laneEnds.length;
        laneEnds.add(lesson.endMinutes);
      } else {
        laneEnds[lane] = lesson.endMinutes;
      }
      result[lesson] = (lane, 1);
      cluster.add(lesson);
      clusterEnd = math.max(clusterEnd, lesson.endMinutes);
    }
    if (cluster.isNotEmpty) flush();
    return result;
  }
}

class _NowLine extends StatelessWidget {
  const _NowLine({
    required this.now,
    required this.startMin,
    required this.minuteHeight,
  });

  final DateTime now;
  final int startMin;
  final double minuteHeight;

  @override
  Widget build(BuildContext context) {
    final minutes = now.hour * 60 + now.minute + now.second / 60;
    final top = (minutes - startMin) * minuteHeight;
    if (top < 0) return const SizedBox.shrink();
    final color = context.colors.signalDanger;
    return Positioned(
      top: top - 4,
      left: -4,
      right: 0,
      child: IgnorePointer(
        child: SizedBox(
          height: 8,
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              Expanded(child: Container(height: 2, color: color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// One lesson in the week grid.
class LessonBlock extends StatefulWidget {
  const LessonBlock({
    super.key,
    required this.lesson,
    required this.now,
    required this.options,
    this.compact = false,
    this.onTap,
    this.onSecondary,
  });

  final UntisLesson lesson;
  final DateTime now;
  final TimetableDisplayOptions options;
  final bool compact;
  final LessonTapCallback? onTap;
  final LessonTapCallback? onSecondary;

  @override
  State<LessonBlock> createState() => _LessonBlockState();
}

class _LessonBlockState extends State<LessonBlock> {
  bool _hover = false;

  Rect _rect() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Rect.zero;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) {
    final lesson = widget.lesson;
    final colors = context.colors;
    final l10n = context.l10n;
    final brightness = Theme.of(context).brightness;
    final tint = lessonTint(
      lesson,
      brightness,
      webUntisColors: widget.options.webUntisColors,
    );
    final kind = lessonKindOf(lesson);
    final timing = lessonTimingOf(lesson, widget.now);
    final cancelled = kind == LessonKind.cancelled;
    final key = TimetableDisplayOptions.keyOf(lesson.date, lesson.subjectKey);
    final hasHomework = widget.options.homeworkKeys.contains(key);
    final hasExam =
        kind == LessonKind.exam || widget.options.examKeys.contains(key);
    final hasNote = widget.options.noteKeys.contains(NoteKeys.lesson(lesson));
    final isCurrent = timing == LessonTiming.current && !cancelled;
    final isPast = timing == LessonTiming.past && widget.options.dimPast;

    final background = cancelled
        ? colors.statusCancelled.withValues(alpha: 0.07)
        : tint.surface;
    final stripe = cancelled ? colors.statusCancelled : tint.stripe;
    final textColor = cancelled ? colors.textTertiary : tint.text;
    final room = formatEntities(lesson.rooms);
    final teacher = formatEntities(
      lesson.teachers,
      long: widget.options.longTeacherNames,
    );
    final badgeKind = hasExam
        ? LessonKind.exam
        : (kind.isNotable && !cancelled ? kind : null);

    final semantics = [
      lesson.subjectLabel,
      '${formatUntisTime(lesson.startTime)}–${formatUntisTime(lesson.endTime)}',
      if (room.isNotEmpty) room,
      if (teacher.isNotEmpty) teacher,
      if (kind.isNotable) kind.label(l10n),
      if (hasExam && kind != LessonKind.exam) l10n.statusExam,
      if (hasHomework) l10n.statusHomework,
      if (hasNote) l10n.notesHasNote,
    ].join(', ');

    final textScaler = MediaQuery.textScalerOf(context);
    final subjectSize = widget.compact ? 12.0 : 13.5;
    final roomSize = widget.compact ? 10.0 : 11.5;
    final teacherSize = widget.compact ? 10.0 : 11.0;
    const cancelSize = 10.5;
    double lineHeight(double size) => textScaler.scale(size) * _tileLineHeight;

    Widget block = LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final topPadding = h < 30 ? 1.0 : 4.0;
        // Show as many secondary lines as fit; the rest is in the details sheet.
        final available = h - topPadding - 2;
        var used = lineHeight(subjectSize);
        bool fits(double extra) {
          if (used + extra > available) return false;
          used += extra;
          return true;
        }

        final showRoom = room.isNotEmpty && fits(lineHeight(roomSize));
        final showTeacher = teacher.isNotEmpty && fits(lineHeight(teacherSize));
        final showCancelLabel =
            cancelled && !widget.compact && fits(2 + lineHeight(cancelSize));
        return Container(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(10),
            border: isCurrent
                ? Border.all(color: colors.accent, width: 2)
                : (cancelled
                      ? Border.all(
                          color: colors.statusCancelled.withValues(alpha: 0.45),
                        )
                      : null),
            boxShadow: isCurrent || _hover
                ? [
                    BoxShadow(
                      color: (isCurrent ? colors.accent : tint.stripe)
                          .withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 3.5,
                child: ColoredBox(color: stripe),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  widget.compact ? 6 : 8,
                  topPadding,
                  widget.compact ? 2 : 6,
                  2,
                ),
                // Clip instead of overflowing when a block is shorter than
                // even the subject line (very short lessons, large fonts).
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          lesson.subjectLabel,
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: subjectSize,
                            height: _tileLineHeight,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: textColor,
                            decoration: cancelled
                                ? TextDecoration.lineThrough
                                : null,
                            decorationColor: colors.statusCancelled,
                            decorationThickness: 2,
                          ),
                        ),
                        if (showRoom)
                          Text(
                            room,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: roomSize,
                              height: _tileLineHeight,
                              fontWeight: lesson.isRoomChanged
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: lesson.isRoomChanged && !cancelled
                                  ? colors.statusRoomChange
                                  : colors.textSecondary,
                            ),
                          ),
                        if (showTeacher)
                          Text(
                            teacher,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: teacherSize,
                              height: _tileLineHeight,
                              fontWeight: lesson.isTeacherSubstituted
                                  ? FontWeight.w800
                                  : FontWeight.w500,
                              color: lesson.isTeacherSubstituted && !cancelled
                                  ? colors.statusSubstitution
                                  : colors.textTertiary,
                            ),
                          ),
                        if (showCancelLabel)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              l10n.statusCancelled,
                              style: TextStyle(
                                fontSize: cancelSize,
                                height: _tileLineHeight,
                                fontWeight: FontWeight.w800,
                                color: colors.statusCancelled,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (badgeKind != null || cancelled)
                Positioned(
                  top: 3,
                  right: 3,
                  child: _Badge(
                    icon: (badgeKind ?? LessonKind.cancelled).icon,
                    color: (badgeKind ?? LessonKind.cancelled).color(colors),
                    small: widget.compact,
                  ),
                ),
              if (hasHomework)
                Positioned(
                  bottom: 3,
                  right: 3,
                  child: _Badge(
                    icon: Icons.edit_note_rounded,
                    color: colors.statusHomework,
                    small: widget.compact,
                  ),
                ),
              if (hasNote)
                Positioned(
                  bottom: 4,
                  right: hasHomework ? (widget.compact ? 20 : 24) : 4,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(color: tint.stripe, shape: BoxShape.circle),
                  ),
                ),
            ],
          ),
        );
      },
    );

    if (isPast) {
      block = Opacity(
        opacity: colors.pastOpacity,
        child: ColorFiltered(
          colorFilter: const ColorFilter.matrix(_desaturate),
          child: block,
        ),
      );
    }

    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap == null
              ? null
              : () => widget.onTap!(lesson, _rect()),
          onLongPress: widget.onSecondary == null
              ? null
              : () => widget.onSecondary!(lesson, _rect()),
          onSecondaryTapUp: widget.onSecondary == null
              ? null
              : (details) => widget.onSecondary!(
                  lesson,
                  details.globalPosition & Size.zero,
                ),
          child: AnimatedScale(
            scale: _hover ? 1.02 : 1,
            duration: context.motion(const Duration(milliseconds: 120)),
            child: block,
          ),
        ),
      ),
    );
  }
}

/// 70 % desaturation matrix for past lessons.
/// Line height of the text inside lesson blocks (tighter than body text).
const double _tileLineHeight = 1.2;

const List<double> _desaturate = [
  0.5361, 0.4289, 0.0350, 0, 0, //
  0.1061, 0.8589, 0.0350, 0, 0, //
  0.1061, 0.4289, 0.4650, 0, 0, //
  0, 0, 0, 1, 0, //
];

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.color, this.small = false});

  final IconData icon;
  final Color color;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final size = small ? 14.0 : 17.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Icon(icon, size: size * 0.7, color: Colors.white),
    );
  }
}
