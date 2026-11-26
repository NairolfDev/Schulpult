import 'dart:async';
import 'dart:typed_data';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/absences/absences_screen.dart';
import 'package:units/features/shell/app_shell.dart';
import 'package:units/features/timetable/timetable_screen.dart';
import 'package:units/state/app_controller.dart';

/// Responsive Bento overview showing live lesson status, absences, schedule, tasks, and inbox.
class BentoHomeScreen extends StatelessWidget {
  const BentoHomeScreen({
    super.key,
    this.nowOverride,
    this.onPrintOverride,
  });

  final DateTime? nowOverride;
  final Future<void> Function(Uint8List pdfBytes)? onPrintOverride;

  DateTime get _now => nowOverride ?? DateTime.now();

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final colors = context.colors;
    final now = _now;
    final status =
        TimetableAnalyzer.resolveCurrentStatus(controller.todayLessons, now);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isCompact = width < 700;
        final gap = isCompact ? 12.0 : 16.0;
        final horizontalPadding = isCompact ? 12.0 : 20.0;

        final heroCard = _HeroLessonCard(
          status: status,
          onLessonTap: (lesson) => showLessonDetailModal(context, lesson),
        );
        final absencesCard = _AbsencesCard(
          controller: controller,
          now: now,
          onPrintOverride: onPrintOverride,
        );
        final todayCard = _TodayLessonsCard(
          lessons: controller.todayLessons,
          currentLessonId: status.currentLesson?.id,
          onLessonTap: (lesson) => showLessonDetailModal(context, lesson),
        );
        final tasksCard = _UpcomingTasksCard(
          exams: controller.exams,
          homeworks: controller.homeworks,
          now: now,
          onOpenTasks: () => GoRouter.maybeOf(context)?.go('/tasks'),
        );
        final inboxCard = _InboxPreviewCard(
          messages: controller.messages,
          unreadCount: controller.unreadMessageCount,
          onOpenMessages: () => GoRouter.maybeOf(context)?.go('/messages'),
        );

        Widget gridContent;
        if (width < 700) {
          gridContent = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heroCard,
              SizedBox(height: gap),
              absencesCard,
              SizedBox(height: gap),
              todayCard,
              SizedBox(height: gap),
              tasksCard,
              SizedBox(height: gap),
              inboxCard,
            ],
          );
        } else if (width < 1200) {
          gridContent = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heroCard,
                    SizedBox(height: gap),
                    todayCard,
                  ],
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    absencesCard,
                    SizedBox(height: gap),
                    tasksCard,
                    SizedBox(height: gap),
                    inboxCard,
                  ],
                ),
              ),
            ],
          );
        } else {
          gridContent = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heroCard,
                    SizedBox(height: gap),
                    absencesCard,
                  ],
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    todayCard,
                  ],
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    tasksCard,
                    SizedBox(height: gap),
                    inboxCard,
                  ],
                ),
              ),
            ],
          );
        }

        return RefreshIndicator(
          onRefresh: controller.refreshAll,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              14,
              horizontalPadding,
              24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FunctionalHeader(
                  now: now,
                  classDisplayName: controller.classDisplayName,
                  studentDisplayName: controller.studentDisplayName,
                  lastSyncedAt: controller.lastSyncedAt,
                  isLoading: controller.isLoading,
                  onRefresh: () => unawaited(controller.refreshAll()),
                ),
                if (controller.errorMessage != null &&
                    controller.errorMessage!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.signalDanger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colors.signalDanger.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 18,
                          color: colors.signalDanger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            controller.errorMessage!,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.signalDanger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: gap),
                gridContent,
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FunctionalHeader extends StatelessWidget {
  const _FunctionalHeader({
    required this.now,
    required this.classDisplayName,
    required this.studentDisplayName,
    required this.lastSyncedAt,
    required this.isLoading,
    required this.onRefresh,
  });

  final DateTime now;
  final String classDisplayName;
  final String studentDisplayName;
  final DateTime? lastSyncedAt;
  final bool isLoading;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final datePart = formatGermanShortDate(now);
    final identityPart = classDisplayName.trim().isNotEmpty
        ? classDisplayName.trim()
        : studentDisplayName.trim();
    final headline =
        identityPart.isNotEmpty ? '$datePart · $identityPart' : datePart;

    final syncText = lastSyncedAt != null
        ? 'Stand ${lastSyncedAt!.hour.toString().padLeft(2, '0')}:${lastSyncedAt!.minute.toString().padLeft(2, '0')}'
        : 'Nicht synchronisiert';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                headline,
                style: tabularStyle(
                  TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                syncText,
                style: tabularStyle(
                  TextStyle(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Aktualisieren',
          onPressed: isLoading ? null : onRefresh,
          icon: isLoading
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.accent,
                  ),
                )
              : Icon(Icons.refresh, color: colors.textSecondary),
        ),
      ],
    );
  }
}

class _BentoCard extends StatelessWidget {
  const _BentoCard({
    super.key,
    required this.child,
    this.onTap,
  });

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: child,
        ),
      ),
    );
  }
}

class _HeroLessonCard extends StatelessWidget {
  const _HeroLessonCard({
    required this.status,
    required this.onLessonTap,
  });

  final CurrentLessonStatus status;
  final ValueChanged<UntisLesson> onLessonTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final activeLesson = status.currentLesson ?? status.nextLesson;

    final Widget content;
    if (activeLesson == null) {
      content = _BentoCard(
        key: const ValueKey('hero_empty'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StatusEyebrow(
              label: 'Status',
              color: colors.textSecondary,
              icon: Icons.schedule_outlined,
            ),
            const SizedBox(height: 10),
            Text(
              'Keine weiteren Stunden heute',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: colors.textPrimary,
              ),
            ),
          ],
        ),
      );
    } else {
      final isLive = status.currentLesson != null;
      final eyebrow = isLive ? 'Jetzt' : 'Nächste Stunde';
      final countdownText = isLive
          ? 'noch ${status.remainingMinutes ?? 0} min'
          : (status.isInBreak
              ? 'Pause · noch ${status.minutesUntilNext ?? 0} min'
              : 'in ${status.minutesUntilNext ?? 0} min');

      final subjectShort = formatLessonEntities(activeLesson.subjects);
      final subjectLong =
          formatLessonEntities(activeLesson.subjects, preferLong: true);
      final subjectTitle = subjectShort.isNotEmpty
          ? subjectShort
          : (activeLesson.lessonText?.trim().isNotEmpty == true
              ? activeLesson.lessonText!.trim()
              : 'Stunde');
      final room = formatLessonEntities(activeLesson.rooms);
      final teacher = formatLessonEntities(activeLesson.teachers);
      final timeRange =
          '${formatUntisTime(activeLesson.startTime)} – ${formatUntisTime(activeLesson.endTime)}';
      final spec = resolveLessonStatus(activeLesson, colors, isCurrent: isLive);
      final tint = subjectTintFor(subjectTitle, Theme.of(context).brightness);

      content = _BentoCard(
        key: ValueKey('hero_${activeLesson.id}_$isLive'),
        onTap: () => onLessonTap(activeLesson),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _StatusEyebrow(
                  label: eyebrow,
                  color: spec.hasBadge
                      ? spec.color
                      : (isLive ? colors.accent : colors.textSecondary),
                  icon: isLive
                      ? Icons.play_circle_outline
                      : Icons.upcoming_outlined,
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (isLive ? colors.accent : colors.surfaceNested)
                        .withValues(alpha: isLive ? 0.12 : 1.0),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isLive
                          ? colors.accent.withValues(alpha: 0.35)
                          : colors.border,
                    ),
                  ),
                  child: Text(
                    countdownText,
                    style: tabularStyle(
                      TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isLive ? colors.accent : colors.textPrimary,
                      ),
                    ),
                  ),
                ),
                if (spec.hasBadge) LessonStatusBadge(spec: spec, compact: true),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 4,
                  height: 32,
                  decoration: BoxDecoration(
                    color: spec.hasBadge ? spec.color : tint.stripe,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    subjectTitle,
                    style: tabularStyle(
                      TextStyle(
                        fontSize: 28,
                        height: 1.12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.6,
                        color: spec.isCancelled
                            ? colors.textSecondary
                            : colors.textPrimary,
                        decoration: spec.isCancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                ),
                if (!spec.hasBadge && room.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tint.surface,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: tint.stripe.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Text(
                      room,
                      style: tabularStyle(
                        TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: tint.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (subjectLong.isNotEmpty && subjectLong != subjectTitle) ...[
              const SizedBox(height: 4),
              Text(
                subjectLong,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: colors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _MetaChip(
                  icon: Icons.schedule_outlined,
                  text: timeRange,
                  isTabular: true,
                ),
                if (room.isNotEmpty && spec.hasBadge)
                  _MetaChip(
                    icon: Icons.meeting_room_outlined,
                    text: room,
                  ),
                if (teacher.isNotEmpty)
                  _MetaChip(
                    icon: Icons.person_outline,
                    text: teacher,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: status.progress,
                minHeight: 6,
                backgroundColor: colors.surfaceNested,
                valueColor: AlwaysStoppedAnimation<Color>(
                  spec.hasBadge ? spec.color : colors.accent,
                ),
              ),
            ),
            if (isLive && status.nextLesson != null) ...[
              const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final next = status.nextLesson!;
                  final nextSubject = formatLessonEntities(next.subjects);
                  final nextRoom = formatLessonEntities(next.rooms);
                  final nextTime = formatUntisTime(next.startTime);
                  final parts = [
                    'Danach:',
                    if (nextSubject.isNotEmpty) nextSubject,
                    if (nextRoom.isNotEmpty) nextRoom,
                    'ab $nextTime',
                  ];
                  return Text(
                    parts.join(' · '),
                    style: tabularStyle(
                      TextStyle(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      );
    }

    return AnimatedSwitcher(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 220),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: content,
    );
  }
}

class _StatusEyebrow extends StatelessWidget {
  const _StatusEyebrow({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.text,
    this.isTabular = false,
  });

  final IconData icon;
  final String text;
  final bool isTabular;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: colors.textSecondary,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: colors.textSecondary),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: isTabular ? tabularStyle(style) : style,
          ),
        ),
      ],
    );
  }
}

class _AbsencesCard extends StatefulWidget {
  const _AbsencesCard({
    required this.controller,
    required this.now,
    this.onPrintOverride,
  });

  final AppController controller;
  final DateTime now;
  final Future<void> Function(Uint8List pdfBytes)? onPrintOverride;

  @override
  State<_AbsencesCard> createState() => _AbsencesCardState();
}

class _AbsencesCardState extends State<_AbsencesCard> {
  Future<void> _handleQuickPrint() async {
    await showQuickPrintExcuseSheet(
      context: context,
      controller: widget.controller,
      absences: widget.controller.openAbsences,
      onPrintOverride: widget.onPrintOverride,
      issueDate: widget.now,
    );
  }

  void _handleReport() {
    widget.controller.setPendingAction('report');
    GoRouter.maybeOf(context)?.go('/absences?action=report');
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final colors = context.colors;
    final openAbsences = controller.openAbsences;
    final excusedCount = controller.absences.length - openAbsences.length;
    final permissionNotice = controller.permissionNotices['absences'];

    DateTime? nearestDeadline;
    for (final absence in openAbsences) {
      final dl = TimetableAnalyzer.computeAbsenceDeadline(
        absence,
        defaultDays: controller.settings.excuseDeadlineDays,
      );
      if (nearestDeadline == null || dl.isBefore(nearestDeadline)) {
        nearestDeadline = dl;
      }
    }

    final todayOnly = DateTime(widget.now.year, widget.now.month, widget.now.day);
    final deadlineDaysLeft = nearestDeadline != null
        ? DateTime(
            nearestDeadline.year,
            nearestDeadline.month,
            nearestDeadline.day,
          ).difference(todayOnly).inDays
        : null;

    return _BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Abwesenheiten',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: colors.textPrimary,
                ),
              ),
              if (openAbsences.isNotEmpty)
                _StatusPill(
                  icon: Icons.warning_amber_rounded,
                  label: '${openAbsences.length} offen',
                  color: colors.signalDanger,
                )
              else
                _StatusPill(
                  icon: Icons.check_circle_outline,
                  label: 'Alles entschuldigt',
                  color: colors.signalSuccess,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${openAbsences.length}',
                style: tabularStyle(
                  TextStyle(
                    fontSize: 30,
                    height: 1.05,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                    color: openAbsences.isNotEmpty
                        ? colors.signalDanger
                        : colors.textPrimary,
                  ),
                ),
              ),
              Text(
                'Entschuldigt: $excusedCount',
                style: tabularStyle(
                  TextStyle(
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          if (nearestDeadline != null && deadlineDaysLeft != null) ...[
            const SizedBox(height: 8),
            _StatusPill(
              icon: Icons.event_outlined,
              label: deadlineDaysLeft < 0
                  ? 'Frist überfällig (${nearestDeadline.day.toString().padLeft(2, '0')}.${nearestDeadline.month.toString().padLeft(2, '0')}.)'
                  : 'Frist ${nearestDeadline.day.toString().padLeft(2, '0')}.${nearestDeadline.month.toString().padLeft(2, '0')}. ($deadlineDaysLeft T.)',
              color: deadlineDaysLeft <= 2
                  ? colors.signalDanger
                  : colors.signalChange,
            ),
          ],
          if (permissionNotice != null && permissionNotice.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              permissionNotice,
              style: TextStyle(
                fontSize: 12,
                color: colors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => unawaited(_handleQuickPrint()),
                icon: const Icon(Icons.print_outlined, size: 17),
                label: const Text('Schnelldruck'),
              ),
              OutlinedButton.icon(
                onPressed: _handleReport,
                icon: const Icon(Icons.edit_calendar_outlined, size: 17),
                label: const Text('Melden'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: tabularStyle(
                TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayLessonsCard extends StatelessWidget {
  const _TodayLessonsCard({
    required this.lessons,
    required this.currentLessonId,
    required this.onLessonTap,
  });

  final List<UntisLesson> lessons;
  final int? currentLessonId;
  final ValueChanged<UntisLesson> onLessonTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sorted = List<UntisLesson>.from(lessons)
      ..sort((a, b) {
        final s = a.startTime.compareTo(b.startTime);
        if (s != 0) return s;
        final e = a.endTime.compareTo(b.endTime);
        if (e != 0) return e;
        return a.id.compareTo(b.id);
      });

    return _BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Heute',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              Text(
                '${sorted.length} Std.',
                style: tabularStyle(
                  TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (sorted.isEmpty)
            Text(
              'Heute kein Unterricht',
              style: TextStyle(
                fontSize: 13,
                color: colors.textSecondary,
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < sorted.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: colors.border),
                  _TodayLessonRow(
                    lesson: sorted[i],
                    isCurrent: sorted[i].id == currentLessonId,
                    onTap: () => onLessonTap(sorted[i]),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _TodayLessonRow extends StatelessWidget {
  const _TodayLessonRow({
    required this.lesson,
    required this.isCurrent,
    required this.onTap,
  });

  final UntisLesson lesson;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final spec = resolveLessonStatus(lesson, colors, isCurrent: isCurrent);
    final subject = formatLessonEntities(lesson.subjects);
    final displaySubject = subject.isNotEmpty
        ? subject
        : (lesson.lessonText?.trim().isNotEmpty == true
            ? lesson.lessonText!.trim()
            : 'Stunde');
    final tint = subjectTintFor(displaySubject, Theme.of(context).brightness);
    final barColor = spec.hasBadge
        ? spec.color
        : (isCurrent ? colors.accent : tint.stripe);
    final room = formatLessonEntities(lesson.rooms);
    final teacher = formatLessonEntities(lesson.teachers);
    final subtitleParts = [
      if (room.isNotEmpty) room,
      if (teacher.isNotEmpty) teacher,
    ];

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 3.5,
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatUntisTime(lesson.startTime),
                    style: tabularStyle(
                      TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    formatUntisTime(lesson.endTime),
                    style: tabularStyle(
                      TextStyle(
                        fontSize: 11,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (!spec.hasBadge)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tint.surface,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              displaySubject,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: tint.text,
                              ),
                            ),
                          )
                        else
                          Text(
                            displaySubject,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: spec.isCancelled
                                  ? colors.textSecondary
                                  : colors.textPrimary,
                              decoration: spec.isCancelled
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                        if (spec.hasBadge)
                          LessonStatusBadge(spec: spec, compact: true),
                      ],
                    ),
                    if (subtitleParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                size: 18,
                color: colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpcomingTaskItem {
  const _UpcomingTaskItem({
    required this.date,
    required this.isExam,
    required this.subject,
    required this.title,
  });

  final int date;
  final bool isExam;
  final String subject;
  final String title;
}

class _UpcomingTasksCard extends StatelessWidget {
  const _UpcomingTasksCard({
    required this.exams,
    required this.homeworks,
    required this.now,
    this.onOpenTasks,
  });

  final List<UntisExam> exams;
  final List<UntisHomework> homeworks;
  final DateTime now;
  final VoidCallback? onOpenTasks;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final todayInt = formatUntisDate(DateTime(now.year, now.month, now.day));

    final items = <_UpcomingTaskItem>[
      for (final exam in exams)
        if (exam.date >= todayInt)
          _UpcomingTaskItem(
            date: exam.date,
            isExam: true,
            subject: exam.subject,
            title: exam.name.isNotEmpty ? exam.name : exam.examType,
          ),
      for (final hw in homeworks)
        if (!hw.completed && hw.dueDate >= todayInt)
          _UpcomingTaskItem(
            date: hw.dueDate,
            isExam: false,
            subject: hw.subject,
            title: hw.text,
          ),
    ]..sort((a, b) => a.date.compareTo(b.date));

    final topThree = items.take(3).toList(growable: false);

    return _BentoCard(
      onTap: onOpenTasks,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Prüfungen & Aufgaben',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              if (items.isNotEmpty)
                Text(
                  '${items.length}',
                  style: tabularStyle(
                    TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (topThree.isEmpty)
            Text(
              'Keine anstehenden Prüfungen oder Aufgaben',
              style: TextStyle(
                fontSize: 13,
                color: colors.textSecondary,
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < topThree.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: colors.border),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Builder(
                      builder: (context) {
                        final item = topThree[i];
                        final parsed = parseUntisDate(item.date);
                        final dateStr =
                            '${parsed.day.toString().padLeft(2, '0')}.${parsed.month.toString().padLeft(2, '0')}.';
                        final accent =
                            item.isExam ? colors.signalChange : colors.accent;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              dateStr,
                              style: tabularStyle(
                                TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (item.subject.isNotEmpty)
                                        Text(
                                          item.subject,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: colors.textPrimary,
                                          ),
                                        ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.12),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          item.isExam ? '★ Prüfung' : 'Aufgabe',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: accent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (item.title.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      item.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _InboxPreviewCard extends StatelessWidget {
  const _InboxPreviewCard({
    required this.messages,
    required this.unreadCount,
    this.onOpenMessages,
  });

  final List<UntisMessage> messages;
  final int unreadCount;
  final VoidCallback? onOpenMessages;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    UntisMessage? latest;
    if (messages.isNotEmpty) {
      final sorted = List<UntisMessage>.from(messages)
        ..sort((a, b) {
          final da = a.sentDateTime;
          final db = b.sentDateTime;
          if (da == null && db == null) return b.id.compareTo(a.id);
          if (da == null) return 1;
          if (db == null) return -1;
          return db.compareTo(da);
        });
      latest = sorted.first;
    }

    return _BentoCard(
      onTap: onOpenMessages,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Postfach',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: unreadCount > 0
                      ? colors.accent.withValues(alpha: 0.12)
                      : colors.surfaceNested,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: unreadCount > 0
                        ? colors.accent.withValues(alpha: 0.35)
                        : colors.border,
                  ),
                ),
                child: Text(
                  unreadCount > 0 ? '$unreadCount ungelesen' : '0 ungelesen',
                  style: tabularStyle(
                    TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: unreadCount > 0
                          ? colors.accent
                          : colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (latest == null)
            Text(
              'Keine Nachrichten vorhanden',
              style: TextStyle(
                fontSize: 13,
                color: colors.textSecondary,
              ),
            )
          else ...[
            if (latest.sender.isNotEmpty)
              Text(
                latest.sender,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.textSecondary,
                ),
              ),
            if (latest.subject.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                latest.subject,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: latest.isRead ? FontWeight.w500 : FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
            ],
            if (latest.body.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                latest.body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
