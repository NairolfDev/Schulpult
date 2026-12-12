import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/models/course_materials.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/widgets/linkified_text.dart';
import 'package:units/features/eduvidual/eduvidual_ui.dart';
import 'package:units/features/eduvidual/materials_ui.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/eduvidual_store.dart';

// Eduvidual like the official app: overview (notifications, upcoming,
// courses), course page (content, forums, grades) and native views of
// pages, forums and quizzes. Everything shows the cached copy first.

void _open(String? url) {
  final uri = webUri(url);
  if (uri != null) unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
}

Future<void> _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

String _plain(String html) => htmlToPlainText(html).trim();

/// Opens the Eduvidual overview.
Future<void> openEduvidual(BuildContext context, AppController controller) =>
    _push(context, EduvidualScreen(controller: controller));

/// A page with a readable width on wide screens and pull to refresh.
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children, this.onRefresh, this.actions});

  final String title;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    Widget list = ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        for (final c in children)
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: c)),
      ],
    );
    if (onRefresh != null) list = RefreshIndicator(onRefresh: onRefresh!, child: list);
    return Scaffold(appBar: AppBar(title: Text(title), actions: actions), body: list);
  }
}

/// Shows the cached answer at once, then the fresh one; an error only when
/// there is nothing to show.
class _Detail<T> extends StatefulWidget {
  const _Detail({super.key, required this.cached, required this.load, required this.builder});

  final T? Function() cached;
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<_Detail<T>> createState() => _DetailState<T>();
}

class _DetailState<T> extends State<_Detail<T>> {
  T? _data;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _data = widget.cached();
    unawaited(_run());
  }

  Future<void> _run() async {
    try {
      final data = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data != null) return widget.builder(context, data);
    if (_error != null) return ErrorNotice(error: _error!);
    return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
  }
}

// ---------------------------------------------------------------- overview

class EduvidualScreen extends StatefulWidget {
  const EduvidualScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<EduvidualScreen> createState() => _EduvidualScreenState();
}

class _EduvidualScreenState extends State<EduvidualScreen> {
  int _generation = 0;

  EduvidualStore get _store => widget.controller.eduvidual;

  Future<void> _refresh() async {
    await _store.refresh();
    if (mounted) setState(() => _generation++);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    return ListenableBuilder(
      listenable: _store,
      builder: (context, _) {
        final courses = _store.currentCourses;
        return _Page(
          title: l10n.eduvidualTitle,
          onRefresh: _refresh,
          children: [
            EduvidualStatusRow(controller: widget.controller),
            SectionCard(
              title: l10n.eduvidualNotifications,
              icon: Icons.notifications_outlined,
              trailing: TextButton(
                onPressed: () => unawaited(_push(context, _NotificationsPage(store: _store))),
                child: Text(l10n.eduvidualShowAll),
              ),
              child: _Detail<List<EduvidualNotification>>(
                key: ValueKey('n$_generation'),
                cached: () => _store.cachedDetail(EduvidualStore.notificationsKey, EduvidualNotification.listFrom),
                load: _store.notifications,
                builder: (context, list) => list.isEmpty
                    ? EmptyState(icon: Icons.notifications_none, title: l10n.eduvidualNotificationsEmpty, compact: true)
                    : Column(children: [for (final n in list.take(4)) _NotificationTile(n, store: _store)]),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: l10n.eduvidualUpcoming,
              icon: Icons.event_outlined,
              child: _Detail<List<EduvidualEvent>>(
                key: ValueKey('c$_generation'),
                cached: () => _store.cachedDetail(EduvidualStore.calendarKey, eduvidualCalendarFrom),
                load: _store.calendar,
                builder: (context, list) => list.isEmpty
                    ? EmptyState(icon: Icons.event_available_outlined, title: l10n.eduvidualUpcomingEmpty, compact: true)
                    : Column(children: [
                        for (final e in list.take(8))
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(eduvidualModuleIcon(e.module), color: colors.accent),
                            title: Text(e.name),
                            subtitle: Text(
                              [
                                '${dates.medium(e.at)} ${dates.time(e.at)}',
                                if (e.courseName.isNotEmpty) widget.controller.eduvidualCourseLabel(e.courseName),
                              ].join(' · '),
                            ),
                            onTap: e.url == null ? null : () => _open(e.url),
                          ),
                      ]),
              ),
            ),
            const SizedBox(height: 12),
            SectionCard(
              title: l10n.eduvidualCourses,
              icon: Icons.class_outlined,
              child: courses.isEmpty
                  ? EmptyState(icon: Icons.class_outlined, title: l10n.eduvidualCoursesEmpty, compact: true)
                  : Column(children: [
                      for (final c in courses)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(c.fullName),
                          subtitle: c.progress == null
                              ? null
                              : Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Row(children: [
                                    Expanded(child: LinearProgressIndicator(value: c.progress! / 100)),
                                    const SizedBox(width: 8),
                                    Text(l10n.eduvidualCourseProgress(c.progress!), style: theme.textTheme.bodySmall),
                                  ]),
                                ),
                          trailing: c.grade == null || c.grade!.isEmpty || c.grade == '-'
                              ? Icon(Icons.chevron_right, color: colors.textTertiary)
                              : Pill(label: htmlToPlainText(c.grade!), color: colors.accent, dense: true),
                          onTap: () => unawaited(_push(context, EduvidualCoursePage(controller: widget.controller, course: c))),
                        ),
                    ]),
            ),
          ],
        );
      },
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile(this.n, {required this.store});

  final EduvidualNotification n;
  final EduvidualStore store;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dates = Dates.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(n.read ? Icons.notifications_none : Icons.notifications_active, color: n.read ? colors.textTertiary : colors.accent),
      title: Text(n.subject, style: n.read ? null : const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        [if (n.at != null) '${dates.medium(n.at!)} ${dates.time(n.at!)}', _plain(n.text)].where((s) => s.isNotEmpty).join(' · '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () {
        // Best effort: offline it just stays unread.
        unawaited(store.markRead(n).catchError((Object _) {}));
        _open(n.url);
      },
    );
  }
}

class _NotificationsPage extends StatelessWidget {
  const _NotificationsPage({required this.store});

  final EduvidualStore store;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return _Page(
      title: l10n.eduvidualNotifications,
      children: [
        _Detail<List<EduvidualNotification>>(
          cached: () => store.cachedDetail(EduvidualStore.notificationsKey, EduvidualNotification.listFrom),
          load: store.notifications,
          builder: (context, list) => list.isEmpty
              ? EmptyState(icon: Icons.notifications_none, title: l10n.eduvidualNotificationsEmpty)
              : Column(children: [for (final n in list) _NotificationTile(n, store: store)]),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- course

class EduvidualCoursePage extends StatelessWidget {
  const EduvidualCoursePage({super.key, required this.controller, required this.course});

  final AppController controller;
  final EduvidualCourse course;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final store = controller.eduvidual;
    Widget tab(List<Widget> children) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            for (final c in children)
              Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: c)),
          ],
        );
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(controller.eduvidualCourseLabel(course.fullName)),
          actions: [
            if (course.viewUrl != null)
              IconButton(
                tooltip: l10n.eduvidualOpen,
                icon: const Icon(Icons.open_in_new),
                onPressed: () => _open(course.viewUrl),
              ),
          ],
          bottom: TabBar(tabs: [
            Tab(text: l10n.eduvidualTabContent),
            Tab(text: l10n.eduvidualTabForums),
            Tab(text: l10n.eduvidualTabGrades),
          ]),
        ),
        body: TabBarView(children: [
          tab([_CourseContent(controller: controller, course: course)]),
          tab([
            _Detail<List<EduvidualForum>>(
              cached: () => store.cachedDetail(EduvidualStore.forumsKey, EduvidualForum.listFrom),
              load: store.forums,
              builder: (context, all) {
                final forums = [for (final f in all) if (f.courseId == course.id) f]
                  ..sort((a, b) => (b.isNews ? 1 : 0) - (a.isNews ? 1 : 0));
                if (forums.isEmpty) return EmptyState(icon: Icons.forum_outlined, title: l10n.eduvidualForumsEmpty);
                return Column(children: [
                  for (final f in forums)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(f.isNews ? Icons.campaign_outlined : Icons.forum_outlined, color: context.colors.accent),
                      title: Text(f.name),
                      subtitle: _plain(f.intro).isEmpty ? null : Text(_plain(f.intro), maxLines: 2, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => unawaited(_push(context, EduvidualForumPage(controller: controller, forum: f))),
                    ),
                ]);
              },
            ),
          ]),
          tab([_CourseGrades(store: store, courseId: course.id)]),
        ]),
      ),
    );
  }
}

class _CourseContent extends StatelessWidget {
  const _CourseContent({required this.controller, required this.course});

  final AppController controller;
  final EduvidualCourse course;

  @override
  Widget build(BuildContext context) {
    final store = controller.eduvidual;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return _Detail<List<EduvidualSection>>(
      cached: () => store.contents[course.id],
      load: () => store.courseContents(course.id),
      builder: (context, all) {
        final sections = [for (final s in all) if (s.modules.isNotEmpty || _plain(s.summary).isNotEmpty) s];
        if (sections.isEmpty) return EmptyState(icon: Icons.folder_open_outlined, title: l10n.eduvidualCourseEmpty);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final s in sections)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SectionCard(
                  title: s.name.isEmpty ? null : s.name,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_plain(s.summary).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: LinkifiedText(_plain(s.summary), style: theme.textTheme.bodySmall),
                        ),
                      for (final m in s.modules) ..._module(context, s, m),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  List<Widget> _module(BuildContext context, EduvidualSection s, EduvidualModule m) {
    final store = controller.eduvidual;
    final colors = context.colors;
    CourseMaterial material(EduvidualFile? f, {String? name, String? link}) => CourseMaterial(
          courseId: course.id,
          moduleId: m.id,
          module: m.module,
          name: name ?? f?.name ?? m.name,
          subtitle: s.name,
          file: f,
          link: link,
          moduleUrl: m.url,
        );
    Widget tile({VoidCallback? onTap, String? subtitle}) => ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(eduvidualModuleIcon(m.module), color: colors.accent),
          title: Text(m.name),
          subtitle: subtitle == null || subtitle.isEmpty ? null : Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: onTap == null ? null : Icon(Icons.chevron_right, color: colors.textTertiary),
          onTap: onTap,
        );
    switch (m.module) {
      case 'resource' when m.files.isNotEmpty:
        return [MaterialTile(controller: controller, material: material(m.files.first, name: m.name))];
      case 'folder':
        return [
          tile(),
          for (final f in m.files)
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: MaterialTile(controller: controller, material: material(f)),
            ),
        ];
      case 'url' when m.link != null:
        return [MaterialTile(controller: controller, material: material(null, link: m.link))];
      case 'label':
        final text = _plain(m.description);
        return [if (text.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: LinkifiedText(text))];
      case 'assign':
        final a = store.assignments.where((a) => a.cmid == m.id).firstOrNull;
        return [
          if (a != null)
            EduvidualAssignmentTile(controller: controller, assignment: a)
          else
            tile(onTap: () => _open(m.url)),
        ];
      case 'page':
        return [tile(onTap: () => unawaited(_push(context, _PageView(store: store, module: m))))];
      case 'forum':
        return [
          tile(onTap: () async {
            final forums = await store.forums();
            final f = forums.where((f) => f.cmid == m.id).firstOrNull;
            if (!context.mounted) return;
            if (f == null) return _open(m.url);
            await _push(context, EduvidualForumPage(controller: controller, forum: f));
          }),
        ];
      case 'quiz':
        return [tile(onTap: () => unawaited(_push(context, _QuizPage(store: store, module: m))))];
      default:
        return [tile(onTap: m.url == null ? null : () => _open(m.url), subtitle: _plain(m.description))];
    }
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.cloud_off_outlined,
        title: context.l10n.eduvidualNotFound,
        action: url == null
            ? null
            : TextButton.icon(onPressed: () => _open(url), icon: const Icon(Icons.open_in_new), label: Text(context.l10n.eduvidualOpen)),
      );
}

class _PageView extends StatelessWidget {
  const _PageView({required this.store, required this.module});

  final EduvidualStore store;
  final EduvidualModule module;

  @override
  Widget build(BuildContext context) => _Page(
        title: module.name,
        actions: [
          if (module.url != null)
            IconButton(tooltip: context.l10n.eduvidualOpen, icon: const Icon(Icons.open_in_new), onPressed: () => _open(module.url)),
        ],
        children: [
          _Detail<List<EduvidualPage>>(
            cached: () => store.cachedDetail(EduvidualStore.pagesKey, EduvidualPage.listFrom),
            load: store.pages,
            builder: (context, pages) {
              final p = pages.where((p) => p.cmid == module.id).firstOrNull;
              if (p == null) return _NotFound(url: module.url);
              return SelectionArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_plain(p.intro).isNotEmpty) ...[
                      LinkifiedText(_plain(p.intro), style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 12),
                    ],
                    LinkifiedText(_plain(p.content)),
                  ],
                ),
              );
            },
          ),
        ],
      );
}

class _QuizPage extends StatelessWidget {
  const _QuizPage({required this.store, required this.module});

  final EduvidualStore store;
  final EduvidualModule module;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    String at(DateTime d) => '${dates.medium(d)} ${dates.time(d)}';
    return _Page(
      title: module.name,
      children: [
        _Detail<List<EduvidualQuiz>>(
          cached: () => store.cachedDetail(EduvidualStore.quizzesKey, EduvidualQuiz.listFrom),
          load: store.quizList,
          builder: (context, quizzes) {
            final q = quizzes.where((q) => q.cmid == module.id).firstOrNull;
            if (q == null) return _NotFound(url: module.url);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (q.closes != null) Pill(label: l10n.eduvidualQuizCloses(at(q.closes!)), color: colors.signalDanger),
                  if (q.timeLimit != null) Pill(label: l10n.eduvidualQuizTimeLimit(q.timeLimit!.inMinutes), color: colors.accent),
                  if (q.maxAttempts > 0) Pill(label: l10n.eduvidualQuizAllowed(q.maxAttempts), color: colors.accent),
                ]),
                if (_plain(q.intro).isNotEmpty) ...[const SizedBox(height: 12), LinkifiedText(_plain(q.intro))],
                const SizedBox(height: 16),
                Text(l10n.eduvidualQuizAttempts, style: theme.textTheme.titleSmall),
                _Detail<List<EduvidualQuizAttempt>>(
                  cached: () => store.cachedDetail(EduvidualStore.attemptsKey(q.id), EduvidualQuizAttempt.listFrom),
                  load: () => store.quizAttempts(q.id),
                  builder: (context, attempts) => attempts.isEmpty
                      ? Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(l10n.eduvidualQuizNoAttempts))
                      : Column(children: [
                          for (final a in attempts)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(l10n.eduvidualQuizAttempt(a.number)),
                              subtitle: Text([
                                if (a.finished != null) at(a.finished!) else if (a.started != null) at(a.started!),
                                if (a.state == 'inprogress' || a.state == 'overdue') l10n.eduvidualQuizInProgress,
                              ].join(' · ')),
                              trailing: a.sumGrades == null
                                  ? null
                                  : Pill(label: l10n.eduvidualQuizPoints(_num(a.sumGrades!)), color: colors.accent, dense: true),
                            ),
                        ]),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => _open(module.url),
                  icon: const Icon(Icons.open_in_new, size: 18),
                  label: Text(l10n.eduvidualQuizOpen),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

String _num(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2).replaceAll('.', ',');

class _CourseGrades extends StatelessWidget {
  const _CourseGrades({required this.store, required this.courseId});

  final EduvidualStore store;
  final int courseId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    return _Detail<List<EduvidualGradeItem>>(
      cached: () => store.cachedDetail(EduvidualStore.gradeItemsKey(courseId), EduvidualGradeItem.listFrom),
      load: () => store.gradeItems(courseId),
      builder: (context, items) {
        final rows = [for (final g in items) if (g.type != 'category') g];
        if (!rows.any((g) => g.hasGrade)) return EmptyState(icon: Icons.grading_outlined, title: l10n.eduvidualGradesEmpty);
        return Column(children: [
          for (final g in rows)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                g.isTotal ? l10n.eduvidualGradeTotal : _plain(g.name),
                style: g.isTotal ? theme.textTheme.titleSmall : null,
              ),
              subtitle: Text(
                [if (g.range.isNotEmpty) g.range, if (_plain(g.feedback).isNotEmpty) _plain(g.feedback)].join(' · '),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: g.hasGrade
                  ? Pill(
                      label: [g.grade, if (g.percent.isNotEmpty && g.percent != '-') '(${g.percent})'].join(' '),
                      color: g.isTotal ? colors.accent : colors.signalSuccess,
                    )
                  : Text('–', style: TextStyle(color: colors.textTertiary)),
            ),
        ]);
      },
    );
  }
}

// ---------------------------------------------------------------- forums

class EduvidualForumPage extends StatelessWidget {
  const EduvidualForumPage({super.key, required this.controller, required this.forum});

  final AppController controller;
  final EduvidualForum forum;

  @override
  Widget build(BuildContext context) {
    final store = controller.eduvidual;
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    return _Reloadable(builder: (context, reload, gen) => _Page(
      title: forum.name,
      actions: [
        if (forum.canStart)
          IconButton(
            tooltip: l10n.eduvidualNewDiscussion,
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: () => unawaited(_compose(
              context,
              store: store,
              draftKey: 'forum:${forum.id}',
              title: l10n.eduvidualNewDiscussion,
              withSubject: true,
              send: (subject, text) => store.startDiscussion(forum, subject, text),
            ).then((_) => reload())),
          ),
      ],
      children: [
        _Detail<List<EduvidualDiscussion>>(
          key: ValueKey(gen),
          cached: () => store.cachedDetail(EduvidualStore.discussionsKey(forum.id), EduvidualDiscussion.listFrom),
          load: () => store.discussions(forum.id),
          builder: (context, list) {
            if (list.isEmpty) return EmptyState(icon: Icons.forum_outlined, title: l10n.eduvidualDiscussionsEmpty);
            return Column(children: [
              for (final d in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SectionCard(
                    onTap: () => unawaited(_push(context, _DiscussionPage(controller: controller, forum: forum, discussion: d))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          if (d.pinned) ...[
                            Icon(Icons.push_pin, size: 16, color: colors.accent, semanticLabel: l10n.eduvidualPinned),
                            const SizedBox(width: 6),
                          ],
                          Expanded(child: Text(d.subject, style: theme.textTheme.titleSmall)),
                        ]),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (d.author.isNotEmpty) d.author,
                            if (d.created != null) dates.medium(d.created!),
                            if (d.replies > 0) l10n.eduvidualReplies(d.replies),
                          ].join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                        if (_plain(d.message).isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(_plain(d.message), maxLines: 3, overflow: TextOverflow.ellipsis),
                        ],
                      ],
                    ),
                  ),
                ),
            ]);
          },
        ),
      ],
    ));
  }
}

class _DiscussionPage extends StatelessWidget {
  const _DiscussionPage({required this.controller, required this.forum, required this.discussion});

  final AppController controller;
  final EduvidualForum forum;
  final EduvidualDiscussion discussion;

  @override
  Widget build(BuildContext context) {
    final store = controller.eduvidual;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    return _Reloadable(builder: (context, reload, gen) => _Page(
      title: discussion.subject,
      children: [
        _Detail<List<EduvidualPost>>(
          key: ValueKey(gen),
          cached: () => store.cachedDetail(EduvidualStore.postsKey(discussion.id), EduvidualPost.listFrom),
          load: () => store.posts(discussion.id),
          builder: (context, posts) => SelectionArea(
            child: Column(children: [
              for (final p in posts)
                Padding(
                  padding: EdgeInsets.only(bottom: 8, left: p.parentId == null ? 0 : 16),
                  child: SectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          [p.author, if (p.at != null) '${dates.medium(p.at!)} ${dates.time(p.at!)}'].join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                        if (p.parentId != null && p.subject.isNotEmpty && p.subject != discussion.subject)
                          Text(p.subject, style: theme.textTheme.titleSmall),
                        const SizedBox(height: 6),
                        LinkifiedText(_plain(p.message)),
                        if (p.canReply)
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton.icon(
                              onPressed: () => unawaited(_compose(
                                context,
                                store: store,
                                draftKey: 'reply:${p.id}',
                                title: context.l10n.eduvidualReply,
                                send: (_, text) => store.reply(discussion.id, p, text),
                              ).then((_) => reload())),
                              icon: const Icon(Icons.reply, size: 18),
                              label: Text(context.l10n.eduvidualReply),
                            ),
                          ),
                        for (final f in p.attachments)
                          MaterialTile(
                            controller: controller,
                            // Post id, not the forum: two posts may attach the same name.
                            material: CourseMaterial(
                              courseId: forum.courseId,
                              moduleId: p.id,
                              module: 'forum',
                              name: f.name,
                              subtitle: discussion.subject,
                              file: f,
                              moduleUrl: '${store.siteUrl}/mod/forum/discuss.php?d=${discussion.id}',
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ],
    ));
  }
}

// ---------------------------------------------------------------- writing

/// Edits and hands in an assignment. Loads the submission fresh (online);
/// the typed text stays on the device until Eduvidual has it.
Future<void> openEduvidualSubmission(BuildContext context, AppController controller, EduvidualAssignment a) =>
    _push(context, _SubmissionPage(store: controller.eduvidual, assignment: a));

class _SubmissionPage extends StatefulWidget {
  const _SubmissionPage({required this.store, required this.assignment});

  final EduvidualStore store;
  final EduvidualAssignment assignment;

  @override
  State<_SubmissionPage> createState() => _SubmissionPageState();
}

class _SubmissionPageState extends State<_SubmissionPage> {
  late final Future<EduvidualSubmissionEdit> _edit = widget.store.submissionEdit(widget.assignment);
  final _text = TextEditingController();
  String _originalText = '';
  List<EduvidualFile> _kept = const [];
  final _added = <({String name, List<int> bytes})>[];
  bool _filesChanged = false;
  bool _statement = false;
  bool _busy = false;
  Object? _error;
  bool _ready = false;

  String get _draftKey => 'assign:${widget.assignment.cmid}';

  @override
  void initState() {
    super.initState();
    _text.text = widget.store.textDraft(_draftKey) ?? '';
    _text.addListener(() => unawaited(widget.store.setTextDraft(_draftKey, _text.text == _originalText ? null : _text.text)));
    unawaited(_edit.then((e) {
      if (!mounted) return;
      setState(() {
        _originalText = _plain(e.html);
        if (widget.store.textDraft(_draftKey) == null) _text.text = _originalText;
        _kept = e.files;
        _ready = true;
      });
    }, onError: (_) {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _addFiles() async {
    final picked = await FilePicker.pickFiles();
    for (final f in picked) {
      final bytes = await f.xFile.readAsBytes();
      if (!mounted) return;
      setState(() {
        _added.add((name: f.name, bytes: bytes));
        _filesChanged = true;
      });
    }
  }

  Future<void> _save(EduvidualSubmissionEdit edit, {required bool handIn}) async {
    final l10n = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (handIn || !widget.assignment.drafts) {
      // Without drafts, saving already hands it in: always ask first.
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.eduvidualHandInConfirmTitle),
          content: Text(l10n.eduvidualHandInConfirm),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.commonCancel)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.eduvidualHandIn)),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final textChanged = _text.text.trim() != _originalText;
      await widget.store.saveSubmission(
        widget.assignment,
        // Unchanged: the original HTML, so no formatting gets lost.
        html: !edit.textEnabled ? null : (textChanged ? EduvidualClient.textToHtml(_text.text) : edit.html),
        files: edit.filesEnabled && _filesChanged && (_kept.isNotEmpty || _added.isNotEmpty)
            ? (kept: _kept, added: List.of(_added))
            : null,
        handIn: handIn || !widget.assignment.drafts,
        acceptStatement: _statement,
      );
      messenger.showSnackBar(SnackBar(content: Text(handIn ? l10n.eduvidualHandedIn : l10n.eduvidualSaved)));
      navigator.pop();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final a = widget.assignment;
    return _Page(
      title: a.name,
      children: [
        FutureBuilder<EduvidualSubmissionEdit>(
          future: _edit,
          builder: (context, snap) {
            if (snap.hasError) {
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                ErrorNotice(error: snap.error!),
                const SizedBox(height: 12),
                Text(l10n.eduvidualOfflineDraft, style: theme.textTheme.bodySmall),
                const SizedBox(height: 12),
                TextField(controller: _text, minLines: 6, maxLines: null, decoration: InputDecoration(labelText: l10n.eduvidualSubmissionText)),
              ]);
            }
            final edit = snap.data;
            if (edit == null || !_ready) {
              return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
            }
            if (!edit.canEdit) return EmptyState(icon: Icons.lock_outline, title: l10n.eduvidualSubmissionLocked);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (edit.textEnabled) ...[
                  TextField(
                    controller: _text,
                    enabled: !_busy,
                    minLines: 6,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    decoration: InputDecoration(labelText: l10n.eduvidualSubmissionText, alignLabelWithHint: true),
                  ),
                  const SizedBox(height: 16),
                ],
                if (edit.filesEnabled) ...[
                  Text(l10n.eduvidualSubmissionFiles, style: theme.textTheme.titleSmall),
                  for (final f in _kept)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.insert_drive_file_outlined),
                      title: Text(f.name),
                      trailing: IconButton(
                        tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                        icon: const Icon(Icons.close),
                        onPressed: _busy || _kept.length + _added.length <= 1
                            ? null
                            : () => setState(() {
                                  _kept = [for (final k in _kept) if (k != f) k];
                                  _filesChanged = true;
                                }),
                      ),
                    ),
                  for (final f in _added)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.upload_file_outlined),
                      title: Text(f.name),
                      trailing: IconButton(
                        tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                        icon: const Icon(Icons.close),
                        onPressed: _busy ? null : () => setState(() => _added.remove(f)),
                      ),
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: _busy ? null : () => unawaited(_addFiles()),
                      icon: const Icon(Icons.attach_file),
                      label: Text(l10n.eduvidualAddFile),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (a.statement)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _statement,
                    onChanged: _busy ? null : (v) => setState(() => _statement = v ?? false),
                    title: Text(l10n.eduvidualStatement),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                if (_error != null) ...[ErrorNotice(error: _error!), const SizedBox(height: 12)],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    if (a.drafts)
                      OutlinedButton(
                        onPressed: _busy ? null : () => unawaited(_save(edit, handIn: false)),
                        child: Text(l10n.eduvidualSaveDraft),
                      ),
                    FilledButton.icon(
                      onPressed: _busy || (a.statement && !_statement) ? null : () => unawaited(_save(edit, handIn: true)),
                      icon: _busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.send, size: 18),
                      label: Text(l10n.eduvidualHandIn),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Text input for a reply or a new discussion; the text stays on the device
/// (under [draftKey]) until Eduvidual took it.
Future<void> _compose(
  BuildContext context, {
  required EduvidualStore store,
  required String draftKey,
  required String title,
  bool withSubject = false,
  required Future<void> Function(String subject, String text) send,
}) {
  return showAdaptiveSheet<void>(
    context: context,
    builder: (_) => _ComposeSheet(store: store, draftKey: draftKey, title: title, withSubject: withSubject, send: send),
  );
}

class _ComposeSheet extends StatefulWidget {
  const _ComposeSheet({required this.store, required this.draftKey, required this.title, required this.withSubject, required this.send});

  final EduvidualStore store;
  final String draftKey;
  final String title;
  final bool withSubject;
  final Future<void> Function(String subject, String text) send;

  @override
  State<_ComposeSheet> createState() => _ComposeSheetState();
}

class _ComposeSheetState extends State<_ComposeSheet> {
  final _subject = TextEditingController();
  late final _text = TextEditingController(text: widget.store.textDraft(widget.draftKey) ?? '');
  bool _busy = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => unawaited(widget.store.setTextDraft(widget.draftKey, _text.text)));
  }

  @override
  void dispose() {
    _subject.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_text.text.trim().isEmpty || (widget.withSubject && _subject.text.trim().isEmpty)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.send(_subject.text, _text.text);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          if (widget.withSubject) ...[
            TextField(controller: _subject, enabled: !_busy, decoration: InputDecoration(labelText: l10n.eduvidualSubject)),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _text,
            enabled: !_busy,
            autofocus: true,
            minLines: 4,
            maxLines: 10,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(labelText: l10n.eduvidualMessage, alignLabelWithHint: true),
          ),
          if (_error != null) ...[const SizedBox(height: 12), ErrorNotice(error: _error!)],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : () => unawaited(_send()),
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send, size: 18),
            label: Text(l10n.eduvidualSend),
          ),
        ],
      ),
    );
  }
}

/// Rebuilds its child with a new generation on `reload()` (after sending:
/// the lists keyed by it load again).
class _Reloadable extends StatefulWidget {
  const _Reloadable({required this.builder});

  final Widget Function(BuildContext context, VoidCallback reload, int generation) builder;

  @override
  State<_Reloadable> createState() => _ReloadableState();
}

class _ReloadableState extends State<_Reloadable> {
  int _generation = 0;

  @override
  Widget build(BuildContext context) => widget.builder(context, () {
        if (mounted) setState(() => _generation++);
      }, _generation);
}
