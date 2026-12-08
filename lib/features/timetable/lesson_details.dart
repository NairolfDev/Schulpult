import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/planner.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/share_service.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/timetable/lesson_style.dart';
import 'package:units/features/planner/lesson_planner_section.dart';
import 'package:units/features/eduvidual/materials_ui.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

/// Opens the details of [lesson] as an overlay that closes on outside tap,
/// Esc or swipe down. Phones get a bottom sheet, wide windows a popover next
/// to [anchor].
Future<void> showLessonDetails(
  BuildContext context,
  UntisLesson lesson, {
  Rect? anchor,
}) {
  final controller = AppScope.read(context);
  final width = MediaQuery.sizeOf(context).width;
  if (width < 600 || anchor == null || anchor == Rect.zero) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (sheetContext) => AppScope(
        controller: controller,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.62,
          minChildSize: 0.35,
          maxChildSize: 0.95,
          builder: (context, scroll) => SingleChildScrollView(
            controller: scroll,
            padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
            child: LessonDetailsContent(lesson: lesson),
          ),
        ),
      ),
    );
  }

  final l10n = context.l10n;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: l10n.commonClose,
    barrierColor: Colors.black.withValues(alpha: 0.18),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialogContext, _, _) {
      final screen = MediaQuery.sizeOf(dialogContext);
      const popoverWidth = 380.0;
      const margin = 12.0;
      final placeRight = anchor.right + margin + popoverWidth < screen.width;
      final left = placeRight
          ? anchor.right + margin
          : math.max(margin, anchor.left - margin - popoverWidth);
      final maxHeight = screen.height - 2 * margin;
      final top = anchor.top
          .clamp(margin, math.max(margin, screen.height - 420))
          .toDouble();
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: popoverWidth,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: maxHeight - (top - margin),
              ),
              child: Material(
                color: dialogContext.colors.surface,
                elevation: 12,
                shadowColor: Colors.black.withValues(alpha: 0.3),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppTheme.radiusLarge),
                  side: BorderSide(color: dialogContext.colors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: AppScope(
                  controller: controller,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: LessonDetailsContent(
                      lesson: lesson,
                      showClose: true,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Context menu for right-click / long-press on a lesson.
Future<void> showLessonContextMenu(
  BuildContext context,
  UntisLesson lesson,
  Rect anchor,
) async {
  final l10n = context.l10n;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final position = RelativeRect.fromRect(
    anchor.isEmpty ? anchor.inflate(1) : anchor,
    Offset.zero & overlay.size,
  );
  final teacher = lesson.teachers.isNotEmpty ? lesson.teachers.first : null;
  final room = lesson.rooms.isNotEmpty ? lesson.rooms.first : null;
  final klass = lesson.classes.isNotEmpty ? lesson.classes.first : null;
  final selected = await showMenu<String>(
    context: context,
    position: position,
    items: [
      PopupMenuItem(
        value: 'details',
        child: ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(context.l10n.commonDetails),
          dense: true,
        ),
      ),
      if (teacher != null && teacher.id != 0)
        PopupMenuItem(
          value: 'teacher',
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(l10n.detailsTeacherPlan),
            dense: true,
          ),
        ),
      if (room != null && room.id != 0)
        PopupMenuItem(
          value: 'room',
          child: ListTile(
            leading: const Icon(Icons.meeting_room_outlined),
            title: Text(l10n.detailsRoomPlan),
            dense: true,
          ),
        ),
      if (klass != null && klass.id != 0)
        PopupMenuItem(
          value: 'class',
          child: ListTile(
            leading: const Icon(Icons.groups_outlined),
            title: Text(l10n.detailsClassPlan),
            dense: true,
          ),
        ),
      PopupMenuItem(
        value: 'share',
        child: ListTile(
          leading: const Icon(Icons.ios_share),
          title: Text(l10n.shareLesson),
          dense: true,
        ),
      ),
    ],
  );
  if (!context.mounted || selected == null) return;
  switch (selected) {
    case 'share':
      await ShareService.text(lessonShareText(context, AppScope.read(context), lesson));
    case 'details':
      await showLessonDetails(context, lesson, anchor: anchor);
    case 'teacher':
      _openEntityPlan(context, teacher!, 2);
    case 'room':
      _openEntityPlan(context, room!, 4);
    case 'class':
      _openEntityPlan(context, klass!, 1);
  }
}

/// Plain text describing [lesson] for sharing.
String lessonShareText(BuildContext context, AppController controller, UntisLesson lesson) {
  final l10n = context.l10n;
  final dates = Dates.of(context);
  final room = formatEntities(lesson.rooms);
  final teacher = formatEntities(lesson.teachers, long: controller.settings.preferLongTeacherNames);
  final kind = lessonKindOf(lesson);
  return [
    controller.subjectName(lesson),
    '${dates.full(lesson.day)} · ${formatUntisTime(lesson.startTime)}–${formatUntisTime(lesson.endTime)}',
    [if (room.isNotEmpty) l10n.shareRoom(room), if (teacher.isNotEmpty) teacher].join(' · '),
    if (kind.isNotable) kind.label(l10n),
    if ((lesson.substText ?? '').isNotEmpty) lesson.substText!,
  ].where((line) => line.isNotEmpty).join('\n');
}

/// Opens the week plan of a teacher (2), class (1) or room (4) in Filter.
/// With [closeOverlay] the lesson popover/sheet is closed first.
void _openEntityPlan(BuildContext context, UntisEntity entity, int type, {bool closeOverlay = false}) {
  final router = GoRouter.maybeOf(context);
  if (closeOverlay) Navigator.of(context).maybePop();
  final normalized = UntisEntity(
    id: entity.id,
    name: entity.name,
    longName: entity.longName,
    type: entity.type != 0 ? entity.type : type,
  );
  router?.go('/filter', extra: normalized);
}

/// The body of the lesson overlay.
class LessonDetailsContent extends StatelessWidget {
  const LessonDetailsContent({
    super.key,
    required this.lesson,
    this.showClose = false,
  });

  final UntisLesson lesson;
  final bool showClose;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final colors = context.colors;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    final now = NowScope.of(context);
    final tint = lessonTint(
      lesson,
      theme.brightness,
      webUntisColors: controller.webUntisSubjectColors,
    );
    final kind = lessonKindOf(lesson);
    final timing = lessonTimingOf(lesson, now);
    final periods = TimetableAnalyzer.periodNumbers(
      lesson,
      controller.masterData.timegrid,
    );
    final exams = controller.examsForLesson(lesson);
    final homeworks = controller.homeworksForLesson(lesson);
    final title = controller.subjectName(lesson);
    final longTeachers = controller.settings.preferLongTeacherNames;

    String periodLabel() {
      if (periods.isEmpty) return '';
      if (periods.length == 1) return l10n.commonPeriodSingle(periods.first);
      return l10n.commonPeriodRange(periods.first, periods.last);
    }

    final timeLine = [
      '${formatUntisTime(lesson.startTime)}–${formatUntisTime(lesson.endTime)}',
      if (periodLabel().isNotEmpty) periodLabel(),
      dates.medium(lesson.day),
    ].join(' · ');

    Widget? timingInfo;
    if (timing == LessonTiming.current && !lesson.isCancelled) {
      final total = lesson.durationMinutes;
      final elapsed = now.difference(lesson.startDateTime).inSeconds / 60;
      final remaining = lesson.endDateTime.difference(now).inMinutes + 1;
      timingInfo = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Pill(
                label: l10n.statusCurrent,
                color: colors.accent,
                filled: true,
              ),
              const SizedBox(width: 8),
              Text(
                l10n.detailsRemaining(remaining),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: total <= 0 ? 1 : (elapsed / total).clamp(0.0, 1.0),
              minHeight: 6,
            ),
          ),
        ],
      );
    } else if (timing == LessonTiming.upcoming &&
        lesson.startDateTime.difference(now).inMinutes < 120) {
      timingInfo = Text(
        l10n.detailsStartsIn(
          lesson.startDateTime.difference(now).inMinutes + 1,
        ),
        style: theme.textTheme.bodySmall,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 6,
              height: 46,
              decoration: BoxDecoration(
                color: kind == LessonKind.cancelled
                    ? colors.statusCancelled
                    : tint.stripe,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      decoration: lesson.isCancelled
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    timeLine,
                    style: tabularStyle(theme.textTheme.bodySmall!),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: l10n.shareLesson,
              icon: const Icon(Icons.ios_share, size: 20),
              onPressed: () => ShareService.text(lessonShareText(context, controller, lesson)),
            ),
            if (showClose)
              IconButton(
                tooltip: l10n.commonClose,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (kind.isNotable)
              Pill(
                label: kind.label(l10n),
                color: kind.color(colors),
                icon: kind.icon,
              ),
            if (kind != LessonKind.exam && exams.isNotEmpty)
              Pill(
                label: l10n.statusExam,
                color: colors.statusExam,
                icon: LessonKind.exam.icon,
              ),
            if (homeworks.isNotEmpty)
              Pill(
                label: l10n.statusHomework,
                color: colors.statusHomework,
                icon: Icons.edit_note_rounded,
              ),
            if (lesson.isRoomChanged && kind != LessonKind.roomChange)
              Pill(
                label: l10n.statusRoomChange,
                color: colors.statusRoomChange,
                icon: LessonKind.roomChange.icon,
              ),
            if (timing == LessonTiming.past)
              Pill(label: l10n.statusPast, color: colors.textTertiary),
          ],
        ),
        if (timingInfo != null) ...[const SizedBox(height: 12), timingInfo],
        const SizedBox(height: 8),
        _EntityRow(
          icon: Icons.person_outline,
          label: l10n.detailsTeacher,
          entities: lesson.teachers,
          long: true,
          preferLong: longTeachers,
          changedColor: colors.statusSubstitution,
          onOpen: (e) => _openFromDetails(context, e, 2),
        ),
        _EntityRow(
          icon: Icons.meeting_room_outlined,
          label: l10n.detailsRoom,
          entities: lesson.rooms,
          changedColor: colors.statusRoomChange,
          onOpen: (e) => _openFromDetails(context, e, 4),
        ),
        _EntityRow(
          icon: Icons.groups_outlined,
          label: l10n.detailsClass,
          entities: lesson.classes,
          onOpen: (e) => _openFromDetails(context, e, 1),
        ),
        if ((lesson.studentGroup ?? '').isNotEmpty)
          _TextRow(
            icon: Icons.group_work_outlined,
            label: l10n.detailsGroup,
            text: lesson.studentGroup!,
          ),
        if ((lesson.substText ?? '').isNotEmpty)
          _TextRow(
            icon: Icons.swap_horiz_rounded,
            label: l10n.detailsSubstText,
            text: lesson.substText!,
            color: colors.statusSubstitution,
          ),
        if ((lesson.info ?? '').isNotEmpty)
          _TextRow(
            icon: Icons.info_outline,
            label: l10n.detailsInfo,
            text: lesson.info!,
          ),
        if ((lesson.lessonText ?? '').isNotEmpty)
          _TextRow(
            icon: Icons.menu_book_outlined,
            label: l10n.detailsLessonText,
            text: lesson.lessonText!,
          ),
        if (exams.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(l10n.detailsExams, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          for (final exam in exams)
            _InfoCard(
              icon: Icons.star_rounded,
              color: colors.statusExam,
              title: exam.name.isNotEmpty ? exam.name : exam.examType,
              subtitle: [
                if (exam.examType.isNotEmpty && exam.name.isNotEmpty)
                  exam.examType,
                if (exam.startTime > 0)
                  '${formatUntisTime(exam.startTime)}–${formatUntisTime(exam.endTime)}',
                if (exam.text.isNotEmpty) exam.text,
              ].join(' · '),
            ),
        ],
        if (homeworks.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(l10n.detailsHomework, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          for (final hw in homeworks)
            _InfoCard(
              icon: controller.planner.isHomeworkDone(hw) ? Icons.check_circle : Icons.edit_note_rounded,
              color: controller.planner.isHomeworkDone(hw)
                  ? colors.signalSuccess
                  : colors.statusHomework,
              title: hw.text.isNotEmpty ? hw.text : lesson.subjectLabel,
              subtitle: [
                if (hw.teacher.isNotEmpty) l10n.homeworkTeacher(hw.teacher),
                if (hw.remark.isNotEmpty) hw.remark,
              ].join(' · '),
            ),
        ],
        SubjectMaterialsSection(controller: controller, subject: lesson.subjectKey),
        LessonPlannerSection(
          key: ValueKey(NoteKeys.lesson(lesson)),
          lesson: lesson,
          controller: controller,
        ),
      ],
    );
  }

  void _openFromDetails(BuildContext context, UntisEntity entity, int type) =>
      _openEntityPlan(context, entity, type, closeOverlay: true);
}

class _EntityRow extends StatelessWidget {
  const _EntityRow({
    required this.icon,
    required this.label,
    required this.entities,
    this.long = false,
    this.preferLong = false,
    this.changedColor,
    this.onOpen,
  });

  final IconData icon;
  final String label;
  final List<UntisEntity> entities;
  final bool long;
  final bool preferLong;
  final Color? changedColor;
  final ValueChanged<UntisEntity>? onOpen;

  @override
  Widget build(BuildContext context) {
    if (entities.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: colors.textSecondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelSmall),
                for (final e in entities)
                  Row(
                    children: [
                      Flexible(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: e.displayName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: e.isReplaced && changedColor != null
                                      ? changedColor
                                      : colors.textPrimary,
                                ),
                              ),
                              if (long &&
                                  e.longName.isNotEmpty &&
                                  e.longName != e.name)
                                TextSpan(
                                  text: '  ${e.longName}',
                                  style: TextStyle(color: colors.textSecondary),
                                ),
                              if (e.isReplaced)
                                ..._insteadOf(
                                  l10n.detailsInsteadOf(e.orgName),
                                  e.orgName,
                                  colors.textTertiary,
                                ),
                            ],
                          ),
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      if (onOpen != null && e.id != 0)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: label,
                          icon: const Icon(
                            Icons.calendar_view_week_outlined,
                            size: 18,
                          ),
                          onPressed: () => onOpen!(e),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TextRow extends StatelessWidget {
  const _TextRow({
    required this.icon,
    required this.label,
    required this.text,
    this.color,
  });

  final IconData icon;
  final String label;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color ?? colors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelSmall),
                const SizedBox(height: 2),
                SelectableText(text, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                if (subtitle.isNotEmpty)
                  Text(subtitle, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "instead of MAY" with only the replaced name struck through.
List<InlineSpan> _insteadOf(String text, String name, Color color) {
  final plain = TextStyle(color: color);
  final index = name.isEmpty ? -1 : text.indexOf(name);
  if (index < 0) return [TextSpan(text: '  $text', style: plain)];
  return [
    TextSpan(text: '  ${text.substring(0, index)}', style: plain),
    TextSpan(
      text: name,
      style: plain.copyWith(decoration: TextDecoration.lineThrough),
    ),
    TextSpan(text: text.substring(index + name.length), style: plain),
  ];
}
