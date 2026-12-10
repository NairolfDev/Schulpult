import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/services/haptics.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/services/grade_calculator.dart';
import 'package:units/core/services/share_service.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/attachment_chip.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/eduvidual/eduvidual_ui.dart';
import 'package:units/features/eduvidual/materials_ui.dart';
import 'package:units/features/grades/grade_prompt_sheet.dart';
import 'package:units/features/planner/study_plan.dart';
import 'package:units/features/planner/todo_editor.dart';
import 'package:units/features/planner/todos_tab.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

/// The planner: personal tasks, exams (with countdown and study plans, plus
/// Eduvidual tests), homework (WebUntis and Eduvidual assignments together),
/// Eduvidual course materials and class register entries.
/// `?tab=mine|exams|homework|docs|classreg` selects the first tab.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  static const tabs = ['mine', 'exams', 'homework', 'docs', 'classreg'];

  /// The tab for a `?tab=` value. Eduvidual had its own tab up to 3.x;
  /// links and notifications scheduled back then land on the homework.
  static String? tabFor(String? requested) => requested == 'eduvidual' ? 'homework' : requested;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  String? _handledAction;
  GoRouteInformationProvider? _routes;
  RouteInformation? _link;
  int _links = 0;
  TabController? _tabs;
  String? _tabLink; // the last address naming a tab; a bare /tasks keeps the page
  String? _shown; // the address of the last build

  /// A link here (go or push) that names a tab opens it, also one to the
  /// address already shown after another tab was picked by hand. A router
  /// refresh (the controller notifies), the address the router reports back,
  /// a bare /tasks (the nav item again) or the tab already shown is none:
  /// the page stays as it is (a tab picked by hand, "neu" marks, a download).
  void _onRoute() {
    final info = _routes!.value;
    final tab = TasksScreen.tabFor(info.uri.queryParameters['tab']);
    if (identical(info, _link) || info.state is! RouteInformationState || info.uri.path != '/tasks' || tab == null) return;
    _link = info;
    if (_tabs?.index == math.max(0, TasksScreen.tabs.indexOf(tab))) return;
    setState(() => _links++);
  }

  @override
  void dispose() {
    _routes?.removeListener(_onRoute);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final routes = GoRouter.maybeOf(context)?.routeInformationProvider;
    if (routes != _routes) {
      _routes?.removeListener(_onRoute);
      _routes = routes?..addListener(_onRoute);
      _link = routes?.value; // opened this screen: the first build handles it
    }
    String? action;
    try {
      action = GoRouterState.of(context).uri.queryParameters['action'];
    } catch (_) {}
    if (action == 'new' && _handledAction != action) {
      _handledAction = action;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(showTodoEditor(context, AppScope.read(context)));
        GoRouter.maybeOf(context)?.go('/tasks?tab=mine');
      });
    } else if (action == null) {
      _handledAction = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = TasksScreen.tabs;
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final edu = controller.eduvidual;
    final openHomework = controller.openHomeworks.length + (edu.isConnected ? edu.open.length : 0);
    final exams = controller.upcomingExams.length + controller.eduvidualQuizzes.length;
    final openTodos = controller.planner.openTodos.length;
    final requested = TasksScreen.tabFor(_requestedTab(context));
    final initial = math.max(0, tabs.indexOf(requested ?? 'mine'));
    final location = _location(context);
    // Back or forward (the browser's address, which _onRoute skips) to one
    // naming another tab opens it; a refresh (same address) does not.
    if (requested != null && location != _shown && initial != _tabs?.index) _links++;
    _shown = location;
    if (requested != null) _tabLink = location;

    return DefaultTabController(
      // Every new link naming a tab opens it, also one to the tab the URL
      // names already (a search hit after switching tabs by hand).
      key: ValueKey('tasks-$_tabLink-$_links'),
      length: tabs.length,
      initialIndex: initial,
      child: Builder(builder: (context) {
        _tabs = DefaultTabController.of(context);
        return Scaffold(
          body: Column(
            children: [
              ContentWidth(child: PageHeader(title: l10n.tasksTitle)),
              ContentWidth(
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    Tab(text: '${l10n.tasksTabMine} ($openTodos)'),
                    Tab(text: '${l10n.tasksTabExams} ($exams)'),
                    Tab(text: '${l10n.tasksTabHomework} ($openHomework)'),
                    Tab(text: l10n.tasksTabDocs),
                    Tab(text: l10n.tasksTabClassReg),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: TabBarView(
                  children: [
                    TodosTab(controller: controller),
                    _ExamsTab(controller: controller),
                    _HomeworkTab(controller: controller),
                    MaterialsTab(controller: controller),
                    _ClassRegTab(controller: controller),
                  ],
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

String? _requestedTab(BuildContext context) => Uri.parse(_location(context)).queryParameters['tab'];

String _location(BuildContext context) {
  try {
    return GoRouterState.of(context).uri.toString();
  } catch (_) {
    return ''; // not inside a GoRouter (tests)
  }
}

Widget _issue(AppController controller, String module) {
  final issue = controller.issueFor(module);
  if (issue == null) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: ModuleIssueNotice(issue: issue, onRetry: controller.refreshAll),
  );
}

class _ExamsTab extends StatelessWidget {
  const _ExamsTab({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final now = NowScope.of(context);
    final upcoming = controller.upcomingExams;
    final upcomingIds = upcoming.map((e) => e.id).toSet();
    final past = controller.exams.where((e) => !upcomingIds.contains(e.id)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final prompts = controller.gradePrompts;
    final quizzes = controller.eduvidualQuizzes;

    return RefreshIndicator(
      onRefresh: controller.refreshAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          ContentWidth(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _issue(controller, AppModules.exams),
                if (upcoming.isEmpty && past.isEmpty && quizzes.isEmpty)
                  EmptyState(
                    icon: Icons.event_available_outlined,
                    title: l10n.tasksExamsEmpty,
                    message: l10n.tasksExamsEmptyHint,
                  ),
                if (upcoming.isNotEmpty) ...[
                  _ExamHero(exam: upcoming.first, now: now, controller: controller),
                  const SizedBox(height: 12),
                  for (final exam in upcoming.skip(1))
                    _ExamTile(exam: exam, now: now, controller: controller),
                ],
                if (quizzes.isNotEmpty) ...[
                  if (upcoming.isNotEmpty) const SizedBox(height: 8),
                  Text(l10n.examsEduvidualQuizzes, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  for (final q in quizzes) EduvidualEventTile(controller: controller, event: q),
                ],
                if (past.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(l10n.tasksPast, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  for (final exam in past.take(20))
                    _ExamTile(
                      exam: exam,
                      now: now,
                      controller: controller,
                      past: true,
                      prompt: prompts.where((p) => p.entry.examId == exam.id).firstOrNull,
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

String _countdown(AppLocalizations l10n, int days) => switch (days) {
      <= 0 => l10n.tasksExamCountdownToday,
      1 => l10n.tasksExamCountdownTomorrow,
      _ => l10n.tasksExamCountdownDays(days),
    };

void _shareExam(BuildContext context, AppController controller, UntisExam exam) {
  final subject = controller.subjectLongName(exam.subject);
  unawaited(ShareService.text(examShareText(
    context.l10n,
    Dates.of(context),
    exam,
    subject.isNotEmpty ? subject : exam.subject,
  )));
}

String _examTitle(AppController controller, UntisExam exam) {
  final subject = controller.subjectLongName(exam.subject);
  final name = exam.name.isNotEmpty ? exam.name : exam.examType;
  return [if (subject.isNotEmpty) subject else exam.subject, if (name.isNotEmpty) name]
      .where((s) => s.isNotEmpty)
      .join(' · ');
}

class _ExamHero extends StatelessWidget {
  const _ExamHero({required this.exam, required this.now, required this.controller});

  final UntisExam exam;
  final DateTime now;
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final dates = Dates.of(context);
    final day = parseUntisDate(exam.date);
    final days = day.difference(DateTime(now.year, now.month, now.day)).inDays;
    final color = colors.statusExam;

    return SectionCard(
      color: color.withValues(alpha: 0.08),
      borderColor: color.withValues(alpha: 0.35),
      child: Row(
        children: [
          Container(
            width: context.scaled(84, max: 1.6),
            height: context.scaled(84, max: 1.6),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  days <= 0 ? '!' : '$days',
                  style: tabularStyle(const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    height: 1,
                  )),
                ),
                if (days > 0)
                  Text(
                    l10n.commonDays(days),
                    style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _countdown(l10n, days).toUpperCase(),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: color),
                ),
                const SizedBox(height: 4),
                Text(_examTitle(controller, exam), style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  [
                    dates.full(day),
                    if (exam.startTime > 0)
                      l10n.tasksExamTime(formatUntisTime(exam.startTime), formatUntisTime(exam.endTime)),
                    if (exam.rooms.isNotEmpty) exam.rooms.join(', '),
                  ].join(' · '),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (exam.text.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(exam.text, style: Theme.of(context).textTheme.bodyMedium),
                ],
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (days > 0) StudyPlanButton(exam: exam, controller: controller),
                    IconButton(
                      tooltip: l10n.shareExam,
                      icon: const Icon(Icons.ios_share, size: 20),
                      onPressed: () => _shareExam(context, controller, exam),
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

class _ExamTile extends StatelessWidget {
  const _ExamTile({
    required this.exam,
    required this.now,
    required this.controller,
    this.past = false,
    this.prompt,
  });

  final UntisExam exam;
  final DateTime now;
  final AppController controller;
  final bool past;
  final GradePrompt? prompt;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final dates = Dates.of(context);
    final theme = Theme.of(context);
    final day = parseUntisDate(exam.date);
    final days = day.difference(DateTime(now.year, now.month, now.day)).inDays;
    final entry = controller.gradeBook.entries.where((e) => e.examId == exam.id).firstOrNull;
    final grade = entry?.resultGrade(controller.gradeBook.keyFor(entry.subject));
    final stacked = context.largeText;

    Widget tile = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SectionCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            DateBadge(date: day, color: colors.statusExam),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _examTitle(controller, exam),
                    style: theme.textTheme.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    [
                      dates.medium(day),
                      if (exam.startTime > 0) formatUntisTime(exam.startTime),
                      if (exam.rooms.isNotEmpty) exam.rooms.join(', '),
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                  if (!past && stacked) ...[
                    const SizedBox(height: 4),
                    Pill(label: _countdown(l10n, days), color: colors.statusExam, dense: true),
                  ],
                ],
              ),
            ),
            if (!past) ...[
              if (controller.planner.hasStudyPlan(exam.id))
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Tooltip(
                    message: l10n.studyPlanActive,
                    child: Icon(Icons.auto_awesome, size: 18, color: colors.statusExam),
                  ),
                ),
              if (!stacked) Pill(label: _countdown(l10n, days), color: colors.statusExam, dense: true),
              PopupMenuButton<int>(
                icon: Icon(Icons.more_vert, size: 20, color: colors.textTertiary),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 0,
                    child: Text(controller.planner.hasStudyPlan(exam.id)
                        ? l10n.studyPlanRemove
                        : l10n.studyPlanCreate),
                  ),
                  PopupMenuItem(value: 1, child: Text(l10n.shareExam)),
                ],
                onSelected: (value) {
                  if (value == 1) {
                    _shareExam(context, controller, exam);
                  } else if (controller.planner.hasStudyPlan(exam.id)) {
                    controller.planner.deleteStudyPlan(exam.id);
                  } else {
                    showStudyPlanDialog(context, controller, exam);
                  }
                },
              ),
            ]
            else if (prompt != null)
              stacked
                  ? IconButton(
                      tooltip: l10n.tasksExamRate,
                      icon: Icon(Icons.rate_review_outlined, color: colors.accent),
                      onPressed: () => unawaited(showGradePromptSheet(context, [prompt!])),
                    )
                  : TextButton(
                      onPressed: () => unawaited(showGradePromptSheet(context, [prompt!])),
                      child: Text(l10n.tasksExamRate),
                    )
            else if (grade != null)
              Pill(label: formatGradeValue(grade, context.localeTag), color: colors.accent, dense: true),
          ],
        ),
      ),
    );
    if (past && controller.settings.dimPastLessons) {
      tile = Opacity(opacity: 0.7, child: tile);
    }
    return tile;
  }
}

class _HomeworkTab extends StatefulWidget {
  const _HomeworkTab({required this.controller});

  final AppController controller;

  @override
  State<_HomeworkTab> createState() => _HomeworkTabState();
}

class _HomeworkTabState extends State<_HomeworkTab> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final planner = controller.planner;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = context.colors;
    final dates = Dates.of(context);
    final now = NowScope.of(context);
    final today = formatUntisDate(now);
    final edu = controller.eduvidual;
    final all = controller.homeworks;
    final eduAll = edu.isConnected ? edu.assignments : const <EduvidualAssignment>[];
    final web = controller.webAppUri('/homework');

    Widget tile(UntisHomework hw) {
      final done = planner.isHomeworkDone(hw);
      final overdue = !done && hw.dueDate < today;
      final subject = controller.subjectLongName(hw.subject);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Opacity(
          opacity: done ? 0.6 : 1,
          child: SectionCard(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  tooltip: done ? l10n.homeworkMarkOpen : l10n.homeworkMarkDone,
                  // Done in WebUntis cannot be undone here.
                  onPressed: hw.completed
                      ? null
                      : () {
                          Haptics.success();
                          controller.setHomeworkDone(hw, !done);
                        },
                  icon: Icon(
                    done ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: done ? colors.signalSuccess : colors.statusHomework,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          subject.isNotEmpty ? '$subject (${hw.subject})' : hw.subject,
                          style: theme.textTheme.titleSmall,
                        ),
                        if (hw.text.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(hw.text, style: theme.textTheme.bodyMedium),
                          ),
                        if (hw.remark.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(hw.remark, style: theme.textTheme.bodySmall),
                          ),
                        if (hw.attachments.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final a in hw.attachments) AttachmentChip(attachment: a, fallback: web),
                              ],
                            ),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            l10n.tasksDue(dates.medium(parseUntisDate(hw.dueDate))),
                            if (hw.teacher.isNotEmpty) l10n.homeworkTeacher(hw.teacher),
                            if (done) l10n.tasksDone,
                            if (overdue) l10n.tasksOverdue,
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: overdue ? FontWeight.w700 : FontWeight.w500,
                            color: overdue ? colors.signalDanger : colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // WebUntis homework and Eduvidual assignments in one list, by due date.
    // WebUntis knows only the day; Eduvidual also the time.
    final entries = <({DateTime due, bool past, Widget tile})>[
      for (final hw in all)
        if (_showAll || !planner.isHomeworkDone(hw))
          (due: parseUntisDate(hw.dueDate), past: hw.dueDate < today, tile: tile(hw)),
      for (final a in _showAll ? eduAll : edu.open)
        (
          // No deadline: listed after everything that has one.
          due: a.due ?? DateTime(9999),
          past: a.due != null && a.due!.isBefore(now),
          tile: EduvidualAssignmentTile(key: ValueKey('edu-${a.key}'), controller: controller, assignment: a),
        ),
    ]..sort((a, b) => a.due.compareTo(b.due));
    final upcoming = [for (final e in entries) if (!e.past) e.tile];
    final past = [for (final e in entries.reversed) if (e.past) e.tile];
    final other = edu.isConnected ? edu.otherDeadlines : const <EduvidualEvent>[];
    final hasAny = all.isNotEmpty || eduAll.isNotEmpty;

    return RefreshIndicator(
      onRefresh: controller.refreshAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          ContentWidth(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _issue(controller, AppModules.homeworks),
                EduvidualStatusRow(controller: controller),
                if (hasAny)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(value: false, label: Text(l10n.homeworkFilterOpen)),
                          ButtonSegment(value: true, label: Text(l10n.homeworkFilterAll)),
                        ],
                        selected: {_showAll},
                        onSelectionChanged: (v) => setState(() => _showAll = v.first),
                      ),
                    ),
                  ),
                if (!hasAny)
                  EmptyState(
                    icon: Icons.edit_note_rounded,
                    title: l10n.tasksHomeworkEmpty,
                    message: l10n.tasksHomeworkEmptyHint,
                  )
                else if (upcoming.isEmpty && past.isEmpty)
                  EmptyState(
                    icon: Icons.task_alt_rounded,
                    title: l10n.homeworkAllDone,
                    message: l10n.homeworkAllDoneHint,
                  ),
                if (upcoming.isNotEmpty) ...[
                  Text(l10n.tasksUpcoming, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  ...upcoming,
                ],
                if (past.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(l10n.tasksPast, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  ...past.take(30),
                ],
                if (other.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(l10n.eduvidualOtherDeadlines, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  for (final e in other.take(20)) EduvidualEventTile(controller: controller, event: e),
                ],
                if (!edu.isConnected && !kIsWeb && !controller.isDemo)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () => unawaited(showEduvidualConnectSheet(context, controller)),
                        icon: const Icon(Icons.school_outlined, size: 18),
                        label: Text(l10n.homeworkConnectEduvidual),
                      ),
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

class _ClassRegTab extends StatelessWidget {
  const _ClassRegTab({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = context.colors;
    final dates = Dates.of(context);
    final events = List.of(controller.classRegEvents)..sort((a, b) => b.date.compareTo(a.date));
    final issue = controller.issueFor(AppModules.classreg);

    return RefreshIndicator(
      onRefresh: controller.refreshAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          ContentWidth(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // An unavailable class register is normal for many schools:
                // show it as a quiet empty state instead of an error.
                if (issue != null && issue.kind != ModuleIssueKind.unavailable)
                  _issue(controller, AppModules.classreg),
                if (events.isEmpty)
                  EmptyState(
                    icon: Icons.menu_book_outlined,
                    title: l10n.tasksClassRegEmpty,
                    message: issue?.kind == ModuleIssueKind.unavailable
                        ? l10n.issueUnavailable
                        : l10n.tasksClassRegEmptyHint,
                  )
                else
                  for (final event in events)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SectionCard(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.bookmark_outline, color: colors.statusSpecial),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    [
                                      if (event.category.isNotEmpty) event.category,
                                      if (event.subject.isNotEmpty) event.subject,
                                    ].join(' · '),
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  if (event.text.isNotEmpty) Text(event.text, style: theme.textTheme.bodyMedium),
                                  Text(dates.medium(parseUntisDate(event.date)), style: theme.textTheme.bodySmall),
                                ],
                              ),
                            ),
                          ],
                        ),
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
