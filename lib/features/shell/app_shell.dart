import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/core/widgets/common.dart';
import 'package:units/core/widgets/search_launcher.dart';
import 'package:units/core/widgets/units_logo.dart';
import 'package:units/features/auth/login_screen.dart';
import 'package:units/features/grades/grade_prompt_sheet.dart';
import 'package:units/features/onboarding/school_search_screen.dart';
import 'package:units/features/onboarding/welcome_screen.dart';
import 'package:units/features/profiles/profile_picker_screen.dart';
import 'package:units/features/search/global_search.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';
import 'package:units/state/app_scope.dart';

export 'package:units/state/app_scope.dart';

class _Destination {
  const _Destination(this.path, this.icon, this.selectedIcon);

  final String path;
  final IconData icon;
  final IconData selectedIcon;

  String label(AppLocalizations l10n) => switch (path) {
        '/home' => l10n.navHome,
        '/timetable' => l10n.navTimetable,
        '/grades' => l10n.navGrades,
        '/absences' => l10n.navAbsences,
        '/filter' => l10n.navFilter,
        '/tasks' => l10n.navTasks,
        '/messages' => l10n.navMessages,
        _ => l10n.navSettings,
      };
}

const _allDestinations = <_Destination>[
  _Destination('/home', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded),
  _Destination('/timetable', Icons.calendar_view_week_outlined, Icons.calendar_view_week_rounded),
  _Destination('/grades', Icons.school_outlined, Icons.school_rounded),
  _Destination('/absences', Icons.event_busy_outlined, Icons.event_busy_rounded),
  _Destination('/filter', Icons.travel_explore_outlined, Icons.travel_explore_rounded),
  _Destination('/tasks', Icons.assignment_outlined, Icons.assignment_rounded),
  _Destination('/messages', Icons.mail_outline_rounded, Icons.mail_rounded),
];

const _mobileTabs = 4;

/// Adaptive navigation shell: bottom bar on phones, rail on large windows.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.child,
    this.currentLocation = '/home',
    this.onNavigate,
    this.openSearch = false,
  });

  final Widget child;
  final String currentLocation;

  /// `?action=search` (e.g. app shortcut): opens the search once.
  final bool openSearch;
  final ValueChanged<String>? onNavigate;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppController? _controller;
  bool _promptScheduled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = AppScope.read(context);
    if (!identical(controller, _controller)) {
      _controller?.removeListener(_maybeShowPrompts);
      _controller = controller..addListener(_maybeShowPrompts);
      _maybeShowPrompts();
    }
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    if (widget.openSearch) _scheduleSearch();
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.openSearch && !oldWidget.openSearch) _scheduleSearch();
  }

  void _scheduleSearch() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openSearch();
      _navigate(widget.currentLocation);
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _controller?.removeListener(_maybeShowPrompts);
    super.dispose();
  }

  Map<ShortcutActivator, VoidCallback> _bindings = const {};

  /// App-wide shortcuts, independent of which widget has focus. Ignored while
  /// a dialog, sheet or menu is open.
  bool _onKey(KeyEvent event) {
    if (!mounted || ModalRoute.of(context)?.isCurrent == false) return false;
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext != null && focusContext.mounted && ModalRoute.of(focusContext) is PopupRoute) {
      return false;
    }
    for (final entry in _bindings.entries) {
      if (entry.key.accepts(event, HardwareKeyboard.instance)) {
        entry.value();
        return true;
      }
    }
    return false;
  }

  /// Grade questions appear once per session after the first sync.
  void _maybeShowPrompts() {
    final controller = _controller;
    if (controller == null || _promptScheduled) return;
    if (controller.phase != AppPhase.ready || controller.isSyncing) return;
    if (controller.lastSyncedAt == null || !controller.shouldShowGradePrompts) return;
    _promptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      controller.markGradePromptsShown();
      await showGradePromptSheet(context, controller.gradePrompts);
      _promptScheduled = false;
    });
  }

  void _navigate(String path) {
    if (widget.onNavigate != null) {
      widget.onNavigate!(path);
    } else {
      GoRouter.maybeOf(context)?.go(path);
    }
  }

  bool _isEditingText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  void _shortcut(VoidCallback action) {
    if (_isEditingText()) return;
    action();
  }

  /// Without messages at the school, no Messages tab (it is the last one).
  var _destinations = _allDestinations;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final active = widget.currentLocation;
    _destinations = controller.hasMessages
        ? _allDestinations
        : [for (final d in _allDestinations) if (d.path != '/messages') d];

    _bindings = <ShortcutActivator, VoidCallback>{
      for (var i = 0; i < _destinations.length; i++)
        SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i)): () =>
            _shortcut(() => _navigate(_destinations[i].path)),
      const SingleActivator(LogicalKeyboardKey.keyR): () =>
          _shortcut(() => unawaited(controller.refreshAll())),
      const SingleActivator(LogicalKeyboardKey.keyR, control: true): () =>
          unawaited(controller.refreshAll()),
      const SingleActivator(LogicalKeyboardKey.f5): () =>
          unawaited(controller.refreshAll()),
      const SingleActivator(LogicalKeyboardKey.keyP): () => _shortcut(() {
            controller.setPendingAction('quickprint');
            _navigate('/absences');
          }),
      const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
          _navigate('/settings'),
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): _openSearch,
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _openSearch,
      const CharacterActivator('/'): () => _shortcut(_openSearch),
      const CharacterActivator('?'): () =>
          _shortcut(() => showShortcutsHelp(context)),
      const SingleActivator(LogicalKeyboardKey.slash, shift: true): () =>
          _shortcut(() => showShortcutsHelp(context)),
    };

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SyncBar(visible: controller.isLoading || controller.isSyncing),
        if (controller.isOffline)
          _OfflineChip(
            syncedAt: controller.lastSyncedAt,
            now: controller.now,
            busy: controller.isLoading || controller.isSyncing,
            onRetry: controller.reconnect,
            onDetails: () => showErrorDetails(context, controller.error?.detail ?? ''),
          )
        else if (controller.error != null && controller.error!.kind != AppErrorKind.auth)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: ContentWidth(
              child: AppErrorBanner(
                error: controller.error!,
                onRetry: controller.reconnect,
                onDismiss: controller.clearError,
              ),
            ),
          ),
        Expanded(child: widget.child),
      ],
    );

    return SearchLauncher(
        onOpen: _openSearch,
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 600) {
                return _buildMobile(context, controller, content, active);
              }
              return _buildRail(
                context,
                controller,
                content,
                active,
                extended: constraints.maxWidth >= 1200,
              );
            },
          ),
        ),
    );
  }

  bool _searchOpen = false;

  void _openSearch() {
    if (_searchOpen) return;
    _searchOpen = true;
    showGlobalSearch(context).whenComplete(() => _searchOpen = false);
  }

  Widget _badged(Widget icon, int count) =>
      count > 0 ? Badge.count(count: count, child: icon) : icon;

  int _absenceBadge(AppController controller) {
    final summary = controller.absenceSummary;
    return summary.severity.isWarning ? summary.openEntries : 0;
  }

  Widget _buildMobile(
    BuildContext context,
    AppController controller,
    Widget content,
    String active,
  ) {
    final l10n = context.l10n;
    final index = _destinations.indexWhere((d) => d.path == active);
    final selected = index >= 0 && index < _mobileTabs ? index : _mobileTabs;
    final moreBadge = controller.unreadMessageCount;
    return Scaffold(
      body: SafeArea(bottom: false, child: content),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: context.colors.border)),
        ),
        child: NavigationBar(
          selectedIndex: selected,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) {
            if (i < _mobileTabs) {
              _navigate(_destinations[i].path);
            } else {
              unawaited(_openMoreSheet(context, controller, active));
            }
          },
          destinations: [
            for (var i = 0; i < _mobileTabs; i++)
              NavigationDestination(
                icon: _badged(
                  Icon(_destinations[i].icon),
                  _destinations[i].path == '/absences' ? _absenceBadge(controller) : 0,
                ),
                selectedIcon: Icon(_destinations[i].selectedIcon),
                label: _destinations[i].label(l10n),
              ),
            NavigationDestination(
              icon: _badged(const Icon(Icons.menu_rounded), moreBadge),
              label: l10n.navMore,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMoreSheet(
    BuildContext context,
    AppController controller,
    String active,
  ) {
    final l10n = context.l10n;
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        Widget item(String path, IconData icon, String label, {int badge = 0}) {
          final isSelected = active == path;
          return ListTile(
            selected: isSelected,
            selectedTileColor: colors.accent.withValues(alpha: 0.1),
            leading: _badged(
              Icon(icon, color: isSelected ? colors.accent : colors.textSecondary),
              badge,
            ),
            title: Text(label),
            onTap: () {
              Navigator.of(sheetContext).pop();
              _navigate(path);
            },
          );
        }

        final profile = controller.activeProfile;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (profile != null)
                ListTile(
                  leading: ProfileAvatar(profile: profile),
                  title: Text(profile.effectiveStudentName),
                  subtitle: Text(profile.schoolLabel),
                  trailing: TextButton(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      controller.showProfilePicker();
                    },
                    child: Text(l10n.profilesSwitch),
                  ),
                ),
              const Divider(height: 16),
              for (final d in _destinations.skip(_mobileTabs))
                item(
                  d.path,
                  d.icon,
                  d.label(l10n),
                  badge: d.path == '/messages' ? controller.unreadMessageCount : 0,
                ),
              item('/settings', Icons.settings_outlined, l10n.navSettings),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRail(
    BuildContext context,
    AppController controller,
    Widget content,
    String active, {
    required bool extended,
  }) {
    final l10n = context.l10n;
    final colors = context.colors;
    final index = _destinations.indexWhere((d) => d.path == active);
    final profile = controller.activeProfile;
    final settingsSelected = active == '/settings';

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: extended,
            minExtendedWidth: 220,
            selectedIndex: index >= 0 ? index : null,
            labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
              child: Column(
                children: [
                  extended ? const UnitsWordmark(size: 32) : const UnitsLogo(size: 36),
                  const SizedBox(height: 8),
                  if (extended)
                    SizedBox(
                      width: 200,
                      child: OutlinedButton.icon(
                        onPressed: _openSearch,
                        icon: const Icon(Icons.search_rounded, size: 18),
                        label: Row(
                          children: [
                            Expanded(child: Text(l10n.searchTitle)),
                            Text('Ctrl K', style: TextStyle(fontSize: 11, color: colors.textTertiary)),
                          ],
                        ),
                      ),
                    )
                  else
                    IconButton(
                      tooltip: '${l10n.searchTitle} (Ctrl+K)',
                      onPressed: _openSearch,
                      icon: const Icon(Icons.search_rounded),
                    ),
                ],
              ),
            ),
            onDestinationSelected: (i) => _navigate(_destinations[i].path),
            destinations: [
              for (final d in _destinations)
                NavigationRailDestination(
                  icon: _badged(
                    Icon(d.icon),
                    switch (d.path) {
                      '/messages' => controller.unreadMessageCount,
                      '/absences' => _absenceBadge(controller),
                      _ => 0,
                    },
                  ),
                  selectedIcon: Icon(d.selectedIcon),
                  label: Text(d.label(l10n)),
                ),
            ],
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: l10n.navSettings,
                        isSelected: settingsSelected,
                        onPressed: () => _navigate('/settings'),
                        style: IconButton.styleFrom(
                          backgroundColor: settingsSelected
                              ? colors.accent.withValues(alpha: 0.14)
                              : null,
                        ),
                        icon: Icon(
                          settingsSelected ? Icons.settings : Icons.settings_outlined,
                          color: settingsSelected ? colors.accent : colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (profile != null)
                        _ProfileMenuButton(controller: controller, profile: profile),
                    ],
                  ),
                ),
              ),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: colors.border),
          Expanded(child: SafeArea(child: content)),
        ],
      ),
    );
  }
}

class _ProfileMenuButton extends StatelessWidget {
  const _ProfileMenuButton({required this.controller, required this.profile});

  final AppController controller;
  final SchoolProfile profile;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopupMenuButton<String>(
      tooltip: '${profile.effectiveStudentName} · ${profile.schoolLabel}',
      position: PopupMenuPosition.over,
      offset: const Offset(56, -8),
      onSelected: (value) {
        switch (value) {
          case 'switch':
            controller.showProfilePicker();
          case 'add':
            controller.beginAddProfile();
          default:
            unawaited(controller.activateProfile(value));
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: ListTile(
            leading: ProfileAvatar(profile: profile, size: 32),
            title: Text(profile.effectiveStudentName),
            subtitle: Text(profile.schoolLabel),
          ),
        ),
        const PopupMenuDivider(),
        for (final other in controller.profiles.where((p) => p.id != profile.id))
          PopupMenuItem(
            value: other.id,
            child: ListTile(
              dense: true,
              leading: ProfileAvatar(profile: other, size: 28),
              title: Text(other.schoolLabel),
              subtitle: Text(other.effectiveStudentName),
            ),
          ),
        PopupMenuItem(
          value: 'add',
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.add),
            title: Text(l10n.profilesAdd),
          ),
        ),
        PopupMenuItem(
          value: 'switch',
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.switch_account_outlined),
            title: Text(l10n.profilesManage),
          ),
        ),
      ],
      child: ProfileAvatar(profile: profile, size: 40),
    );
  }
}

/// Thin indeterminate bar while syncing (separate from lesson progress).
class _SyncBar extends StatelessWidget {
  const _SyncBar({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 2,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 250),
        child: visible
            ? LinearProgressIndicator(
                minHeight: 2,
                backgroundColor: Colors.transparent,
                color: context.colors.accent.withValues(alpha: 0.7),
              )
            : null,
      ),
    );
  }
}

/// Overlay listing all keyboard shortcuts (`?`).
Future<void> showShortcutsHelp(BuildContext context) {
  final l10n = context.l10n;
  Widget row(String keys, String label) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 120,
              child: Wrap(
                spacing: 4,
                children: [
                  for (final k in keys.split(' '))
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: context.colors.surfaceNested,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: context.colors.border),
                      ),
                      child: Text(
                        k,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: Text(label)),
          ],
        ),
      );
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.keyboard_outlined),
      title: Text(l10n.shortcutsTitle),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row('1 … 7', l10n.shortcutTabs),
            row('← →', l10n.shortcutPrevNext),
            row('T', l10n.shortcutToday),
            row('V', l10n.shortcutViewToggle),
            row('R F5', l10n.shortcutRefresh),
            row('P', l10n.shortcutPrint),
            row('Ctrl+K /', l10n.shortcutSearch),
            row('Ctrl+,', l10n.navSettings),
            row('Esc', l10n.commonClose),
            row('?', l10n.shortcutHelp),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonClose),
        ),
      ],
    ),
  );
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const UnitsLogo(size: 88),
            const SizedBox(height: 24),
            SizedBox(
              width: 120,
              child: LinearProgressIndicator(
                minHeight: 3,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _onboardingRoutes = {'/welcome', '/school', '/login'};
const _entryRoutes = {'/splash', '/welcome', '/school', '/login', '/profiles'};

/// Decides where the router may go in the current [AppPhase].
String? appRedirect(AppController controller, String location) {
  switch (controller.phase) {
    case AppPhase.starting:
      return location == '/splash' ? null : '/splash';
    case AppPhase.onboarding:
      if (_onboardingRoutes.contains(location)) return null;
      return controller.isAddingProfile ? '/school' : '/welcome';
    case AppPhase.choosingProfile:
      if (controller.isAddingProfile && {'/school', '/login'}.contains(location)) {
        return null;
      }
      return location == '/profiles' ? null : '/profiles';
    case AppPhase.needsLogin:
      if (controller.isAddingProfile && {'/school', '/login'}.contains(location)) {
        return null;
      }
      return location == '/login' ? null : '/login';
    case AppPhase.ready:
      if (controller.isAddingProfile) {
        return {'/school', '/login'}.contains(location) ? null : '/school';
      }
      if (_entryRoutes.contains(location)) return controller.settings.startTab;
      return null;
  }
}

/// Builds the application router.
GoRouter createAppRouter(
  AppController controller, {
  required WidgetBuilder homeBuilder,
  required WidgetBuilder timetableBuilder,
  required WidgetBuilder gradesBuilder,
  required WidgetBuilder absencesBuilder,
  required Widget Function(BuildContext context, UntisEntity? initial) filterBuilder,
  required WidgetBuilder tasksBuilder,
  required WidgetBuilder messagesBuilder,
  required WidgetBuilder settingsBuilder,
}) {
  // Material "fade through" between tabs; instant with reduced motion.
  Page<void> fade(GoRouterState state, Widget child) => CustomTransitionPage<void>(
        key: state.pageKey,
        child: child,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 120),
        transitionsBuilder: (context, animation, secondary, child) {
          if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
          final curved = CurvedAnimation(parent: animation, curve: const Interval(0.3, 1, curve: Curves.easeOut));
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.985, end: 1).animate(curved),
              child: child,
            ),
          );
        },
      );

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: controller,
    redirect: (context, state) {
      final path = state.uri.path;
      final action = state.uri.queryParameters['action'];
      if ((path == '/timetable' || path == '/absences') &&
          action != null &&
          action.isNotEmpty &&
          controller.pendingAction != action) {
        Future.microtask(() => controller.setPendingAction(action));
      }
      return appRedirect(controller, state.matchedLocation);
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const _SplashScreen()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/school', builder: (_, _) => const SchoolSearchScreen()),
      GoRoute(
        path: '/login',
        builder: (_, state) =>
            LoginScreen(manual: state.uri.queryParameters['manual'] == '1'),
      ),
      GoRoute(path: '/profiles', builder: (_, _) => const ProfilePickerScreen()),
      ShellRoute(
        builder: (context, state, child) => AppShell(
          currentLocation: state.uri.path,
          openSearch: state.uri.queryParameters['action'] == 'search',
          onNavigate: (path) => context.go(path),
          child: child,
        ),
        routes: [
          GoRoute(path: '/home', pageBuilder: (c, s) => fade(s, homeBuilder(c))),
          GoRoute(path: '/timetable', pageBuilder: (c, s) => fade(s, timetableBuilder(c))),
          GoRoute(path: '/grades', pageBuilder: (c, s) => fade(s, gradesBuilder(c))),
          GoRoute(path: '/absences', pageBuilder: (c, s) => fade(s, absencesBuilder(c))),
          GoRoute(
            path: '/filter',
            pageBuilder: (c, s) => fade(
              s,
              filterBuilder(c, s.extra is UntisEntity ? s.extra! as UntisEntity : null),
            ),
          ),
          GoRoute(path: '/tasks', pageBuilder: (c, s) => fade(s, tasksBuilder(c))),
          GoRoute(path: '/messages', pageBuilder: (c, s) => fade(s, messagesBuilder(c))),
          GoRoute(path: '/settings', pageBuilder: (c, s) => fade(s, settingsBuilder(c))),
        ],
      ),
    ],
  );
}

/// Compact hint while WebUntis is unreachable: "Offline · As of 07:42".
/// Tapping retries; saved data stays usable underneath. After 24 h without
/// a sync it turns into a warning that explains before it retries.
class _OfflineChip extends StatelessWidget {
  const _OfflineChip({
    required this.syncedAt,
    required this.now,
    required this.busy,
    required this.onRetry,
    required this.onDetails,
  });

  final DateTime? syncedAt;
  final DateTime now;
  final bool busy;
  final VoidCallback onRetry;
  final VoidCallback onDetails;

  Future<void> _explain(BuildContext context) async {
    final l10n = context.l10n;
    final sync = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.warning_amber_rounded),
        content: Text(l10n.offlineStaleHint),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.commonClose)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.offlineSyncNow)),
        ],
      ),
    );
    if (sync == true) onRetry();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colors;
    final synced = syncedAt;
    final stale = synced != null && now.difference(synced) >= const Duration(hours: 24);
    // Calendar days (Monday 22:00 is two days before Wednesday 21:00).
    int days(DateTime d) => DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    final label = [
      l10n.commonOffline,
      if (synced != null)
        l10n.homeSynced(
          stale ? l10n.commonDaysAgo(days(synced)) : Dates.of(context).relative(synced, now, l10n),
        ),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Center(
        child: Semantics(
          button: true,
          liveRegion: true,
          label: '$label. ${stale ? l10n.offlineStaleHint : l10n.errorNetwork}',
          hint: stale ? l10n.offlineSyncNow : l10n.commonRetry,
          excludeSemantics: true,
          child: Material(
            color: colors.signalChange.withValues(alpha: stale ? 0.22 : 0.12),
            shape: StadiumBorder(
              side: BorderSide(color: colors.signalChange.withValues(alpha: stale ? 0.7 : 0.35)),
            ),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: busy ? null : (stale ? () => _explain(context) : onRetry),
              onLongPress: onDetails,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      stale ? Icons.warning_amber_rounded : Icons.cloud_off_rounded,
                      size: 16,
                      color: colors.signalChange,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: colors.textPrimary),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (busy)
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    else
                      Icon(Icons.refresh_rounded, size: 18, color: colors.textSecondary),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
