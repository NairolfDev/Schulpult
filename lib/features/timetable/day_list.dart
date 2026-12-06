import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/timetable/lesson_style.dart';
import 'package:units/features/timetable/week_grid.dart';
import 'package:units/l10n/l10n.dart';

/// Vertical list of one day's lessons with breaks in between.
class DayLessonList extends StatelessWidget {
  const DayLessonList({
    super.key,
    required this.lessons,
    required this.options,
    this.onLessonTap,
    this.onLessonSecondary,
    this.loading = false,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 32),
    this.shrinkWrap = false,
    this.emptyTitle,
  });

  /// Display lessons of a single day.
  final List<UntisLesson> lessons;
  final TimetableDisplayOptions options;
  final LessonTapCallback? onLessonTap;
  final LessonTapCallback? onLessonSecondary;
  final bool loading;
  final EdgeInsetsGeometry padding;
  final bool shrinkWrap;

  /// Replaces the "no lessons" title (e.g. with the holiday name).
  final String? emptyTitle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (lessons.isEmpty) {
      if (loading) {
        return ListView(
          padding: padding,
          shrinkWrap: shrinkWrap,
          physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
          children: [
            for (var i = 0; i < 5; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: SkeletonBox(height: 72, radius: 16),
              ),
          ],
        );
      }
      return Center(
        child: EmptyState(
          icon: emptyTitle != null ? Icons.beach_access_outlined : Icons.wb_sunny_outlined,
          title: emptyTitle ?? l10n.timetableEmptyDay,
          compact: shrinkWrap,
        ),
      );
    }

    final sorted = [...lessons]..sort((a, b) => a.startTime.compareTo(b.startTime));
    final children = <Widget>[];
    for (var i = 0; i < sorted.length; i++) {
      if (i > 0) {
        final gap = sorted[i].startMinutes - sorted[i - 1].endMinutes;
        if (gap >= 5) {
          children.add(_GapRow(minutes: gap));
        }
      }
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: DayLessonCard(
          lesson: sorted[i],
          options: options,
          onTap: onLessonTap,
          onSecondary: onLessonSecondary,
        ),
      ));
    }
    return ListView(
      padding: padding,
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      children: children,
    );
  }
}

class _GapRow extends StatelessWidget {
  const _GapRow({required this.minutes});

  final int minutes;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = context.l10n;
    final text = minutes >= 45 ? l10n.timetableFreePeriod : l10n.timetableBreak(minutes);
    return Padding(
      padding: const EdgeInsets.fromLTRB(60, 0, 0, 8),
      child: Row(
        children: [
          Icon(
            minutes >= 45 ? Icons.free_breakfast_outlined : Icons.more_vert,
            size: 14,
            color: colors.textTertiary,
          ),
          const SizedBox(width: 6),
          Text(
            minutes >= 45 ? '$text · ${l10n.detailsDuration(minutes)}' : text,
            style: TextStyle(fontSize: 12, color: colors.textTertiary),
          ),
        ],
      ),
    );
  }
}

/// Large lesson card for the day view and the home screen.
class DayLessonCard extends StatelessWidget {
  const DayLessonCard({
    super.key,
    required this.lesson,
    required this.options,
    this.onTap,
    this.onSecondary,
  });

  final UntisLesson lesson;
  final TimetableDisplayOptions options;
  final LessonTapCallback? onTap;
  final LessonTapCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final now = NowScope.of(context);
    final tint = lessonTint(
      lesson,
      theme.brightness,
      webUntisColors: options.webUntisColors,
    );
    final kind = lessonKindOf(lesson);
    final timing = lessonTimingOf(lesson, now);
    final cancelled = kind == LessonKind.cancelled;
    final isCurrent = timing == LessonTiming.current && !cancelled;
    final key = TimetableDisplayOptions.keyOf(lesson.date, lesson.subjectKey);
    final hasExam = kind == LessonKind.exam || options.examKeys.contains(key);
    final hasHomework = options.homeworkKeys.contains(key);
    final hasNote = options.noteKeys.contains(NoteKeys.lesson(lesson));
    final room = formatEntities(lesson.rooms);
    final teacher = formatEntities(lesson.teachers, long: options.longTeacherNames);
    final subjectLong =
        lesson.subjects.isNotEmpty ? lesson.subjects.first.longName : '';

    Widget card = Builder(builder: (cardContext) {
      Rect rect() {
        final box = cardContext.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize) return Rect.zero;
        return box.localToGlobal(Offset.zero) & box.size;
      }

      return Material(
        color: cancelled ? colors.statusCancelled.withValues(alpha: 0.06) : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.radius + 2),
          side: BorderSide(
            color: isCurrent
                ? colors.accent
                : (cancelled
                    ? colors.statusCancelled.withValues(alpha: 0.35)
                    : colors.border),
            width: isCurrent ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap == null ? null : () => onTap!(lesson, rect()),
          onLongPress: onSecondary == null ? null : () => onSecondary!(lesson, rect()),
          onSecondaryTapUp: onSecondary == null
              ? null
              : (d) => onSecondary!(lesson, d.globalPosition & Size.zero),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 58,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  color: (cancelled ? colors.statusCancelled : tint.stripe)
                      .withValues(alpha: 0.08),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        formatUntisTime(lesson.startTime),
                        style: tabularStyle(TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        )),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatUntisTime(lesson.endTime),
                        style: tabularStyle(TextStyle(
                          fontSize: 12,
                          color: colors.textTertiary,
                        )),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 4,
                  color: cancelled ? colors.statusCancelled : tint.stripe,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                subjectLong.isNotEmpty ? subjectLong : lesson.subjectLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  decoration:
                                      cancelled ? TextDecoration.lineThrough : null,
                                  color: cancelled ? colors.textTertiary : null,
                                ),
                              ),
                            ),
                            if (subjectLong.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Text(
                                lesson.subjectLabel,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: tint.text,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text.rich(
                          TextSpan(children: [
                            if (room.isNotEmpty)
                              TextSpan(
                                text: room,
                                style: TextStyle(
                                  color: lesson.isRoomChanged
                                      ? colors.statusRoomChange
                                      : colors.textSecondary,
                                  fontWeight: lesson.isRoomChanged
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            if (room.isNotEmpty && teacher.isNotEmpty)
                              const TextSpan(text: '  ·  '),
                            if (teacher.isNotEmpty)
                              TextSpan(
                                text: teacher,
                                style: TextStyle(
                                  color: lesson.isTeacherSubstituted
                                      ? colors.statusSubstitution
                                      : colors.textSecondary,
                                  fontWeight: lesson.isTeacherSubstituted
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                          ]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: colors.textSecondary),
                        ),
                        if (kind.isNotable || hasExam || hasHomework || hasNote) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (kind.isNotable)
                                Pill(
                                  label: kind.label(l10n),
                                  color: kind.color(colors),
                                  icon: kind.icon,
                                  dense: true,
                                ),
                              if (hasExam && kind != LessonKind.exam)
                                Pill(
                                  label: l10n.statusExam,
                                  color: colors.statusExam,
                                  icon: LessonKind.exam.icon,
                                  dense: true,
                                ),
                              if (hasHomework)
                                Pill(
                                  label: l10n.statusHomework,
                                  color: colors.statusHomework,
                                  icon: Icons.edit_note_rounded,
                                  dense: true,
                                ),
                              if (hasNote)
                                Pill(
                                  label: l10n.notesHasNote,
                                  color: colors.textSecondary,
                                  icon: Icons.sticky_note_2_outlined,
                                  dense: true,
                                ),
                            ],
                          ),
                        ],
                        if ((lesson.substText ?? '').isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            lesson.substText!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.statusSubstitution,
                            ),
                          ),
                        ],
                        if (isCurrent) ...[
                          const SizedBox(height: 8),
                          _LiveProgress(lesson: lesson, now: now),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });

    if (timing == LessonTiming.past && options.dimPast) {
      card = Opacity(opacity: colors.pastOpacity + 0.1, child: card);
    }
    return card;
  }
}

class _LiveProgress extends StatelessWidget {
  const _LiveProgress({required this.lesson, required this.now});

  final UntisLesson lesson;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final total = lesson.endDateTime.difference(lesson.startDateTime).inSeconds;
    final done = now.difference(lesson.startDateTime).inSeconds;
    final value = total <= 0 ? 1.0 : (done / total).clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: context.motion(const Duration(milliseconds: 600)),
      builder: (context, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(value: v, minHeight: 5),
      ),
    );
  }
}
