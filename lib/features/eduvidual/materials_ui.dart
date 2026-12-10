import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/api/eduvidual_client.dart';
import 'package:units/core/models/course_materials.dart';
import 'package:units/core/services/file_download.dart';
import 'package:units/core/services/material_files.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/features/eduvidual/eduvidual_ui.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:url_launcher/url_launcher.dart';

/// Files above this size ask before they are downloaded.
const largeMaterialBytes = 50 * 1024 * 1024;

/// "1,4 MB", "320 KB".
String formatFileSize(int bytes, String locale) => bytes >= 1024 * 1024
    ? '${NumberFormat.decimalPatternDigits(locale: locale, decimalDigits: 1).format(bytes / (1024 * 1024))} MB'
    : '${(bytes / 1024).ceil()} KB';

/// Link to the materials of a subject (or a course without subject).
String materialsLink({String? subject, int? course}) => Uri(path: '/tasks', queryParameters: {
      'tab': 'docs',
      'subject': ?subject,
      if (course != null) 'course': '$course',
    }).toString();

/// Pull to refresh: the course contents now (they are otherwise fetched at
/// most every 6 h), then the usual sync.
Future<void> refreshMaterials(AppController controller) async {
  await controller.eduvidual.prefetchContents(force: true);
  await controller.refreshAll();
}

/// The planner's "Materials" tab: subjects with their course files, or one
/// subject's list (`?tab=docs&subject=DBI`, `&course=123` for the rest).
class MaterialsTab extends StatelessWidget {
  const MaterialsTab({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    String? param(String name) {
      try {
        return GoRouterState.of(context).uri.queryParameters[name];
      } catch (_) {
        return null; // not inside a GoRouter (tests)
      }
    }

    final subject = param('subject');
    final course = int.tryParse(param('course') ?? '');
    final edu = controller.eduvidual;
    if (edu.isConnected && subject != null) {
      return _MaterialsPage(
        key: ValueKey('s$subject'),
        controller: controller,
        seenKey: subject.toUpperCase(),
        title: controller.subjectCodeLabel(subject),
        materials: controller.materialsFor(subject),
      );
    }
    final other = course == null ? null : edu.courseById(course);
    if (edu.isConnected && other != null) {
      return _MaterialsPage(
        key: ValueKey('c$course'),
        controller: controller,
        seenKey: 'course:$course',
        title: controller.eduvidualCourseLabel(other.fullName),
        materials: controller.materialsOfCourse(other),
      );
    }
    return _SubjectList(controller: controller);
  }
}

class _SubjectList extends StatelessWidget {
  const _SubjectList({required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = context.colors;
    final edu = controller.eduvidual;
    final subjects = controller.materialSubjects;
    final others = controller.otherMaterialCourses;

    Widget row({required String title, required List<CourseMaterial> items, required String seenKey, required String link}) {
      final since = edu.materialsSeen(seenKey);
      final fresh = items.where((m) => isNewMaterial(m, since)).length;
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: Icon(Icons.folder_outlined, color: colors.accent),
        title: Text(title),
        subtitle: Text(l10n.materialsCount(items.length)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (fresh > 0) Pill(label: l10n.materialsNewCount(fresh), color: colors.accent, filled: true, dense: true),
            Icon(Icons.chevron_right, color: colors.textTertiary),
          ],
        ),
        onTap: () => context.go(link),
      );
    }

    return RefreshIndicator(
      onRefresh: () => refreshMaterials(controller),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          ContentWidth(
            maxWidth: 760,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!edu.isConnected)
                  EmptyState(
                    icon: Icons.folder_copy_outlined,
                    title: l10n.materialsConnectTitle,
                    message: kIsWeb
                        ? l10n.eduvidualWebHint
                        : controller.isDemo
                            ? null
                            : l10n.materialsConnectHint,
                    action: kIsWeb || controller.isDemo
                        ? null
                        : FilledButton.icon(
                            onPressed: () => unawaited(showEduvidualConnectSheet(context, controller)),
                            icon: const Icon(Icons.school_outlined, size: 18),
                            label: Text(l10n.eduvidualConnect),
                          ),
                  )
                else ...[
                  EduvidualStatusRow(controller: controller),
                  if (subjects.isEmpty && others.isEmpty)
                    EmptyState(
                      icon: Icons.folder_open_outlined,
                      title: l10n.materialsEmpty,
                      message: l10n.materialsEmptyHint,
                    ),
                  for (final s in subjects)
                    row(
                      title: controller.subjectCodeLabel(s),
                      items: controller.materialsFor(s),
                      seenKey: s,
                      link: materialsLink(subject: s),
                    ),
                  if (others.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(l10n.materialsOtherCourses, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    for (final c in others)
                      row(
                        title: controller.eduvidualCourseLabel(c.fullName),
                        items: controller.materialsOfCourse(c),
                        seenKey: 'course:${c.id}',
                        link: materialsLink(course: c.id),
                      ),
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Newer than the last visit of its subject page (never on the very first).
bool isNewMaterial(CourseMaterial m, DateTime? since) =>
    since != null && m.modified != null && m.modified!.isAfter(since);

/// One subject's (or course's) materials. Opening it marks them as seen;
/// the "new" marks stay for this visit.
class _MaterialsPage extends StatefulWidget {
  const _MaterialsPage({
    super.key,
    required this.controller,
    required this.seenKey,
    required this.title,
    required this.materials,
  });

  final AppController controller;
  final String seenKey;
  final String title;
  final List<CourseMaterial> materials;

  @override
  State<_MaterialsPage> createState() => _MaterialsPageState();
}

class _MaterialsPageState extends State<_MaterialsPage> {
  late final DateTime? _since;

  @override
  void initState() {
    super.initState();
    _since = widget.controller.eduvidual.materialsSeen(widget.seenKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(widget.controller.eduvidual.markMaterialsSeen(widget.seenKey));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // Back (Android, Esc) leads to the subject list, not out of the planner.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go(materialsLink());
      },
      child: RefreshIndicator(
        onRefresh: () => refreshMaterials(widget.controller),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 32),
          children: [
            ContentWidth(
              maxWidth: 760,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: l10n.materialsAllSubjects,
                        icon: const BackButtonIcon(),
                        onPressed: () => context.go(materialsLink()),
                      ),
                      const SizedBox(width: 4),
                      Expanded(child: Text(widget.title, style: theme.textTheme.titleMedium)),
                    ],
                  ),
                  if (widget.materials.isEmpty)
                    EmptyState(icon: Icons.folder_open_outlined, title: l10n.materialsNone, compact: true),
                  for (final m in widget.materials)
                    MaterialTile(key: ValueKey(m.key), controller: widget.controller, material: m, isNew: isNewMaterial(m, _since)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A file or link: tap opens it (downloading it first, with progress).
/// Offline, files that were never downloaded are greyed out.
class MaterialTile extends StatefulWidget {
  const MaterialTile({super.key, required this.controller, required this.material, this.isNew = false});

  final AppController controller;
  final CourseMaterial material;
  final bool isNew;

  /// Opens a web page in the browser (tests replace it).
  @visibleForTesting
  static Future<bool> Function(Uri url) launch = (url) => launchUrl(url, mode: LaunchMode.externalApplication);

  @override
  State<MaterialTile> createState() => _MaterialTileState();
}

class _MaterialTileState extends State<MaterialTile> {
  double? _progress;
  bool _loading = false;
  bool _cancelled = false;

  CourseMaterial get _m => widget.material;

  Future<void> _launch(Uri? url) async {
    if (url != null) await MaterialTile.launch(url);
  }

  Future<void> _open() async {
    if (_loading) {
      setState(() => _cancelled = true);
      return;
    }
    final m = _m;
    if (m.file == null) return _launch(m.webLink);
    if (kIsWeb) return _launch(webUri(m.moduleUrl)); // never the token link in a browser
    final store = widget.controller.eduvidual;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final local = store.localFile(m);
    try {
      // A copy deleted from the documents folder since: loaded again below.
      if (local != null && await local.exists()) return await MaterialFiles.open(local, mime: m.file!.mimeType);
      if (m.file!.size > largeMaterialBytes && !await _confirmLarge()) return;
      if (!mounted) return;
      setState(() {
        _loading = true;
        _cancelled = false;
        _progress = null;
      });
      final file = await store.download(
        m,
        onProgress: (received, total) {
          if (mounted && total > 0) setState(() => _progress = received / total);
        },
        cancelled: () => _cancelled || !mounted,
      );
      if (mounted) setState(() => _loading = false);
      await MaterialFiles.open(file, mime: m.file!.mimeType);
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      if (e is! DownloadCancelled) messenger.showSnackBar(SnackBar(content: Text(friendlyError(l10n, e))));
    }
  }

  /// "Download" (true), "Open in Eduvidual" or cancel (false).
  Future<bool> _confirmLarge() async {
    final l10n = context.l10n;
    final size = formatFileSize(_m.file!.size, l10n.localeName);
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.materialsLargeTitle),
        content: Text(l10n.materialsLargeBody(size)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.commonCancel)),
          TextButton(onPressed: () => Navigator.pop(context, 'web'), child: Text(l10n.eduvidualOpen)),
          FilledButton(onPressed: () => Navigator.pop(context, 'load'), child: Text(l10n.materialsDownload)),
        ],
      ),
    );
    if (choice == 'web') await _launch(webUri(_m.moduleUrl));
    return choice == 'load';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final dates = Dates.of(context);
    final m = _m;
    final edu = widget.controller.eduvidual;
    final saved = m.file != null && edu.localFile(m) != null;
    final offline = widget.controller.isOffline || edu.error?.kind == EduvidualErrorKind.network;
    final unavailable = m.file != null && !saved && !kIsWeb && offline;
    final details = [
      m.subtitle,
      if ((m.file?.size ?? 0) > 0) formatFileSize(m.file!.size, l10n.localeName),
      if (m.modified != null) dates.numeric(m.modified!),
      if (unavailable) l10n.materialsOffline,
    ].where((s) => s.isNotEmpty).join(' · ');

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      enabled: !unavailable || _loading,
      leading: Icon(unavailable ? Icons.cloud_off_outlined : eduvidualModuleIcon(m.module), color: colors.accent),
      title: Text(m.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(details, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.isNew) Pill(label: l10n.materialsNew, color: colors.accent, filled: true, dense: true),
          if (_loading)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Tooltip(
                message: l10n.commonCancel,
                child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(value: _progress, strokeWidth: 2.5)),
              ),
            )
          else if (saved)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Icon(Icons.download_done_rounded, size: 20, color: colors.signalSuccess, semanticLabel: l10n.materialsSaved),
            ),
        ],
      ),
      onTap: unavailable && !_loading ? null : () => unawaited(_open()),
    );
  }
}

/// The 3 newest materials of a subject and "All materials (n)", for the
/// lesson details and the grades sheet (both overlays: "All" closes them).
/// Nothing when the subject has no course.
class SubjectMaterialsSection extends StatelessWidget {
  const SubjectMaterialsSection({super.key, required this.controller, required this.subject});

  final AppController controller;
  final String subject;

  @override
  Widget build(BuildContext context) {
    if (!controller.eduvidual.isConnected || subject.isEmpty) return const SizedBox.shrink();
    final items = controller.materialsFor(subject);
    if (items.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.tasksTabDocs, style: theme.textTheme.titleSmall),
          for (final m in items.take(3)) MaterialTile(key: ValueKey(m.key), controller: controller, material: m),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () {
                final router = GoRouter.maybeOf(context);
                Navigator.of(context).maybePop();
                router?.go(materialsLink(subject: subject.toUpperCase()));
              },
              child: Text(l10n.materialsAll(items.length)),
            ),
          ),
        ],
      ),
    );
  }
}
