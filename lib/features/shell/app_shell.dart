import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/theme/app_theme.dart';
import 'package:units/features/auth/login_screen.dart';
import 'package:units/state/app_controller.dart';

/// Provides [AppController] to descendant widgets via [InheritedNotifier].
class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  /// Returns the nearest [AppController] and registers a rebuild dependency.
  static AppController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope found in context');
    return scope!.notifier!;
  }

  /// Returns the nearest [AppController], or `null` if none exists in [context].
  static AppController? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier;
  }
}

class _NavDestinationSpec {
  const _NavDestinationSpec({
    required this.path,
    required this.label,
    required this.shortLabel,
    required this.icon,
    required this.selectedIcon,
  });

  final String path;
  final String label;
  final String shortLabel;
  final IconData icon;
  final IconData selectedIcon;
}

const _primaryDestinations = <_NavDestinationSpec>[
  _NavDestinationSpec(
    path: '/home',
    label: 'Home',
    shortLabel: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home,
  ),
  _NavDestinationSpec(
    path: '/timetable',
    label: 'Stundenplan',
    shortLabel: 'Plan',
    icon: Icons.calendar_view_week_outlined,
    selectedIcon: Icons.calendar_view_week,
  ),
  _NavDestinationSpec(
    path: '/filter',
    label: 'Filter',
    shortLabel: 'Filter',
    icon: Icons.manage_search_outlined,
    selectedIcon: Icons.manage_search,
  ),
  _NavDestinationSpec(
    path: '/absences',
    label: 'Abwesenheiten',
    shortLabel: 'Fehlst.',
    icon: Icons.event_busy_outlined,
    selectedIcon: Icons.event_busy,
  ),
  _NavDestinationSpec(
    path: '/tasks',
    label: 'Aufgaben',
    shortLabel: 'Aufgaben',
    icon: Icons.checklist_outlined,
    selectedIcon: Icons.checklist,
  ),
  _NavDestinationSpec(
    path: '/messages',
    label: 'Postfach',
    shortLabel: 'Postfach',
    icon: Icons.mail_outline,
    selectedIcon: Icons.mail,
  ),
];

/// Adaptive navigation shell switching between bottom [NavigationBar] and [NavigationRail].
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.child,
    this.currentLocation = '/home',
    this.onNavigate,
  });

  final Widget? child;
  final String currentLocation;
  final ValueChanged<String>? onNavigate;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  String _fallbackLocation = '/home';

  String get _activeLocation =>
      widget.onNavigate != null ? widget.currentLocation : _fallbackLocation;

  void _navigateTo(String path) {
    if (widget.onNavigate != null) {
      widget.onNavigate!(path);
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(path);
      return;
    }
    setState(() {
      _fallbackLocation = path;
    });
  }

  bool _isEditingText() {
    final primary = FocusManager.instance.primaryFocus;
    final ctx = primary?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  void _handleShortcut(VoidCallback action) {
    if (_isEditingText()) return;
    action();
  }

  Future<void> _openMoreSheet(BuildContext context, AppController? controller) {
    final unread = controller?.unreadMessageCount ?? 0;
    final active = _activeLocation;

    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        Widget buildItem({
          required String path,
          required String label,
          required IconData icon,
          int badgeCount = 0,
        }) {
          final isSelected = active == path;
          return ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            selected: isSelected,
            selectedTileColor: colors.accent.withValues(alpha: 0.1),
            leading: badgeCount > 0
                ? Badge.count(
                    count: badgeCount,
                    child: Icon(
                      icon,
                      color: isSelected ? colors.accent : colors.textSecondary,
                    ),
                  )
                : Icon(
                    icon,
                    color: isSelected ? colors.accent : colors.textSecondary,
                  ),
            title: Text(
              label,
              style: TextStyle(
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color: isSelected ? colors.accent : colors.textPrimary,
              ),
            ),
            onTap: () {
              Navigator.of(sheetContext).pop();
              _navigateTo(path);
            },
          );
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                buildItem(
                  path: '/tasks',
                  label: 'Aufgaben',
                  icon: Icons.checklist_outlined,
                ),
                const SizedBox(height: 4),
                buildItem(
                  path: '/messages',
                  label: 'Postfach',
                  icon: Icons.mail_outline,
                  badgeCount: unread,
                ),
                const SizedBox(height: 4),
                buildItem(
                  path: '/settings',
                  label: 'Einstellungen',
                  icon: Icons.settings_outlined,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.maybeOf(context);
    final unread = controller?.unreadMessageCount ?? 0;
    final active = _activeLocation;
    final content = widget.child ?? _PlaceholderScreen(title: active);

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.digit1): () =>
            _handleShortcut(() => _navigateTo('/home')),
        const SingleActivator(LogicalKeyboardKey.digit2): () =>
            _handleShortcut(() => _navigateTo('/timetable')),
        const SingleActivator(LogicalKeyboardKey.digit3): () =>
            _handleShortcut(() => _navigateTo('/filter')),
        const SingleActivator(LogicalKeyboardKey.digit4): () =>
            _handleShortcut(() => _navigateTo('/absences')),
        const SingleActivator(LogicalKeyboardKey.digit5): () =>
            _handleShortcut(() => _navigateTo('/tasks')),
        const SingleActivator(LogicalKeyboardKey.digit6): () =>
            _handleShortcut(() => _navigateTo('/messages')),
        const SingleActivator(LogicalKeyboardKey.keyR): () => _handleShortcut(
              () {
                if (controller != null) {
                  unawaited(controller.refreshAll());
                }
              },
            ),
        const SingleActivator(LogicalKeyboardKey.keyP): () => _handleShortcut(
              () {
                controller?.setPendingAction('quickprint');
                _navigateTo('/absences');
              },
            ),
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktopOrTablet = constraints.maxWidth >= 700;
            if (!isDesktopOrTablet) {
              return _buildMobileScaffold(context, content, active, controller);
            }
            final isExtended = constraints.maxWidth >= 1080;
            return _buildRailScaffold(
              context,
              content,
              active,
              isExtended,
              unread,
            );
          },
        ),
      ),
    );
  }

  Widget _buildMobileScaffold(
    BuildContext context,
    Widget content,
    String active,
    AppController? controller,
  ) {
    final mobileIndex = switch (active) {
      '/home' => 0,
      '/timetable' => 1,
      '/filter' => 2,
      '/absences' => 3,
      _ => 4,
    };

    final unread = controller?.unreadMessageCount ?? 0;

    return Scaffold(
      body: SafeArea(child: content),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: context.colors.border, width: 1),
          ),
        ),
        child: NavigationBar(
          selectedIndex: mobileIndex,
          onDestinationSelected: (index) {
            switch (index) {
              case 0:
                _navigateTo('/home');
              case 1:
                _navigateTo('/timetable');
              case 2:
                _navigateTo('/filter');
              case 3:
                _navigateTo('/absences');
              case 4:
                _openMoreSheet(context, controller);
            }
          },
          destinations: [
            NavigationDestination(
              icon: Icon(_primaryDestinations[0].icon),
              selectedIcon: Icon(_primaryDestinations[0].selectedIcon),
              label: _primaryDestinations[0].shortLabel,
            ),
            NavigationDestination(
              icon: Icon(_primaryDestinations[1].icon),
              selectedIcon: Icon(_primaryDestinations[1].selectedIcon),
              label: _primaryDestinations[1].shortLabel,
            ),
            NavigationDestination(
              icon: Icon(_primaryDestinations[2].icon),
              selectedIcon: Icon(_primaryDestinations[2].selectedIcon),
              label: _primaryDestinations[2].shortLabel,
            ),
            NavigationDestination(
              icon: Icon(_primaryDestinations[3].icon),
              selectedIcon: Icon(_primaryDestinations[3].selectedIcon),
              label: _primaryDestinations[3].shortLabel,
            ),
            NavigationDestination(
              icon: unread > 0
                  ? Badge.count(
                      count: unread,
                      child: const Icon(Icons.more_horiz),
                    )
                  : const Icon(Icons.more_horiz),
              selectedIcon: unread > 0
                  ? Badge.count(
                      count: unread,
                      child: const Icon(Icons.more_horiz),
                    )
                  : const Icon(Icons.more_horiz),
              label: 'Mehr',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRailScaffold(
    BuildContext context,
    Widget content,
    String active,
    bool isExtended,
    int unread,
  ) {
    final colors = context.colors;
    final railIndex =
        _primaryDestinations.indexWhere((spec) => spec.path == active);
    final selectedIndex = railIndex >= 0 ? railIndex : null;
    final settingsSelected = active == '/settings';

    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            extended: isExtended,
            selectedIndex: selectedIndex,
            trailingAtBottom: true,
            labelType: isExtended
                ? NavigationRailLabelType.none
                : NavigationRailLabelType.all,
            leading: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isExtended ? 16 : 8,
                vertical: 16,
              ),
              child: isExtended
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _BrandMiniMark(color: colors.accent),
                        const SizedBox(width: 10),
                        Text(
                          'Units',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: colors.textPrimary,
                          ),
                        ),
                      ],
                    )
                  : _BrandMiniMark(color: colors.accent),
            ),
            onDestinationSelected: (index) {
              _navigateTo(_primaryDestinations[index].path);
            },
            destinations: [
              for (final spec in _primaryDestinations)
                NavigationRailDestination(
                  icon: spec.path == '/messages' && unread > 0
                      ? Badge.count(
                          count: unread,
                          child: Icon(spec.icon),
                        )
                      : Icon(spec.icon),
                  selectedIcon: spec.path == '/messages' && unread > 0
                      ? Badge.count(
                          count: unread,
                          child: Icon(spec.selectedIcon),
                        )
                      : Icon(spec.selectedIcon),
                  label: Text(spec.label),
                ),
            ],
            trailing: Padding(
              padding: const EdgeInsets.only(bottom: 16, top: 8),
              child: isExtended
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _navigateTo('/settings'),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: settingsSelected
                                ? colors.accent.withValues(alpha: 0.12)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                settingsSelected
                                    ? Icons.settings
                                    : Icons.settings_outlined,
                                size: 22,
                                color: settingsSelected
                                    ? colors.accent
                                    : colors.textSecondary,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Einstellungen',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: settingsSelected
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: settingsSelected
                                      ? colors.accent
                                      : colors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : IconButton(
                      tooltip: 'Einstellungen',
                      onPressed: () => _navigateTo('/settings'),
                      style: IconButton.styleFrom(
                        backgroundColor: settingsSelected
                            ? colors.accent.withValues(alpha: 0.12)
                            : Colors.transparent,
                      ),
                      icon: Icon(
                        settingsSelected
                            ? Icons.settings
                            : Icons.settings_outlined,
                        color: settingsSelected
                            ? colors.accent
                            : colors.textSecondary,
                      ),
                    ),
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: colors.border),
          Expanded(
            child: SafeArea(child: content),
          ),
        ],
      ),
    );
  }
}

class _BrandMiniMark extends StatelessWidget {
  const _BrandMiniMark({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Center(
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    );
  }
}

class _PlaceholderScreen extends StatelessWidget {
  const _PlaceholderScreen({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Text(
        title,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}

/// Builds the application [GoRouter] with auth redirects and deep-link action handling.
GoRouter createAppRouter(
  AppController controller, {
  WidgetBuilder? homeBuilder,
  WidgetBuilder? timetableBuilder,
  WidgetBuilder? filterBuilder,
  WidgetBuilder? absencesBuilder,
  WidgetBuilder? tasksBuilder,
  WidgetBuilder? messagesBuilder,
  WidgetBuilder? settingsBuilder,
}) {
  return GoRouter(
    initialLocation: '/home',
    refreshListenable: controller,
    redirect: (context, state) {
      final path = state.uri.path;
      final action = state.uri.queryParameters['action'];
      if ((path == '/timetable' || path == '/absences') &&
          action != null &&
          action.isNotEmpty) {
        if (controller.pendingAction != action) {
          Future.microtask(() => controller.setPendingAction(action));
        }
      }

      final isLoginRoute = state.matchedLocation == '/login';
      if (!controller.isAuthenticated) {
        return isLoginRoute ? null : '/login';
      }
      if (isLoginRoute) {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => AppShell(
          currentLocation: state.uri.path,
          onNavigate: (path) => context.go(path),
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) =>
                homeBuilder?.call(context) ??
                const _PlaceholderScreen(title: 'Home'),
          ),
          GoRoute(
            path: '/timetable',
            builder: (context, state) =>
                timetableBuilder?.call(context) ??
                const _PlaceholderScreen(title: 'Stundenplan'),
          ),
          GoRoute(
            path: '/filter',
            builder: (context, state) =>
                filterBuilder?.call(context) ??
                const _PlaceholderScreen(title: 'Filter'),
          ),
          GoRoute(
            path: '/absences',
            builder: (context, state) =>
                absencesBuilder?.call(context) ??
                const _PlaceholderScreen(title: 'Abwesenheiten'),
          ),
          GoRoute(
            path: '/tasks',
            builder: (context, state) =>
                tasksBuilder?.call(context) ??
                const _PlaceholderScreen(title: 'Aufgaben'),
          ),
          GoRoute(
            path: '/messages',
            builder: (context, state) =>
                messagesBuilder?.call(context) ??
                const _PlaceholderScreen(title: 'Postfach'),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) =>
                settingsBuilder?.call(context) ??
                const _PlaceholderScreen(title: 'Einstellungen'),
          ),
        ],
      ),
    ],
  );
}
