import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/absence_stats.dart';
import 'package:units/core/services/timetable_analyzer.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/widgets/search_launcher.dart';
import 'package:units/features/absences/absence_gauge.dart';
import 'package:units/features/grades/grade_prompt_sheet.dart';
import 'package:units/features/home/home_customizer.dart';
import 'package:units/features/home/planner_cards.dart';
import 'package:units/features/home/watch_install_card.dart';
import 'package:units/features/timetable/lesson_details.dart';
import 'package:units/features/timetable/lesson_style.dart';
import 'package:units/features/timetable/timetable_screen.dart';
import 'package:units/features/timetable/week_grid.dart';
import 'package:units/features/eduvidual/eduvidual_ui.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

/// Dashboard: what's happening now, today, and what needs attention.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final now = NowScope.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final twoColumns = width >= 900;
    // Big desktop windows: the side cards split into two columns.
    final threeColumns = width >= 1600;
    final summary = controller.absenceSummary;

    Widget? card(String id) => switch (id) {
          'now' => _NowCard(controller: controller, now: now),
          'day' => _DayCard(controller: controller, now: now),
          'absences' => _AbsenceCard(summary: summary),
          'due' => DueTodayCard(controller: controller, now: now),
          'news' => NewsCard(controller: controller),
          'exams' => _ExamCard(controller: controller, now: now),
          'changes' => _ChangesCard(controller: controller, now: now),
          'homework' => _HomeworkCard(controller: controller, now: now),
          'eduvidual' => EduvidualHomeCard(controller: controller),
          'holidays' => HolidayCard(controller: controller, now: now),
          'messages' => controller.unreadMessageCount > 0
              ? _MessagesCard(count: controller.unreadMessageCount)
              : null,
          _ => null,
        };
    const mainIds = {'now', 'day'};
    final visible = controller.settings.visibleHomeCards;
    final prompt = controller.gradePrompts.isNotEmpty ? _GradePromptCard(controller: controller) : null;
    final mainCards = <Widget>[
      for (final id in visible.where(mainIds.contains)) ?card(id),
    ];
    final sideCards = <Widget>[
      ?prompt,
      for (final id in visible.where((id) => !mainIds.contains(id))) ?card(id),
    ];
    final allCards = <Widget>[
      ?prompt,
      for (final id in visible) ?card(id),
    ];

    Widget column(List<Widget> cards) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final card in cards) ...[card, const SizedBox(height: 12)],
          ],
        );

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: controller.refreshAll,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            ContentWidth(
              maxWidth: threeColumns ? 1680 : 1200,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Header(controller: controller, now: now),
                    if (summary.severity.isWarning) ...[
                      AbsenceWarningBanner(
                        summary: summary,
                        onExcuse: () => context.go('/absences?action=quickprint'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    const WatchInstallCard(),
                    if (threeColumns && mainCards.isNotEmpty && sideCards.length > 1)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: column(mainCards)),
                          const SizedBox(width: 12),
                          // ponytail: alternate cards; balance by height if one column runs long.
                          Expanded(flex: 2, child: column([for (var i = 0; i < sideCards.length; i += 2) sideCards[i]])),
                          const SizedBox(width: 12),
                          Expanded(flex: 2, child: column([for (var i = 1; i < sideCards.length; i += 2) sideCards[i]])),
                        ],
                      )
                    else if (twoColumns && mainCards.isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 3, child: column(mainCards)),
                          const SizedBox(width: 12),
                          Expanded(flex: 2, child: column(sideCards)),
                        ],
                      )
                    else
                      column(allCards),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => showHomeCustomizer(context, controller),
                        icon: const Icon(Icons.dashboard_customize_outlined, size: 18),
                        label: Text(context.l10n.homeCustomize),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    final colors = context.colors;
    final profile = controller.activeProfile;
    final firstName = (profile?.effectiveStudentName ?? '').split(' ').first;
    final greeting = now.hour < 11
        ? l10n.homeGreetingMorning(firstName)
        : now.hour >= 18
            ? l10n.homeGreetingEvening(firstName)
            : l10n.homeGreetingDay(firstName);
    final synced = controller.lastSyncedAt;
    final compact = context.windowSize == WindowSize.compact;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 0, 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  style: theme.textTheme.headlineMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    dates.full(now),
                    if (synced != null)
                      l10n.homeSynced(dates.relative(synced, now, l10n)),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SearchIconButton(),
          IconButton(
            tooltip: l10n.timetableRefresh,
            onPressed: controller.isSyncing ? null : controller.refreshAll,
            icon: controller.isSyncing
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: colors.textTertiary),
                  )
                : const Icon(Icons.refresh),
          ),
          if (compact && profile != null)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: controller.showProfilePicker,
                child: Tooltip(
                  message: l10n.profilesSwitch,
                  child: ProfileAvatar(profile: profile, size: 38),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Hero card with live progress (driven by [NowScope]).
class _NowCard extends StatelessWidget {
  const _NowCard({required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dates = Dates.of(context);
    final today = controller.displayLessons(controller.todayLessons);
    final status = TimetableAnalyzer.resolveCurrentStatus(today, now);
    final next = controller.nextSchoolDay;

    String eyebrow;
    String title;
    String subtitle = '';
    double? progress;
    String? trailing;
    UntisLesson? focus;
    UntisLesson? after;

    final current = status.currentLesson;
    if (current != null) {
      focus = current;
      eyebrow = l10n.homeNow;
      title = _subjectName(controller, current);
      subtitle = _where(current);
      progress = status.progress;
      trailing = l10n.homeRemaining(status.remainingMinutes ?? 0);
      after = status.nextLesson;
    } else if (status.nextLesson != null) {
      focus = status.nextLesson;
      final next = status.nextLesson!;
      eyebrow = status.isInBreak
          ? l10n.homeBreakUntil(formatUntisTime(next.startTime))
          : l10n.homeBeforeSchool;
      title = _subjectName(controller, next);
      subtitle = _where(next);
      trailing = l10n.homeStartsIn(status.minutesUntilNext ?? 0);
    } else if (today.isNotEmpty && status.isSchoolOver) {
      eyebrow = l10n.homeSchoolOver;
      title = l10n.homeSchoolOverHint;
      if (next != null) {
        subtitle = l10n.homeNextSchoolDay(dates.full(next.$1));
        after = next.$2.firstWhere((l) => !l.isCancelled, orElse: () => next.$2.first);
      }
    } else {
      eyebrow = l10n.homeNoSchoolToday;
      title = next != null ? dates.weekdayLong(next.$1) : l10n.timetableEmptyWeek;
      if (next != null) {
        subtitle = l10n.homeNextSchoolDay(dates.full(next.$1));
        after = next.$2.firstWhere((l) => !l.isCancelled, orElse: () => next.$2.first);
      }
    }

    final kind = focus != null ? lessonKindOf(focus) : LessonKind.regular;
    final colors = context.colors;
    final theme = Theme.of(context);

    return Semantics(
      container: true,
      child: Material(
        borderRadius: BorderRadius.circular(AppTheme.radiusLarge + 4),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(gradient: BrandColors.gradient),
          child: InkWell(
            onTap: focus == null
                ? () => context.go('/timetable')
                : () => showLessonDetails(context, focus!),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: current != null ? const Color(0xFF4ADE80) : Colors.white70,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          eyebrow.toUpperCase(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ),
                      if (kind.isNotable)
                        Pill(label: kind.label(l10n), color: Colors.white, icon: kind.icon),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      decoration: focus?.isCancelled == true ? TextDecoration.lineThrough : null,
                      decorationColor: Colors.white,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                  ],
                  if (focus != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      '${formatUntisTime(focus.startTime)}–${formatUntisTime(focus.endTime)}',
                      style: tabularStyle(const TextStyle(color: Colors.white70, fontSize: 13)),
                    ),
                  ],
                  if (progress != null) ...[
                    const SizedBox(height: 16),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: progress),
                      duration: context.motion(const Duration(milliseconds: 800)),
                      curve: Curves.easeOut,
                      builder: (context, value, _) => ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: value,
                          minHeight: 8,
                          backgroundColor: Colors.white24,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                  if (trailing != null || after != null) ...[
                    const SizedBox(height: 12),
                    Builder(builder: (context) {
                      final large = context.largeText;
                      final time = trailing == null
                          ? null
                          : Text(
                              trailing,
                              style: tabularStyle(const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              )),
                            );
                      final next = after == null
                          ? null
                          : Text(
                              '${l10n.homeNext}: ${after.subjectLabel} · ${formatUntisTime(after.startTime)}'
                              '${after.rooms.isNotEmpty ? ' · ${formatEntities(after.rooms)}' : ''}',
                              maxLines: large ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: large ? TextAlign.start : TextAlign.end,
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                            );
                      // Large text: one line each instead of squeezing both.
                      if (large) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [?time, if (time != null && next != null) const SizedBox(height: 4), ?next],
                        );
                      }
                      return Row(children: [?time, const Spacer(), if (next != null) Flexible(child: next)]);
                    }),
                  ],
                  if (focus == null && after == null && colors.isDark) const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _subjectName(AppController controller, UntisLesson lesson) =>
      controller.subjectName(lesson);

  static String _where(UntisLesson lesson) => [
        formatEntities(lesson.rooms),
        formatEntities(lesson.teachers),
      ].where((s) => s.isNotEmpty).join(' · ');
}

/// Today's lessons, or the next school day's once today is over.
class _DayCard extends StatelessWidget {
  const _DayCard({required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final dates = Dates.of(context);
    final colors = context.colors;
    final todayInt = formatUntisDate(now);
    final next = controller.nextSchoolDay;
    final todayLessons = controller.todayLessons;
    final showToday = todayLessons.isNotEmpty &&
        (next == null || formatUntisDate(next.$1) == todayInt);
    final day = showToday ? now : next?.$1;
    final lessons = controller.displayLessons(showToday ? todayLessons : (next?.$2 ?? const []));
    final options = displayOptionsFor(controller);
    final title = day == null
        ? l10n.homeToday
        : formatUntisDate(day) == todayInt
            ? l10n.homeToday
            : formatUntisDate(day) == formatUntisDate(now.add(const Duration(days: 1)))
                ? l10n.commonTomorrow
                : dates.weekdayLong(day);
    final activeCount = lessons.where((l) => !l.isCancelled).fold<int>(0, (n, l) => n + l.periodCount);

    return SectionCard(
      title: title,
      icon: Icons.today_outlined,
      trailing: Text(
        l10n.homeTodayCount(activeCount),
        style: TextStyle(fontSize: 12, color: colors.textTertiary),
      ),
      child: lessons.isEmpty
          ? (controller.isSyncing
              ? Column(children: [
                  for (var i = 0; i < 4; i++)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: SkeletonBox(height: 40, radius: 12),
                    ),
                ])
              : EmptyState(
                  icon: Icons.wb_sunny_outlined,
                  title: l10n.timetableEmptyDay,
                  compact: true,
                ))
          : Column(
              children: [
                for (final lesson in lessons)
                  _LessonRow(lesson: lesson, now: now, options: options),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => context.go('/timetable'),
                    icon: const Icon(Icons.calendar_view_week_outlined, size: 18),
                    label: Text(l10n.homeOpenTimetable),
                  ),
                ),
              ],
            ),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson, required this.now, required this.options});

  final UntisLesson lesson;
  final DateTime now;
  final TimetableDisplayOptions options;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = context.l10n;
    final tint = lessonTint(lesson, Theme.of(context).brightness,
        webUntisColors: options.webUntisColors);
    final kind = lessonKindOf(lesson);
    final timing = lessonTimingOf(lesson, now);
    final cancelled = kind == LessonKind.cancelled;
    final current = timing == LessonTiming.current && !cancelled;
    final past = timing == LessonTiming.past && options.dimPast;
    final key = TimetableDisplayOptions.keyOf(lesson.date, lesson.subjectKey);
    final hasExam = kind == LessonKind.exam || options.examKeys.contains(key);
    final hasHomework = options.homeworkKeys.contains(key);
    final stacked = context.largeText;

    Widget row = InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showLessonDetails(context, lesson),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: current
            ? BoxDecoration(
                color: colors.accent.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.accent.withValues(alpha: 0.5)),
              )
            : null,
        child: Row(
          children: [
            SizedBox(
              width: context.scaled(48),
              child: Text(
                formatUntisTime(lesson.startTime),
                style: tabularStyle(TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: current ? colors.accent : colors.textSecondary,
                )),
              ),
            ),
            Container(
              width: 4,
              height: 28.0 + (lesson.periodCount - 1) * 10,
              decoration: BoxDecoration(
                color: cancelled ? colors.statusCancelled : tint.stripe,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lesson.subjects.isNotEmpty && lesson.subjects.first.longName.isNotEmpty
                        ? lesson.subjects.first.longName
                        : lesson.subjectLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cancelled ? colors.textTertiary : colors.textPrimary,
                      decoration: cancelled ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  Text(
                    [formatEntities(lesson.rooms), formatEntities(lesson.teachers)]
                        .where((s) => s.isNotEmpty)
                        .join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: lesson.isRoomChanged ? colors.statusRoomChange : colors.textSecondary,
                    ),
                  ),
                  if (stacked && (kind.isNotable || hasExam)) ...[
                    const SizedBox(height: 4),
                    Pill(
                      label: (hasExam ? LessonKind.exam : kind).label(l10n),
                      color: (hasExam ? LessonKind.exam : kind).color(colors),
                      dense: true,
                    ),
                  ],
                ],
              ),
            ),
            if (hasHomework)
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(
                  Icons.edit_note_rounded,
                  size: 18,
                  color: colors.statusHomework,
                  semanticLabel: l10n.statusHomework,
                ),
              ),
            if (!stacked && (kind.isNotable || hasExam))
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Pill(
                  label: (hasExam ? LessonKind.exam : kind).label(l10n),
                  color: (hasExam ? LessonKind.exam : kind).color(colors),
                  dense: true,
                ),
              ),
          ],
        ),
      ),
    );
    if (past) row = Opacity(opacity: colors.pastOpacity + 0.1, child: row);
    // Status shown only by color (a different room) is spoken as well.
    if (lesson.isRoomChanged && !kind.isNotable) {
      row = Semantics(hint: LessonKind.roomChange.label(l10n), child: row);
    }
    return row;
  }
}

class _AbsenceCard extends StatelessWidget {
  const _AbsenceCard({required this.summary});

  final AbsenceSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final severity = summary.severity;
    return SectionCard(
      onTap: () => context.go('/absences'),
      borderColor: severity.isWarning ? severity.color : null,
      child: Row(
        children: [
          AbsenceGauge(summary: summary, size: 92),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.absencesUnexcusedTitle, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  l10n.absencesOpenEntries(summary.openEntries),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                Text(
                  absenceLevelText(l10n, summary),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: severity.isWarning ? severity.color : null,
                    fontWeight: severity.isWarning ? FontWeight.w700 : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final exams = controller.upcomingExams;
    final today = DateTime(now.year, now.month, now.day);

    return SectionCard(
      title: l10n.homeNextExam,
      icon: Icons.star_outline_rounded,
      onTap: () => context.go('/tasks?tab=exams'),
      child: exams.isEmpty
          ? Text(l10n.homeNoExams, style: theme.textTheme.bodySmall)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, exam) in exams.take(3).indexed)
                  Builder(builder: (context) {
                    final day = parseUntisDate(exam.date);
                    final days = day.difference(today).inDays;
                    final first = i == 0;
                    return Padding(
                      padding: EdgeInsets.only(bottom: first ? 10 : 6),
                      child: Row(
                        children: [
                          DateBadge(date: day, color: colors.statusExam, large: first, strong: first),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  [
                                    if (exam.subject.isNotEmpty) exam.subject,
                                    exam.name.isNotEmpty ? exam.name : exam.examType,
                                  ].join(' · '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: first ? theme.textTheme.titleSmall : theme.textTheme.bodyMedium,
                                ),
                                Text(
                                  l10n.homeExamIn(days),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: days <= 2 ? FontWeight.w700 : FontWeight.w500,
                                    color: days <= 2 ? colors.statusExam : colors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                if (exams.length > 3)
                  Text(
                    l10n.homeMoreExams(exams.length - 3),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
    );
  }
}

class _ChangesCard extends StatelessWidget {
  const _ChangesCard({required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final dates = Dates.of(context);
    final theme = Theme.of(context);
    final horizon = formatUntisDate(now.add(const Duration(days: 7)));
    final changes = controller
        .displayLessons(controller.knownLessons)
        .where((l) =>
            l.endDateTime.isAfter(now) &&
            l.date <= horizon &&
            lessonKindOf(l) != LessonKind.regular &&
            lessonKindOf(l) != LessonKind.special)
        .toList();

    return SectionCard(
      title: l10n.homeChanges,
      icon: Icons.change_circle_outlined,
      trailing: changes.isEmpty
          ? null
          : Pill(label: l10n.homeChangesCount(changes.length), color: colors.signalChange, dense: true),
      child: changes.isEmpty
          ? Text(l10n.homeChangesEmpty, style: theme.textTheme.bodySmall)
          : Column(
              children: [
                for (final lesson in changes.take(4))
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => showLessonDetails(context, lesson),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Icon(lessonKindOf(lesson).icon,
                              size: 18, color: lessonKindOf(lesson).color(colors)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${lesson.subjectLabel} · ${lessonKindOf(lesson).label(l10n)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          Text(
                            '${dates.weekdayShort(lesson.day)} ${formatUntisTime(lesson.startTime)}',
                            style: tabularStyle(theme.textTheme.bodySmall!),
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

class _HomeworkCard extends StatelessWidget {
  const _HomeworkCard({required this.controller, required this.now});

  final AppController controller;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final dates = Dates.of(context);
    final theme = Theme.of(context);
    final due = controller.openHomeworks;
    if (due.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: l10n.homeHomework,
      icon: Icons.edit_note_rounded,
      onTap: () => context.go('/tasks?tab=homework'),
      child: Column(
        children: [
          for (final hw in due.take(4))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 5),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: colors.statusHomework, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${hw.subject.isNotEmpty ? '${hw.subject}: ' : ''}${hw.text}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium,
                        ),
                        if (context.largeText)
                          Text(dates.medium(parseUntisDate(hw.dueDate)), style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (!context.largeText) ...[
                    const SizedBox(width: 8),
                    Text(
                      dates.medium(parseUntisDate(hw.dueDate)),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _GradePromptCard extends StatelessWidget {
  const _GradePromptCard({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final prompts = controller.gradePrompts;
    return SectionCard(
      color: colors.accent.withValues(alpha: 0.08),
      borderColor: colors.accent.withValues(alpha: 0.4),
      child: ActionRow(
        leading: Icon(Icons.quiz_outlined, color: colors.accent),
        text: Text(
          l10n.homeGradePrompts(prompts.length),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        action: FilledButton(
          onPressed: () => unawaited(showGradePromptSheet(context, prompts)),
          child: Text(l10n.homeGradePromptsAction),
        ),
      ),
    );
  }
}

class _MessagesCard extends StatelessWidget {
  const _MessagesCard({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      onTap: () => context.go('/messages'),
      child: Row(
        children: [
          Badge.count(count: count, child: const Icon(Icons.mail_outline_rounded)),
          const SizedBox(width: 14),
          Expanded(child: Text(context.l10n.homeMessages(count))),
          Icon(Icons.chevron_right, color: context.colors.textTertiary),
        ],
      ),
    );
  }
}
