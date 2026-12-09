import 'dart:async';

import 'package:android_file_picker/android_file_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:units/core/models/eduvidual_models.dart';
import 'package:units/core/services/haptics.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/time/now_ticker.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/widgets/linkified_text.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/eduvidual_store.dart';

void _open(String? url) {
  final uri = url == null ? null : Uri.tryParse(url);
  if (uri == null || !uri.isScheme('https')) return;
  unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
}

String _due(AppLocalizations l10n, Dates dates, DateTime due) => l10n.tasksDue('${dates.medium(due)} ${dates.time(due)}');

(String, Color)? _state(AppLocalizations l10n, AppColors colors, EduvidualStore store, EduvidualAssignment a) {
  final s = a.submission;
  if (s?.graded == true && s?.grade != null) return (l10n.eduvidualGrade(htmlToPlainText(s!.grade!)), colors.accent);
  return switch (s?.state) {
    EduvidualSubmissionState.submitted => (l10n.eduvidualStateSubmitted, colors.signalSuccess),
    EduvidualSubmissionState.draft => (l10n.eduvidualStateDraft, colors.statusHomework),
    EduvidualSubmissionState.reopened => (l10n.eduvidualStateReopened, colors.signalDanger),
    _ => store.isDone(a) ? (l10n.tasksDone, colors.signalSuccess) : null,
  };
}

// ---------------------------------------------------------------- tasks

/// Eduvidual sync problem above the homework list, with "sign in again"
/// when the token was rejected. Nothing when all is fine.
class EduvidualStatusRow extends StatelessWidget {
  const EduvidualStatusRow({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final store = controller.eduvidual;
    final error = store.error;
    if (!store.isConnected || error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: store.needsReconnect
          ? Row(children: [
              Expanded(child: ErrorNotice(error: error)),
              TextButton(
                onPressed: () => unawaited(showEduvidualConnectSheet(context, controller)),
                child: Text(context.l10n.eduvidualReconnect),
              ),
            ])
          : ErrorNotice(error: error),
    );
  }
}

class EduvidualAssignmentTile extends StatelessWidget {
  const EduvidualAssignmentTile({super.key, required this.controller, required this.assignment});

  final AppController controller;
  final EduvidualAssignment assignment;

  @override
  Widget build(BuildContext context) {
    final store = controller.eduvidual;
    final a = assignment;
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    final now = NowScope.of(context);
    final done = store.isDone(a);
    final submitted = a.submission?.isSubmitted == true;
    final overdue = !done && a.due != null && a.due!.isBefore(now);
    final state = _state(l10n, colors, store, a);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Opacity(
        opacity: done ? 0.6 : 1,
        child: SectionCard(
          padding: const EdgeInsets.fromLTRB(4, 4, 12, 10),
          onTap: () => unawaited(showEduvidualAssignment(context, controller, a)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconButton(
                tooltip: done ? l10n.homeworkMarkOpen : l10n.homeworkMarkDone,
                // Handed in on Eduvidual cannot be undone here.
                onPressed: submitted
                    ? null
                    : () {
                        Haptics.success();
                        unawaited(store.setDone(a, !done));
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
                      Text(a.name, style: theme.textTheme.titleSmall),
                      Text(
                        '${controller.eduvidualCourseLabel(a.courseName)} · ${l10n.eduvidualTitle}',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            [
                              if (a.due != null) _due(l10n, dates, a.due!) else l10n.eduvidualNoDeadline,
                              if (overdue) l10n.tasksOverdue,
                            ].join(' · '),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: overdue ? FontWeight.w700 : FontWeight.w500,
                              color: overdue ? colors.signalDanger : colors.textSecondary,
                            ),
                          ),
                          if (state != null) Pill(label: state.$1, color: state.$2, dense: true),
                        ],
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
}

/// A deadline or test from the Eduvidual timeline; opens it in Eduvidual.
class EduvidualEventTile extends StatelessWidget {
  const EduvidualEventTile({super.key, required this.controller, required this.event});

  final AppController controller;
  final EduvidualEvent event;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SectionCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        onTap: event.url == null ? null : () => _open(event.url),
        child: Row(
          children: [
            DateBadge(date: event.at, color: colors.statusSpecial),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.name, style: theme.textTheme.titleSmall),
                  Text(
                    [
                      if (event.courseName.isNotEmpty) controller.eduvidualCourseLabel(event.courseName),
                      '${dates.medium(event.at)} ${dates.time(event.at)}',
                      context.l10n.eduvidualTitle,
                    ]
                        .where((s) => s.isNotEmpty)
                        .join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (event.url != null) Icon(Icons.open_in_new, size: 18, color: colors.textTertiary),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- detail

Future<void> showEduvidualAssignment(BuildContext context, AppController controller, EduvidualAssignment a) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) => ListenableBuilder(
      listenable: controller.eduvidual,
      builder: (context, _) {
        final store = controller.eduvidual;
        final l10n = context.l10n;
        final colors = context.colors;
        final theme = Theme.of(context);
        final dates = Dates.of(context);
        final done = store.isDone(a);
        final s = a.submission;
        final state = _state(l10n, colors, store, a);
        final intro = htmlToPlainText(a.intro).trim();
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(a.name, style: theme.textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(a.courseName, style: theme.textTheme.bodyMedium?.copyWith(color: colors.textSecondary)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Pill(
                    label: a.due == null ? l10n.eduvidualNoDeadline : _due(l10n, dates, a.due!),
                    color: colors.statusHomework,
                    icon: Icons.event_outlined,
                  ),
                  if (a.cutoff != null && a.cutoff != a.due)
                    Pill(
                      label: l10n.eduvidualCutoff('${dates.medium(a.cutoff!)} ${dates.time(a.cutoff!)}'),
                      color: colors.signalDanger,
                    ),
                  if (state != null) Pill(label: state.$1, color: state.$2),
                ],
              ),
              if (s?.feedback != null && s!.feedback!.trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(l10n.eduvidualFeedback, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                LinkifiedText(htmlToPlainText(s.feedback!)),
              ],
              if (intro.isNotEmpty) ...[
                const SizedBox(height: 16),
                LinkifiedText(intro),
              ],
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => _open(a.viewUri(store.siteUrl).toString()),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: Text(l10n.eduvidualOpen),
                  ),
                  if (s?.isSubmitted != true)
                    OutlinedButton.icon(
                      onPressed: () => unawaited(store.setDone(a, !done)),
                      icon: Icon(done ? Icons.undo : Icons.check, size: 18),
                      label: Text(done ? l10n.homeworkMarkOpen : l10n.homeworkMarkDone),
                    ),
                ],
              ),
              if (s?.isSubmitted != true) ...[
                const SizedBox(height: 8),
                Text(l10n.eduvidualDoneHint, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
        );
      },
    ),
  );
}

// ---------------------------------------------------------------- courses

Future<void> showEduvidualCourses(BuildContext context, AppController controller) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) {
      final store = controller.eduvidual;
      final l10n = context.l10n;
      final colors = context.colors;
      final theme = Theme.of(context);
      final courses = store.currentCourses;
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.95,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Text(l10n.eduvidualCourses, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            if (courses.isEmpty) EmptyState(icon: Icons.class_outlined, title: l10n.eduvidualCoursesEmpty, compact: true),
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
                onTap: () => unawaited(_showCourse(context, store, c)),
              ),
          ],
        ),
      );
    },
  );
}

Future<void> _showCourse(BuildContext context, EduvidualStore store, EduvidualCourse course) {
  final contents = store.courseContents(course.id);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (context) {
      final l10n = context.l10n;
      final colors = context.colors;
      final theme = Theme.of(context);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (context, scroll) => FutureBuilder<List<EduvidualSection>>(
          future: contents,
          builder: (context, snap) {
            final sections = (snap.data ?? const <EduvidualSection>[])
                .where((s) => s.modules.isNotEmpty || s.summary.trim().isNotEmpty)
                .toList();
            return ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Text(course.fullName, style: theme.textTheme.titleLarge),
                if (course.viewUrl != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => _open(course.viewUrl),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(l10n.eduvidualOpen),
                    ),
                  ),
                if (snap.connectionState != ConnectionState.done)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                else if (snap.hasError)
                  ErrorNotice(error: snap.error!)
                else if (sections.isEmpty)
                  EmptyState(icon: Icons.folder_open_outlined, title: l10n.eduvidualCourseEmpty, compact: true),
                for (final s in sections) ...[
                  const SizedBox(height: 12),
                  if (s.name.isNotEmpty) Text(s.name, style: theme.textTheme.titleSmall),
                  if (htmlToPlainText(s.summary).trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: LinkifiedText(htmlToPlainText(s.summary).trim(), style: theme.textTheme.bodySmall),
                    ),
                  for (final m in s.modules)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(eduvidualModuleIcon(m.module), color: colors.accent),
                      title: Text(m.name),
                      subtitle: m.files.isEmpty ? null : Text(m.files.map((f) => f.name).join(', '), maxLines: 2),
                      onTap: m.url == null ? null : () => _open(m.url),
                    ),
                ],
              ],
            );
          },
        ),
      );
    },
  );
}

IconData eduvidualModuleIcon(String module) => switch (module) {
      'assign' => Icons.assignment_outlined,
      'quiz' => Icons.quiz_outlined,
      'forum' => Icons.forum_outlined,
      'resource' => Icons.insert_drive_file_outlined,
      'folder' => Icons.folder_outlined,
      'url' => Icons.link,
      'page' || 'book' => Icons.article_outlined,
      'label' => Icons.short_text,
      _ => Icons.extension_outlined,
    };

// ---------------------------------------------------------------- connect

/// Sign-in sheet. The password goes straight to Eduvidual; only the token stays.
Future<void> showEduvidualConnectSheet(BuildContext context, AppController controller) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _ConnectSheet(controller: controller),
  );
}

class _ConnectSheet extends StatefulWidget {
  const _ConnectSheet({required this.controller});

  final AppController controller;

  @override
  State<_ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends State<_ConnectSheet> {
  final _user = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _user.text = widget.controller.eduvidual.account?.username ?? '';
  }

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _user.text.trim().isEmpty || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.controller.eduvidual.connect(username: _user.text, password: _password.text);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      _password.clear();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.eduvidualConnect, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(l10n.eduvidualConnectHint, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            TextField(
              controller: _user,
              enabled: !_busy,
              autofillHints: const [AutofillHints.username, AutofillHints.email],
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: l10n.eduvidualUsername),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              enabled: !_busy,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => unawaited(_submit()),
              decoration: InputDecoration(labelText: l10n.eduvidualPassword),
            ),
            const SizedBox(height: 8),
            Text(l10n.eduvidualSsoHint, style: theme.textTheme.bodySmall),
            if (_error != null) ...[
              const SizedBox(height: 12),
              ErrorNotice(error: _error!),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : () => unawaited(_submit()),
              child: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(l10n.eduvidualConnect),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- home

/// Home card with the next open Eduvidual deadlines (hidden when none).
class EduvidualHomeCard extends StatelessWidget {
  const EduvidualHomeCard({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final dates = Dates.of(context);
    if (!controller.eduvidual.isConnected) {
      // Without this the Eduvidual features are invisible until found in
      // the settings. Hideable like every home card.
      if (kIsWeb || controller.isDemo) return const SizedBox.shrink();
      return SectionCard(
        title: l10n.homeCardEduvidual,
        icon: Icons.school_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.eduvidualConnectHint, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => unawaited(showEduvidualConnectSheet(context, controller)),
              child: Text(l10n.eduvidualConnect),
            ),
          ],
        ),
      );
    }
    final store = controller.eduvidual;
    // Once, where the folder sync runs (on a phone: at a monitor).
    final offer = store.docsFolder == null && !store.docsOffered && EduvidualStore.canSyncDocs && !controller.isDemo;
    final due = store.dueWithin(14);
    if (due.isEmpty) return offer ? _DocsOfferCard(store: store) : const SizedBox.shrink();
    final dueCard = SectionCard(
      title: l10n.homeCardEduvidual,
      icon: Icons.school_outlined,
      onTap: () => context.go('/tasks?tab=homework'),
      child: Column(
        children: [
          for (final a in due.take(4))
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
                    child: Text(
                      '${a.courseName}: ${a.name}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${dates.medium(a.due!)} ${dates.time(a.due!)}', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
        ],
      ),
    );
    if (!offer) return dueCard;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_DocsOfferCard(store: store), const SizedBox(height: 12), dueCard],
    );
  }
}

/// "Unterlagen als Ordner synchronisieren?" on the home screen.
class _DocsOfferCard extends StatelessWidget {
  const _DocsOfferCard({required this.store});

  final EduvidualStore store;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final suggested = EduvidualStore.hasDefaultDocsFolder;
    final error = store.docsError;
    return SectionCard(
      title: l10n.eduvidualDocsOfferTitle,
      icon: Icons.folder_copy_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            suggested ? l10n.eduvidualDocsOfferDefault : l10n.eduvidualDocsOfferPick,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (error != null) ...[const SizedBox(height: 8), ErrorNotice(error: error)],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: () => unawaited(suggested ? store.useDefaultDocsFolder() : pickDocsFolder(context, store)),
                child: Text(suggested ? l10n.eduvidualDocsOfferSetUp : l10n.eduvidualDocsChoose),
              ),
              if (suggested)
                TextButton(
                  onPressed: () => unawaited(pickDocsFolder(context, store)),
                  child: Text(l10n.eduvidualDocsOfferOther),
                ),
              TextButton(
                onPressed: () => unawaited(store.dismissDocsOffer()),
                child: Text(l10n.eduvidualDocsOfferLater),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Lets the user pick the documents folder (Android: through the system,
/// with a lasting permission), then syncs it. A folder Schulpult cannot
/// write to is not kept: without a folder [EduvidualStore.docsError] says
/// why, else a message (the folder in use stays).
Future<void> pickDocsFolder(BuildContext context, EduvidualStore store) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.maybeOf(context);
  void tell(Object error) => messenger?.showSnackBar(SnackBar(content: Text(friendlyError(l10n, error))));
  final Uri? uri;
  try {
    uri = await FilePicker.pickDirectory(
      dialogTitle: l10n.eduvidualDocsTitle,
      androidOptions: const FilePickerAndroidOptions(
        safOptions: AndroidSAFOptions(grant: AndroidSAFGrant.lifetime, accessMode: AndroidSAFAccessMode.readWrite),
      ),
    );
  } on PlatformException catch (e) {
    // already_active: the picker is open in another window (at a monitor).
    if (e.code != 'already_active') tell(e);
    return;
  }
  if (uri == null || !(uri.isScheme('file') || uri.isScheme('content'))) return;
  final old = store.docsFolder;
  final picked = uri.isScheme('file') ? uri.toFilePath() : '$uri';
  if (await store.chooseDocsFolder(picked) case final error?) {
    if (picked != old) await releaseDocsFolderGrant(picked);
    if (old != null) tell(error);
    return;
  }
  if (old != picked) await releaseDocsFolderGrant(old);
  await store.syncDocuments();
}

/// Gives back Android's lasting permission for a folder no longer used.
Future<void> releaseDocsFolderGrant(String? folder) async {
  if (folder == null || !folder.startsWith('content://')) return;
  try {
    await AndroidSAFHandle(accessMode: AndroidSAFAccessMode.readWrite, uri: Uri.parse(folder)).releaseGrant();
  } catch (_) {
    // Already gone.
  }
}
