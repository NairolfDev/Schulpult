import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:units/l10n/l10n.dart';

/// Long-press shortcuts on the app icon (Android and iOS): timetable,
/// search, new task and the excuse note. Each opens a `units://` link.
abstract final class AppShortcuts {
  static const _actions = QuickActions();

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  /// Link opened by each shortcut type.
  static const links = {
    'timetable': 'units://timetable',
    'search': 'units://search',
    'new_task': 'units://tasks/new',
    'print_excuse': 'units://absences/quickprint',
  };

  static String? _labelsFor;

  /// Registers the handler; call once, early, so a cold start from a
  /// shortcut is delivered too.
  static void initialize(void Function(Uri) onLink) {
    if (!isSupported) return;
    try {
      unawaited(_actions.initialize((type) {
        final link = links[type];
        if (link != null) onLink(Uri.parse(link));
      }));
    } catch (_) {
      // No platform channel (tests).
    }
  }

  /// (Re)writes the shortcut titles in the app language.
  static Future<void> update(AppLocalizations l10n) async {
    if (!isSupported || _labelsFor == l10n.localeName) return;
    _labelsFor = l10n.localeName;
    final android = defaultTargetPlatform == TargetPlatform.android;
    try {
      await _actions.setShortcutItems([
        ShortcutItem(
          type: 'timetable',
          localizedTitle: l10n.shortcutTimetable,
          icon: android ? 'ic_shortcut_timetable' : null,
        ),
        ShortcutItem(
          type: 'search',
          localizedTitle: l10n.shortcutSearch,
          icon: android ? 'ic_shortcut_search' : null,
        ),
        ShortcutItem(
          type: 'new_task',
          localizedTitle: l10n.shortcutNewTask,
          icon: android ? 'ic_shortcut_add' : null,
        ),
        ShortcutItem(
          type: 'print_excuse',
          localizedTitle: l10n.shortcutPrintExcuse,
          icon: android ? 'ic_shortcut_print' : null,
        ),
      ]);
    } catch (_) {
      _labelsFor = null;
    }
  }
}
