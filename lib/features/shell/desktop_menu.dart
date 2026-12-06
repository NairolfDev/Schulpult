import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:units/core/models/untis_models.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// The macOS menu bar: app menu, "Go" (today, weeks, tabs, search, refresh)
/// and the window menu. Other platforms get [child] unchanged.
class DesktopMenuBar extends StatelessWidget {
  const DesktopMenuBar({
    super.key,
    required this.controller,
    required this.onLink,
    required this.child,
    this.enabled,
  });

  final AppController controller;

  /// Opens a `units://` link (the same routes as widgets and shortcuts).
  final void Function(Uri link) onLink;
  final Widget child;

  /// Overrides the platform check (tests).
  final bool? enabled;

  static bool get isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  void _open(String link) => onLink(Uri.parse(link));

  void _week(int offset) {
    final monday = controller.selectedWeekStart.add(Duration(days: 7 * offset));
    _open('units://timetable?date=${formatUntisDate(monday)}');
  }

  static PlatformMenuItem? _provided(PlatformProvidedMenuItemType type) =>
      PlatformProvidedMenuItem.hasMenu(type) ? PlatformProvidedMenuItem(type: type) : null;

  /// A group, or null when none of its items exists on this platform.
  static PlatformMenuItem? _group(List<PlatformMenuItem> members) =>
      members.isEmpty ? null : PlatformMenuItemGroup(members: members);

  /// The menus, also used by the tests.
  List<PlatformMenuItem> menus(AppLocalizations l10n) {
    final tabs = <(String, String)>[
      (l10n.navHome, 'units://home'),
      (l10n.navTimetable, 'units://timetable'),
      (l10n.navGrades, 'units://grades'),
      (l10n.navAbsences, 'units://absences'),
      (l10n.navFilter, 'units://filter'),
      (l10n.navTasks, 'units://tasks'),
      (l10n.navMessages, 'units://messages'),
    ];
    return [
      PlatformMenu(
        label: l10n.appName,
        menus: [
          ?_group([?_provided(PlatformProvidedMenuItemType.about)]),
          ?_group([
            PlatformMenuItem(
              label: l10n.menuSettings,
              shortcut: const SingleActivator(LogicalKeyboardKey.comma, meta: true),
              onSelected: () => _open('units://settings'),
            ),
          ]),
          ?_group([
            ?_provided(PlatformProvidedMenuItemType.servicesSubmenu),
          ]),
          ?_group([
            ?_provided(PlatformProvidedMenuItemType.hide),
            ?_provided(PlatformProvidedMenuItemType.hideOtherApplications),
            ?_provided(PlatformProvidedMenuItemType.showAllApplications),
          ]),
          ?_group([?_provided(PlatformProvidedMenuItemType.quit)]),
        ],
      ),
      PlatformMenu(
        label: l10n.menuGo,
        menus: [
          ?_group([
            PlatformMenuItem(
              label: l10n.commonToday,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyT, meta: true),
              onSelected: () => _open('units://timetable?date=${formatUntisDate(controller.now)}'),
            ),
            PlatformMenuItem(
              label: l10n.timetablePrevWeek,
              shortcut: const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true),
              onSelected: () => _week(-1),
            ),
            PlatformMenuItem(
              label: l10n.timetableNextWeek,
              shortcut: const SingleActivator(LogicalKeyboardKey.bracketRight, meta: true),
              onSelected: () => _week(1),
            ),
          ]),
          ?_group([
            for (var i = 0; i < tabs.length; i++)
              PlatformMenuItem(
                label: tabs[i].$1,
                shortcut: SingleActivator(
                  LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i),
                  meta: true,
                ),
                onSelected: () => _open(tabs[i].$2),
              ),
          ]),
          ?_group([
            PlatformMenuItem(
              label: l10n.menuSearch,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyF, meta: true),
              onSelected: () => _open('units://search'),
            ),
            PlatformMenuItem(
              label: l10n.menuRefresh,
              shortcut: const SingleActivator(LogicalKeyboardKey.keyR, meta: true),
              onSelected: () => _open('units://refresh'),
            ),
          ]),
        ],
      ),
      PlatformMenu(
        label: l10n.menuWindow,
        menus: [
          ?_group([
            ?_provided(PlatformProvidedMenuItemType.minimizeWindow),
            ?_provided(PlatformProvidedMenuItemType.zoomWindow),
            ?_provided(PlatformProvidedMenuItemType.toggleFullScreen),
          ]),
          ?_group([
            ?_provided(PlatformProvidedMenuItemType.arrangeWindowsInFront),
          ]),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (!(enabled ?? isSupported)) return child;
    return PlatformMenuBar(menus: menus(context.l10n), child: child);
  }
}
