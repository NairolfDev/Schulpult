import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/state/app_controller.dart';

const List<String> _weekdaysShort = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
const List<String> _weekdaysLong = [
  'Montag',
  'Dienstag',
  'Mittwoch',
  'Donnerstag',
  'Freitag',
  'Samstag',
  'Sonntag',
];
const List<String> _monthsShort = [
  'Jan',
  'Feb',
  'Mär',
  'Apr',
  'Mai',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Okt',
  'Nov',
  'Dez',
];

/// Semantic visual metadata for a timetable lesson's status.
class LessonStatusSpec {
  const LessonStatusSpec({
    required this.glyph,
    required this.label,
    required this.color,
    required this.isCancelled,
    required this.hasBadge,
  });

  final String glyph;
  final String label;
  final Color color;
  final bool isCancelled;
  final bool hasBadge;
}

/// Resolves semantic color, glyph, and label for [lesson] (never color alone).
LessonStatusSpec resolveLessonStatus(
  UntisLesson lesson,
  AppColors colors, {
  bool isCurrent = false,
}) {
  if (lesson.isCancelled) {
    return LessonStatusSpec(
      glyph: '×',
      label: '× Entfall',
      color: colors.signalDanger,
      isCancelled: true,
      hasBadge: true,
    );
  }
  if (lesson.isExam) {
    return LessonStatusSpec(
      glyph: '★',
      label: '★ Prüfung',
      color: colors.signalChange,
      isCancelled: false,
      hasBadge: true,
    );
  }
  final subst = lesson.substText?.trim() ?? '';
  if (lesson.isIrregular || subst.isNotEmpty) {
    final isRoomChange = subst.toLowerCase().contains('raum');
    return LessonStatusSpec(
      glyph: isRoomChange ? '→' : '↕',
      label: isRoomChange ? '→ Raum' : '↕ Vertretung',
      color: colors.signalChange,
      isCancelled: false,
      hasBadge: true,
    );
  }
  return LessonStatusSpec(
    glyph: '',
    label: '',
    color: isCurrent ? colors.accent : colors.border,
    isCancelled: false,
    hasBadge: false,
  );
}

/// Compact pill displaying status glyph and label with semantic contrast.
class LessonStatusBadge extends StatelessWidget {
  const LessonStatusBadge({
    super.key,
    required this.spec,
    this.compact = false,
  });

  final LessonStatusSpec spec;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: spec.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: spec.color.withValues(alpha: 0.35)),
      ),
      child: Text(
        spec.label,
        style: TextStyle(
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w600,
          color: spec.color,
        ),
      ),
    );
  }
}

/// Formats a list of [UntisEntity] names, preferring [preferLong] when non-empty.
String formatLessonEntities(
  List<UntisEntity> entities, {
  bool preferLong = false,
}) {
  return entities
      .map((e) {
        if (preferLong && e.longName.isNotEmpty) return e.longName;
        return e.name.isNotEmpty ? e.name : e.longName;
      })
      .where((s) => s.isNotEmpty)
      .join(', ');
}

/// Formats a [DateTime] into compact German date notation (e.g. `Mi, 25. Nov`).
String formatGermanShortDate(DateTime date) {
  final wd = _weekdaysShort[date.weekday - 1];
  final month = _monthsShort[date.month - 1];
  return '$wd, ${date.day}. $month';
}

/// Shows lesson details in a modal bottom sheet.
Future<void> showLessonDetailModal(BuildContext context, UntisLesson lesson) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: LessonDetailContent(lesson: lesson),
        ),
      );
    },
  );
}

/// Displays full lesson metadata: subjects, teachers, rooms, classes, times, and notices.
class LessonDetailContent extends StatelessWidget {
  const LessonDetailContent({
    super.key,
    required this.lesson,
    this.onClose,
  });

  final UntisLesson lesson;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spec = resolveLessonStatus(lesson, colors);
    final shortSubject = formatLessonEntities(lesson.subjects);
    final longSubject = formatLessonEntities(lesson.subjects, preferLong: true);
    final titleText = longSubject.isNotEmpty
        ? longSubject
        : (shortSubject.isNotEmpty
            ? shortSubject
            : (lesson.lessonText ?? 'Stunde'));
    final teachers = formatLessonEntities(lesson.teachers, preferLong: true);
    final rooms = formatLessonEntities(lesson.rooms, preferLong: true);
    final classes = formatLessonEntities(lesson.classes);
    final date = parseUntisDate(lesson.date);
    final dateLabel =
        '${_weekdaysLong[date.weekday - 1]}, ${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
    final timeRange =
        '${formatUntisTime(lesson.startTime)} – ${formatUntisTime(lesson.endTime)}';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (shortSubject.isNotEmpty && shortSubject != titleText)
                    Text(
                      shortSubject,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textSecondary,
                      ),
                    ),
                  Text(
                    titleText,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                      decoration:
                          spec.isCancelled ? TextDecoration.lineThrough : null,
                    ),
                  ),
                ],
              ),
            ),
            if (onClose != null)
              IconButton(
                tooltip: 'Schließen',
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (spec.hasBadge) LessonStatusBadge(spec: spec),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.surfaceNested,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colors.border),
              ),
              child: Text(
                timeRange,
                style: tabularStyle(
                  TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _DetailRow(
          icon: Icons.calendar_today_outlined,
          label: 'Datum',
          value: dateLabel,
          isTabular: true,
        ),
        if (teachers.isNotEmpty)
          _DetailRow(
            icon: Icons.person_outline,
            label: 'Lehrkraft',
            value: teachers,
          ),
        if (rooms.isNotEmpty)
          _DetailRow(
            icon: Icons.meeting_room_outlined,
            label: 'Raum',
            value: rooms,
          ),
        if (classes.isNotEmpty)
          _DetailRow(
            icon: Icons.groups_outlined,
            label: 'Klasse',
            value: classes,
          ),
        if (lesson.substText != null && lesson.substText!.trim().isNotEmpty)
          _DetailNotice(
            label: 'Vertretungshinweis',
            text: lesson.substText!.trim(),
            color: colors.signalChange,
          ),
        if (lesson.lessonText != null && lesson.lessonText!.trim().isNotEmpty)
          _DetailNotice(
            label: 'Lehrstoff / Text',
            text: lesson.lessonText!.trim(),
            color: colors.accent,
          ),
        if (lesson.info != null && lesson.info!.trim().isNotEmpty)
          _DetailNotice(
            label: 'Info',
            text: lesson.info!.trim(),
            color: colors.textSecondary,
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.isTabular = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool isTabular;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final valueStyle = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: colors.textPrimary,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: colors.textSecondary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  style: isTabular ? tabularStyle(valueStyle) : valueStyle,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailNotice extends StatelessWidget {
  const _DetailNotice({
    required this.label,
    required this.text,
    required this.color,
  });

  final String label;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceNested,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Interactive timetable screen supporting adaptive Day and 5-day Week views.
class TimetableScreen extends StatefulWidget {
  const TimetableScreen({
    super.key,
    this.nowOverride,
  });

  final DateTime? nowOverride;

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  bool? _userWeekModeOverride;
  late DateTime _selectedDay;
  UntisLesson? _selectedLesson;

  DateTime get _now => widget.nowOverride ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    final now = _now;
    _selectedDay = DateTime(now.year, now.month, now.day);
  }

  DateTime _normalizedSelectedDay(DateTime weekStart) {
    final monday = AppController.mondayOf(weekStart);
    final friday = monday.add(const Duration(days: 4));
    if (!_selectedDay.isBefore(monday) && !_selectedDay.isAfter(friday)) {
      return _selectedDay;
    }
    final nowDate = DateTime(_now.year, _now.month, _now.day);
    if (!nowDate.isBefore(monday) && !nowDate.isAfter(friday)) {
      return nowDate;
    }
    return monday;
  }

  void _shiftWeek(AppController controller, int deltaDays) {
    final nextWeek =
        controller.selectedWeekStart.add(Duration(days: deltaDays));
    setState(() {
      _selectedDay = _selectedDay.add(Duration(days: deltaDays));
      _selectedLesson = null;
    });
    unawaited(controller.loadWeek(nextWeek));
  }

  void _jumpToToday(AppController controller) {
    final now = _now;
    final today = DateTime(now.year, now.month, now.day);
    final todayMonday = AppController.mondayOf(today);
    setState(() {
      _selectedDay =
          today.weekday > DateTime.friday ? todayMonday : today;
      _selectedLesson = null;
    });
    unawaited(controller.loadWeek(todayMonday));
  }

  Future<void> _handleLessonTap(
    BuildContext context,
    UntisLesson lesson,
    double viewportWidth,
  ) async {
    if (viewportWidth < 700) {
      await showLessonDetailModal(context, lesson);
      return;
    }
    if (viewportWidth >= 900) {
      setState(() {
        _selectedLesson = lesson;
      });
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: LessonDetailContent(
                lesson: lesson,
                onClose: () => Navigator.of(dialogContext).pop(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatWeekRange(DateTime weekStart) {
    final friday = weekStart.add(const Duration(days: 4));
    if (weekStart.month == friday.month) {
      return '${weekStart.day}. – ${friday.day}. ${_monthsShort[friday.month - 1]} ${friday.year}';
    }
    return '${weekStart.day}. ${_monthsShort[weekStart.month - 1]} – ${friday.day}. ${_monthsShort[friday.month - 1]} ${friday.year}';
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final colors = context.colors;
    final weekStart = controller.selectedWeekStart;
    final activeDay = _normalizedSelectedDay(weekStart);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 700;
        final isWeekMode = _userWeekModeOverride ?? isWide;
        final showSidePanel = constraints.maxWidth >= 900 && _selectedLesson != null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isWide ? 20 : 12,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(
                  bottom: BorderSide(color: colors.border, width: 1),
                ),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _ViewModeToggle(
                    isWeekMode: isWeekMode,
                    onChanged: (value) {
                      setState(() {
                        _userWeekModeOverride = value;
                      });
                    },
                  ),
                  Wrap(
                    spacing: 4,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Vorherige Woche',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _shiftWeek(controller, -7),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text(
                        _formatWeekRange(weekStart),
                        style: tabularStyle(
                          TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Nächste Woche',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _shiftWeek(controller, 7),
                        icon: const Icon(Icons.chevron_right),
                      ),
                      OutlinedButton(
                        onPressed: () => _jumpToToday(controller),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('Heute'),
                      ),
                      IconButton(
                        tooltip: 'Aktualisieren',
                        visualDensity: VisualDensity.compact,
                        onPressed: controller.isLoading
                            ? null
                            : () => unawaited(controller.loadWeek(weekStart)),
                        icon: controller.isLoading
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colors.accent,
                                ),
                              )
                            : const Icon(Icons.refresh, size: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!isWeekMode)
              _DaySelectorBar(
                weekStart: weekStart,
                selectedDay: activeDay,
                now: _now,
                onSelectDay: (day) {
                  setState(() {
                    _selectedDay = day;
                  });
                },
              ),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () => controller.loadWeek(weekStart),
                      child: TimetableGridView(
                        lessons: controller.weekLessons,
                        weekStart: weekStart,
                        isWeekMode: isWeekMode,
                        now: _now,
                        selectedDay: activeDay,
                        timegrid: controller.masterData.timegrid,
                        onLessonTap: (lesson) => _handleLessonTap(
                          context,
                          lesson,
                          constraints.maxWidth,
                        ),
                      ),
                    ),
                  ),
                  if (showSidePanel) ...[
                    VerticalDivider(width: 1, thickness: 1, color: colors.border),
                    SizedBox(
                      width: 320,
                      child: Material(
                        color: colors.surface,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(20),
                          child: LessonDetailContent(
                            lesson: _selectedLesson!,
                            onClose: () {
                              setState(() {
                                _selectedLesson = null;
                              });
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ViewModeToggle extends StatelessWidget {
  const _ViewModeToggle({
    required this.isWeekMode,
    required this.onChanged,
  });

  final bool isWeekMode;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    Widget segment(String label, bool selected, VoidCallback onTap) {
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? colors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: selected ? Border.all(color: colors.border) : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? colors.textPrimary : colors.textSecondary,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surfaceNested,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          segment('Tag', !isWeekMode, () => onChanged(false)),
          segment('Woche', isWeekMode, () => onChanged(true)),
        ],
      ),
    );
  }
}

class _DaySelectorBar extends StatelessWidget {
  const _DaySelectorBar({
    required this.weekStart,
    required this.selectedDay,
    required this.now,
    required this.onSelectDay,
  });

  final DateTime weekStart;
  final DateTime selectedDay;
  final DateTime now;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final todayInt = formatUntisDate(DateTime(now.year, now.month, now.day));
    final selectedInt = formatUntisDate(selectedDay);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.canvas,
        border: Border(bottom: BorderSide(color: colors.border, width: 1)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < 5; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Builder(
                builder: (context) {
                  final day = weekStart.add(Duration(days: i));
                  final dayInt = formatUntisDate(day);
                  final isSelected = dayInt == selectedInt;
                  final isToday = dayInt == todayInt;

                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => onSelectDay(day),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? colors.accent
                            : (isToday ? colors.surface : colors.surfaceNested),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSelected
                              ? colors.accent
                              : (isToday ? colors.accent : colors.border),
                        ),
                      ),
                      child: Text(
                        '${_weekdaysShort[i]} ${day.day}.',
                        style: tabularStyle(
                          TextStyle(
                            fontSize: 13,
                            fontWeight: (isSelected || isToday)
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: isSelected
                                ? Theme.of(context).colorScheme.onPrimary
                                : (isToday ? colors.accent : colors.textPrimary),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Reusable day/week timetable time-grid with live time-rail and status glyphs.
class TimetableGridView extends StatelessWidget {
  const TimetableGridView({
    super.key,
    required this.lessons,
    required this.weekStart,
    required this.isWeekMode,
    required this.now,
    required this.onLessonTap,
    this.selectedDay,
    this.timegrid = const [],
  });

  final List<UntisLesson> lessons;
  final DateTime weekStart;
  final bool isWeekMode;
  final DateTime now;
  final ValueChanged<UntisLesson> onLessonTap;
  final DateTime? selectedDay;
  final List<TimegridSlot> timegrid;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textScale =
        MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 2.2);
    final pxPerMin = 1.65 * textScale;
    final axisWidth = 54.0 * textScale.clamp(1.0, 1.35);

    final normalizedWeekStart = AppController.mondayOf(weekStart);
    final days = isWeekMode
        ? List<DateTime>.generate(
            5,
            (i) => normalizedWeekStart.add(Duration(days: i)),
          )
        : <DateTime>[_resolveSingleDay(normalizedWeekStart)];

    final dayInts = days.map(formatUntisDate).toSet();
    final visibleLessons =
        lessons.where((l) => dayInts.contains(l.date)).toList(growable: false);

    final range = _computeTimeRange(visibleLessons, timegrid);
    final startMin = range.$1;
    final endMin = range.$2;
    final totalHeight = math.max(240.0, (endMin - startMin) * pxPerMin);

    final todayInt = formatUntisDate(DateTime(now.year, now.month, now.day));
    final nowMin = now.hour * 60 + now.minute;
    final showTimeRail = nowMin >= startMin && nowMin <= endMin;
    final railTop = (nowMin - startMin) * pxPerMin;

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableGridWidth =
            math.max(200.0, constraints.maxWidth - axisWidth);
        final minColumnWidth = isWeekMode ? 140.0 : availableGridWidth;
        final columnWidth = isWeekMode
            ? math.max(minColumnWidth, availableGridWidth / days.length)
            : availableGridWidth;
        final totalColumnsWidth = columnWidth * days.length;

        final gridBody = SizedBox(
          height: totalHeight + 24,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: axisWidth,
                height: totalHeight + 24,
                child: _TimeAxisColumn(
                  startMin: startMin,
                  endMin: endMin,
                  pxPerMin: pxPerMin,
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: totalColumnsWidth > availableGridWidth + 1
                      ? const BouncingScrollPhysics()
                      : const NeverScrollableScrollPhysics(),
                  child: SizedBox(
                    width: totalColumnsWidth,
                    height: totalHeight + 24,
                    child: Stack(
                      children: [
                        _HourGridLines(
                          startMin: startMin,
                          endMin: endMin,
                          pxPerMin: pxPerMin,
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < days.length; i++)
                              SizedBox(
                                width: columnWidth,
                                height: totalHeight + 24,
                                child: _DayColumn(
                                  day: days[i],
                                  lessons: visibleLessons
                                      .where(
                                        (l) =>
                                            l.date == formatUntisDate(days[i]),
                                      )
                                      .toList(growable: false),
                                  startMin: startMin,
                                  pxPerMin: pxPerMin,
                                  isToday: formatUntisDate(days[i]) == todayInt,
                                  showTimeRail: showTimeRail &&
                                      formatUntisDate(days[i]) == todayInt,
                                  railTop: railTop,
                                  hasRightBorder: i < days.length - 1,
                                  onLessonTap: onLessonTap,
                                ),
                              ),
                          ],
                        ),
                        if (visibleLessons.isEmpty)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surface,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: colors.border),
                                  ),
                                  child: Text(
                                    'Keine Stunden eingetragen',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        return Column(
          children: [
            if (isWeekMode)
              _WeekColumnHeaders(
                axisWidth: axisWidth,
                days: days,
                columnWidth: columnWidth,
                availableGridWidth: availableGridWidth,
                todayInt: todayInt,
              ),
            Expanded(
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(top: 10, bottom: 16),
                child: gridBody,
              ),
            ),
          ],
        );
      },
    );
  }

  DateTime _resolveSingleDay(DateTime normalizedWeekStart) {
    if (selectedDay != null) {
      return DateTime(selectedDay!.year, selectedDay!.month, selectedDay!.day);
    }
    final nowDate = DateTime(now.year, now.month, now.day);
    final friday = normalizedWeekStart.add(const Duration(days: 4));
    if (!nowDate.isBefore(normalizedWeekStart) && !nowDate.isAfter(friday)) {
      return nowDate;
    }
    return normalizedWeekStart;
  }

  (int, int) _computeTimeRange(
    List<UntisLesson> visibleLessons,
    List<TimegridSlot> gridSlots,
  ) {
    var minM = 450; // 07:30
    var maxM = 990; // 16:30

    if (gridSlots.isNotEmpty) {
      var slotMin = 24 * 60;
      var slotMax = 0;
      for (final slot in gridSlots) {
        if (slot.startTime > 0) {
          slotMin = math.min(slotMin, parseUntisTime(slot.startTime));
        }
        if (slot.endTime > 0) {
          slotMax = math.max(slotMax, parseUntisTime(slot.endTime));
        }
      }
      if (slotMin < slotMax) {
        minM = math.min(minM, slotMin);
        maxM = math.max(maxM, slotMax);
      }
    }

    for (final lesson in visibleLessons) {
      minM = math.min(minM, parseUntisTime(lesson.startTime));
      maxM = math.max(maxM, parseUntisTime(lesson.endTime));
    }

    final snappedMin = (minM ~/ 30) * 30;
    final snappedMax = ((maxM + 29) ~/ 30) * 30;
    return (snappedMin, math.max(snappedMin + 120, snappedMax));
  }
}

class _WeekColumnHeaders extends StatelessWidget {
  const _WeekColumnHeaders({
    required this.axisWidth,
    required this.days,
    required this.columnWidth,
    required this.availableGridWidth,
    required this.todayInt,
  });

  final double axisWidth;
  final List<DateTime> days;
  final double columnWidth;
  final double availableGridWidth;
  final int todayInt;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.border, width: 1)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: axisWidth,
            child: Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(
                  'ZEIT',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: columnWidth * days.length > availableGridWidth + 1
                  ? const BouncingScrollPhysics()
                  : const NeverScrollableScrollPhysics(),
              child: Row(
                children: [
                  for (var i = 0; i < days.length; i++)
                    Builder(
                      builder: (context) {
                        final day = days[i];
                        final isToday = formatUntisDate(day) == todayInt;
                        return Container(
                          width: columnWidth,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: isToday
                                ? colors.accent.withValues(alpha: 0.05)
                                : null,
                            border: i < days.length - 1
                                ? Border(
                                    right: BorderSide(
                                      color: colors.border,
                                      width: 1,
                                    ),
                                  )
                                : null,
                          ),
                          child: Text(
                            '${_weekdaysShort[day.weekday - 1]}, ${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}.',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: tabularStyle(
                              TextStyle(
                                fontSize: 12,
                                fontWeight:
                                    isToday ? FontWeight.w700 : FontWeight.w600,
                                letterSpacing: -0.1,
                                color: isToday
                                    ? colors.accent
                                    : colors.textSecondary,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeAxisColumn extends StatelessWidget {
  const _TimeAxisColumn({
    required this.startMin,
    required this.endMin,
    required this.pxPerMin,
  });

  final int startMin;
  final int endMin;
  final double pxPerMin;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final firstHour = ((startMin + 59) ~/ 60) * 60;
    final labels = <Widget>[];
    for (var m = firstHour; m <= endMin; m += 60) {
      final top = (m - startMin) * pxPerMin;
      final hh = (m ~/ 60).toString().padLeft(2, '0');
      labels.add(
        Positioned(
          top: math.max(0, top - 7),
          right: 10,
          child: Text(
            '$hh:00',
            style: tabularStyle(
              TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: colors.textSecondary,
              ),
            ),
          ),
        ),
      );
    }
    return Stack(children: labels);
  }
}

class _HourGridLines extends StatelessWidget {
  const _HourGridLines({
    required this.startMin,
    required this.endMin,
    required this.pxPerMin,
  });

  final int startMin;
  final int endMin;
  final double pxPerMin;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final firstHour = ((startMin + 59) ~/ 60) * 60;
    return Stack(
      children: [
        for (var m = firstHour; m <= endMin; m += 60)
          Positioned(
            top: (m - startMin) * pxPerMin,
            left: 0,
            right: 0,
            child: Container(height: 1, color: colors.border),
          ),
      ],
    );
  }
}

class _PlacedLesson {
  const _PlacedLesson({
    required this.lesson,
    required this.column,
    required this.columnCount,
  });

  final UntisLesson lesson;
  final int column;
  final int columnCount;
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.lessons,
    required this.startMin,
    required this.pxPerMin,
    required this.isToday,
    required this.showTimeRail,
    required this.railTop,
    required this.hasRightBorder,
    required this.onLessonTap,
  });

  final DateTime day;
  final List<UntisLesson> lessons;
  final int startMin;
  final double pxPerMin;
  final bool isToday;
  final bool showTimeRail;
  final double railTop;
  final bool hasRightBorder;
  final ValueChanged<UntisLesson> onLessonTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final placed = _computeOverlapLayout(lessons);

    return Container(
      decoration: BoxDecoration(
        color: isToday ? colors.accent.withValues(alpha: 0.025) : null,
        border: hasRightBorder
            ? Border(right: BorderSide(color: colors.border, width: 1))
            : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final colWidth = constraints.maxWidth;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (final item in placed)
                _buildPlacedLesson(
                  context,
                  item,
                  colWidth,
                ),
              if (showTimeRail)
                Positioned(
                  key: const Key('live_time_rail'),
                  top: railTop,
                  left: 0,
                  right: 0,
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: colors.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      Expanded(
                        child: Container(
                          height: 2,
                          color: colors.accent,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPlacedLesson(
    BuildContext context,
    _PlacedLesson item,
    double totalWidth,
  ) {
    final lesson = item.lesson;
    final lessonStart = parseUntisTime(lesson.startTime);
    final lessonEnd = parseUntisTime(lesson.endTime);
    final duration = math.max(15, lessonEnd - lessonStart);
    final top = math.max(0.0, (lessonStart - startMin) * pxPerMin) + 1;
    final height = math.max(28.0, duration * pxPerMin - 2);
    final slotWidth = totalWidth / item.columnCount;
    final left = item.column * slotWidth + 3;
    final width = math.max(24.0, slotWidth - 6);

    return Positioned(
      top: top,
      left: left,
      width: width,
      height: height,
      child: _TimetableLessonBlock(
        lesson: lesson,
        onTap: () => onLessonTap(lesson),
      ),
    );
  }

  List<_PlacedLesson> _computeOverlapLayout(List<UntisLesson> raw) {
    if (raw.isEmpty) return const [];
    final sorted = List<UntisLesson>.from(raw)
      ..sort((a, b) {
        final s = a.startTime.compareTo(b.startTime);
        if (s != 0) return s;
        final e = a.endTime.compareTo(b.endTime);
        if (e != 0) return e;
        return a.id.compareTo(b.id);
      });

    final result = <_PlacedLesson>[];
    var clusterStart = 0;

    while (clusterStart < sorted.length) {
      var clusterMaxEnd = parseUntisTime(sorted[clusterStart].endTime);
      var clusterEnd = clusterStart + 1;

      while (clusterEnd < sorted.length) {
        final nextStart = parseUntisTime(sorted[clusterEnd].startTime);
        if (nextStart < clusterMaxEnd) {
          clusterMaxEnd =
              math.max(clusterMaxEnd, parseUntisTime(sorted[clusterEnd].endTime));
          clusterEnd++;
        } else {
          break;
        }
      }

      final laneEnds = <int>[];
      final clusterAssignments = <(UntisLesson, int)>[];
      for (var i = clusterStart; i < clusterEnd; i++) {
        final lesson = sorted[i];
        final lStart = parseUntisTime(lesson.startTime);
        final lEnd = math.max(lStart + 1, parseUntisTime(lesson.endTime));
        var assignedLane = -1;
        for (var lane = 0; lane < laneEnds.length; lane++) {
          if (laneEnds[lane] <= lStart) {
            assignedLane = lane;
            laneEnds[lane] = lEnd;
            break;
          }
        }
        if (assignedLane == -1) {
          assignedLane = laneEnds.length;
          laneEnds.add(lEnd);
        }
        clusterAssignments.add((lesson, assignedLane));
      }

      final colCount = laneEnds.length;
      for (final (lesson, lane) in clusterAssignments) {
        result.add(
          _PlacedLesson(
            lesson: lesson,
            column: lane,
            columnCount: colCount,
          ),
        );
      }
      clusterStart = clusterEnd;
    }

    return result;
  }
}

class _TimetableLessonBlock extends StatelessWidget {
  const _TimetableLessonBlock({
    required this.lesson,
    required this.onTap,
  });

  final UntisLesson lesson;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spec = resolveLessonStatus(lesson, colors);
    final subject = formatLessonEntities(lesson.subjects);
    final displaySubject = subject.isNotEmpty
        ? subject
        : (lesson.lessonText?.trim().isNotEmpty == true
            ? lesson.lessonText!.trim()
            : 'Stunde');
    final room = formatLessonEntities(lesson.rooms);
    final teacher = formatLessonEntities(lesson.teachers);
    final timeRange =
        '${formatUntisTime(lesson.startTime)}–${formatUntisTime(lesson.endTime)}';

    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final tint = subjectTintFor(displaySubject, brightness);

    final bgColor = spec.isCancelled
        ? Color.alphaBlend(
            colors.signalDanger.withValues(alpha: 0.07),
            colors.surface,
          )
        : (spec.hasBadge
            ? Color.alphaBlend(
                spec.color.withValues(alpha: 0.09),
                colors.surface,
              )
            : Color.alphaBlend(tint.surface, colors.surface));
    final stripeColor = spec.hasBadge ? spec.color : tint.stripe;
    final borderColor = spec.hasBadge
        ? spec.color.withValues(alpha: 0.38)
        : tint.stripe.withValues(alpha: isDark ? 0.28 : 0.22);
    final subjectColor = spec.isCancelled
        ? colors.textSecondary
        : (spec.hasBadge ? colors.textPrimary : tint.text);

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: borderColor,
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: stripeColor),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxHeight < 66;
                  final narrow = constraints.maxWidth < 195;
                  final roomTeacher = [
                    if (room.isNotEmpty) room,
                    if (teacher.isNotEmpty) teacher,
                  ].join(' · ');

                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: compact ? 4 : 6,
                    ),
                    child: ClipRect(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Text(
                                  displaySubject,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: subjectColor,
                                    decoration: spec.isCancelled
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                              ),
                              if (spec.hasBadge &&
                                  constraints.maxWidth >= 56) ...[
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    (compact || narrow)
                                        ? spec.glyph
                                        : spec.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: spec.color,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (!compact && narrow && spec.hasBadge) ...[
                            const SizedBox(height: 2),
                            Text(
                              spec.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: spec.color,
                              ),
                            ),
                          ],
                          if (!compact && roomTeacher.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              roomTeacher,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                          if (!compact && constraints.maxHeight >= 86) ...[
                            const SizedBox(height: 2),
                            Text(
                              timeRange,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tabularStyle(
                                TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
