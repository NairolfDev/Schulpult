import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/services/search_index.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/eduvidual/materials_ui.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

/// Opens the global search; full screen on phones, a dialog elsewhere.
Future<void> showGlobalSearch(BuildContext context) {
  final controller = AppScope.read(context);
  final router = GoRouter.maybeOf(context);
  final compact = MediaQuery.sizeOf(context).width < 600;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: context.l10n.commonClose,
    barrierColor: Colors.black.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialogContext, _, _) => AppScope(
      controller: controller,
      child: _SearchPanel(compact: compact, onOpen: (hit) => _open(router, hit)),
    ),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(
        scale: Tween(begin: 0.98, end: 1.0).animate(animation),
        child: child,
      ),
    ),
  );
}

void _open(GoRouter? router, SearchHit hit) {
  if (router == null) return;
  final entity = hit.entity;
  if (entity != null && hit.route == '/filter') {
    router.go('/filter', extra: entity);
  } else if (hit.route != null) {
    router.go(hit.route!);
  }
}

/// The static entries (pages, actions, settings) the search can find.
List<SearchShortcut> searchShortcuts(AppLocalizations l10n) => [
      SearchShortcut(title: l10n.todoAdd, route: '/tasks?tab=mine&action=new', kind: SearchKind.action),
      SearchShortcut(title: l10n.searchActionPrint, route: '/absences?action=quickprint', kind: SearchKind.action),
      SearchShortcut(title: l10n.searchActionReport, route: '/absences?action=report', kind: SearchKind.action),
      SearchShortcut(title: l10n.navHome, route: '/home'),
      SearchShortcut(title: l10n.navTimetable, route: '/timetable'),
      SearchShortcut(title: l10n.navGrades, route: '/grades', keywords: l10n.searchKeywordsGrades),
      SearchShortcut(title: l10n.navAbsences, route: '/absences', keywords: l10n.searchKeywordsAbsences),
      SearchShortcut(title: l10n.navFilter, route: '/filter'),
      SearchShortcut(title: l10n.navTasks, route: '/tasks'),
      SearchShortcut(title: l10n.navMessages, route: '/messages'),
      SearchShortcut(title: l10n.navSettings, route: '/settings'),
      SearchShortcut(title: l10n.settingsSectionAppearance, route: '/settings', keywords: l10n.searchKeywordsAppearance),
      SearchShortcut(title: l10n.settingsSectionTimetable, route: '/settings', keywords: l10n.searchKeywordsTimetable),
      SearchShortcut(title: l10n.settingsSectionNotifications, route: '/settings', keywords: l10n.searchKeywordsNotifications),
      SearchShortcut(title: l10n.settingsSectionData, route: '/settings', keywords: l10n.searchKeywordsData),
      SearchShortcut(title: l10n.homeCustomize, route: '/settings', keywords: l10n.homeCustomizeHint),
    ];

SearchSources searchSourcesFor(AppController controller, AppLocalizations l10n) => SearchSources(
      master: controller.masterData,
      exams: controller.exams,
      homeworks: controller.homeworks,
      assignments: controller.eduvidual.isConnected ? controller.eduvidual.assignments : const [],
      materials: controller.eduvidual.isConnected ? searchMaterials(controller) : const [],
      messages: controller.messages,
      todos: controller.planner.data.todos,
      notes: controller.planner.data.notes,
      grades: controller.gradeBook.entries,
      shortcuts: searchShortcuts(l10n),
      subjectNames: controller.subjectLongNames,
    );

/// Course files and links of all subjects and other courses.
// ponytail: built per keystroke; cache per contents version if it gets slow.
List<SearchMaterial> searchMaterials(AppController controller) => [
      for (final s in controller.materialSubjects)
        for (final m in controller.materialsFor(s))
          (title: m.name, fileName: m.file?.name ?? '', subject: controller.subjectCodeLabel(s), route: materialsLink(subject: s)),
      for (final c in controller.otherMaterialCourses)
        for (final m in controller.materialsOfCourse(c))
          (
            title: m.name,
            fileName: m.file?.name ?? '',
            subject: controller.eduvidualCourseLabel(c.fullName),
            route: materialsLink(course: c.id),
          ),
    ];

String searchGroupLabel(AppLocalizations l10n, SearchKind kind) => switch (kind) {
      SearchKind.action => l10n.searchGroupAction,
      SearchKind.todo => l10n.searchGroupTodo,
      SearchKind.exam => l10n.searchGroupExam,
      SearchKind.homework => l10n.searchGroupHomework,
      SearchKind.material => l10n.searchGroupMaterial,
      SearchKind.subject => l10n.searchGroupSubject,
      SearchKind.teacher => l10n.searchGroupTeacher,
      SearchKind.room => l10n.searchGroupRoom,
      SearchKind.klasse => l10n.searchGroupClass,
      SearchKind.message => l10n.searchGroupMessage,
      SearchKind.note => l10n.searchGroupNote,
      SearchKind.grade => l10n.searchGroupGrade,
      SearchKind.setting => l10n.searchGroupSetting,
    };

IconData _iconFor(SearchKind kind) => switch (kind) {
      SearchKind.action => Icons.bolt_rounded,
      SearchKind.todo => Icons.checklist_rounded,
      SearchKind.exam => Icons.star_outline_rounded,
      SearchKind.homework => Icons.edit_note_rounded,
      SearchKind.material => Icons.description_outlined,
      SearchKind.subject => Icons.menu_book_outlined,
      SearchKind.teacher => Icons.person_outline,
      SearchKind.room => Icons.meeting_room_outlined,
      SearchKind.klasse => Icons.groups_outlined,
      SearchKind.message => Icons.mail_outline_rounded,
      SearchKind.note => Icons.sticky_note_2_outlined,
      SearchKind.grade => Icons.school_outlined,
      SearchKind.setting => Icons.tune_rounded,
    };

class _SearchPanel extends StatefulWidget {
  const _SearchPanel({required this.compact, required this.onOpen});

  final bool compact;
  final ValueChanged<SearchHit> onOpen;

  @override
  State<_SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<_SearchPanel> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  int _selected = 0;

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  List<SearchHit> _hits(AppController controller, AppLocalizations l10n) {
    final text = _query.text.trim();
    if (text.isEmpty) {
      return [
        for (final s in searchShortcuts(l10n).where((s) => s.kind == SearchKind.action))
          SearchHit(kind: s.kind, title: s.title, score: 1, route: s.route),
      ];
    }
    final hits = SearchIndex.search(text, searchSourcesFor(controller, l10n), now: controller.now);
    // Keep the visual (grouped) order for keyboard navigation.
    return [for (final (_, group) in SearchIndex.grouped(hits)) ...group];
  }

  void _choose(SearchHit hit) {
    Navigator.of(context).pop();
    widget.onOpen(hit);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event, List<SearchHit> hits) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = hits.isEmpty ? 0 : (_selected + 1) % hits.length);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() => _selected = hits.isEmpty ? 0 : (_selected - 1 + hits.length) % hits.length);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter && hits.isNotEmpty) {
      _choose(hits[_selected.clamp(0, hits.length - 1)]);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final l10n = context.l10n;
    final colors = context.colors;
    final theme = Theme.of(context);
    final hits = _hits(controller, l10n);
    if (_selected >= hits.length) _selected = 0;

    final children = <Widget>[];
    SearchKind? group;
    for (var i = 0; i < hits.length; i++) {
      final hit = hits[i];
      if (hit.kind != group) {
        group = hit.kind;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            _query.text.trim().isEmpty ? l10n.searchQuick : searchGroupLabel(l10n, hit.kind),
            style: theme.textTheme.labelMedium?.copyWith(color: colors.textSecondary),
          ),
        ));
      }
      final selected = i == _selected;
      children.add(ListTile(
        dense: true,
        selected: selected,
        selectedTileColor: colors.accent.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: Icon(_iconFor(hit.kind), color: selected ? colors.accent : colors.textSecondary),
        title: Text(hit.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: hit.subtitle.isEmpty
            ? null
            : Text(hit.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: selected && !widget.compact
            ? Icon(Icons.keyboard_return, size: 16, color: colors.textTertiary)
            : null,
        onTap: () => _choose(hit),
      ));
    }
    if (hits.isEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          l10n.searchNoResults(_query.text.trim()),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
        ),
      ));
    }

    final field = Focus(
      onKeyEvent: (node, event) => _onKey(node, event, hits),
      child: TextField(
        controller: _query,
        focusNode: _focus,
        autofocus: true,
        textInputAction: TextInputAction.search,
        onChanged: (_) => setState(() => _selected = 0),
        onSubmitted: (_) {
          if (hits.isNotEmpty) _choose(hits[_selected.clamp(0, hits.length - 1)]);
        },
        decoration: InputDecoration(
          hintText: l10n.searchHint,
          prefixIcon: widget.compact
              ? IconButton(
                  tooltip: l10n.commonBack,
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).pop(),
                )
              : const Icon(Icons.search_rounded),
          suffixIcon: _query.text.isEmpty
              ? null
              : IconButton(
                  tooltip: l10n.commonReset,
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _query.clear();
                    _selected = 0;
                  }),
                ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: field),
        Divider(height: 1, color: colors.border),
        Flexible(
          child: ListView(
            shrinkWrap: !widget.compact,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            children: children,
          ),
        ),
      ],
    );

    if (widget.compact) {
      return Material(color: colors.surface, child: SafeArea(child: body));
    }
    return SafeArea(
      child: Align(
        alignment: const Alignment(0, -0.6),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
            child: Material(
              color: colors.surface,
              elevation: 12,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}
