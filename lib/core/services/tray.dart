import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:units/core/services/desktop_window.dart';
import 'package:units/core/services/notification_service.dart';
import 'package:units/core/services/widget_sync_service.dart';
import 'package:units/l10n/l10n.dart';
import 'package:units/state/app_controller.dart';

/// The Schulpult icon in the Windows notification area: its menu in the
/// app's language, the current or next lesson as tooltip. The icon itself
/// lives in windows/runner/flutter_window.cpp.
class Tray {
  Tray._();

  static const channel = MethodChannel('schulpult/tray');

  @visibleForTesting
  static bool isSupported = !kIsWeb && Platform.isWindows;

  static AppController? _controller;
  static Timer? _timer;
  static Map<String, String>? _sent;
  static bool _hinted = false;

  static const hintKey = 'tray_hint_shown';

  /// "Mit Windows starten" (the Run key, `--hidden`); null until read.
  static final autostart = ValueNotifier<bool?>(null);

  /// Autostart is offered: Windows, installed with the setup.
  static bool get canAutostart => isSupported && DesktopWindow.installedBySetup;

  /// Shows a notification (tests replace it).
  @visibleForTesting
  static Future<void> Function(String title, String body) notify = (title, body) async {
    if (!await NotificationService.init()) return;
    await NotificationService.plugin.show(id: 0x7A1, title: title, body: body);
  };

  /// Shows the icon. [onSync]: "Jetzt synchronisieren" in its menu.
  static void start(AppController controller, {required VoidCallback onSync}) {
    if (!isSupported) return;
    _controller = controller;
    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'sync':
          onSync();
        case 'shown':
          await DesktopWindow.onShown();
        case 'autostart': // ticked in the tray menu
          autostart.value = call.arguments == true;
        case 'closedToTray':
          DesktopWindow.visible.value = false;
          await _closedToTray();
      }
    });
    // Also while the window sits hidden in the tray, when the app's own
    // ticker sleeps.
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(update()));
    unawaited(update());
    if (canAutostart) unawaited(_readAutostart());
  }

  static Future<void> _readAutostart() async {
    try {
      autostart.value = await channel.invokeMethod<bool>('getAutostart');
    } catch (_) {
      // Runner without autostart (tests).
    }
  }

  /// The switch in the settings; the tray menu changes it natively.
  static Future<void> setAutostart(bool on) async {
    try {
      await channel.invokeMethod<void>('setAutostart', on);
      autostart.value = on;
    } catch (e) {
      debugPrint('Autostart: $e'); // a locked-down PC: the switch stays
    }
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
    _controller = null;
    _sent = null;
    _hinted = false;
    autostart.value = null;
    if (isSupported) channel.setMethodCallHandler(null);
  }

  /// The X hides the window. The first time ever, a notification says where
  /// Schulpult went.
  static Future<void> _closedToTray() async {
    final controller = _controller;
    if (_hinted || controller == null) return;
    _hinted = true;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(hintKey) ?? false) return;
    await prefs.setBool(hintKey, true);
    final l10n = WidgetSyncService.localizationsFor(controller.settings);
    await notify(l10n.appName, l10n.trayHint);
  }

  /// Sends the texts when they changed (after a sync, a language switch,
  /// every minute).
  static Future<void> update() async {
    final controller = _controller;
    if (controller == null) return;
    final l10n = WidgetSyncService.localizationsFor(controller.settings);
    await initializeDateFormatting(l10n.localeName);
    final texts = {
      'tooltip': tooltip(controller, l10n),
      'open': l10n.trayOpen,
      'sync': l10n.offlineSyncNow,
      'autostart': canAutostart ? l10n.trayAutostart : '',
      'quit': l10n.trayQuit,
    };
    if (mapEquals(texts, _sent)) return;
    _sent = texts;
    try {
      // False: no notification area yet (autostart right after sign-in).
      if (await channel.invokeMethod<bool>('update', texts) == false) _sent = null;
    } catch (_) {
      _sent = null; // Runner without a tray (tests): try again next time.
    }
  }

  /// "Schulpult", then the line the home screen widget shows.
  @visibleForTesting
  static String tooltip(AppController controller, AppLocalizations l10n) {
    if (controller.phase != AppPhase.ready || controller.activeProfile == null) return l10n.appName;
    final line = WidgetSyncService.buildPayload(WidgetSyncService.inputFrom(controller), l10n)['tt_subtitle'];
    return '${l10n.appName}\n$line';
  }
}
