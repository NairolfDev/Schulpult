import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, Platform;
import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/foundation.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

/// Desktop window: a minimum size, and size and position remembered between
/// starts (Windows, macOS, Linux).
class DesktopWindow with WindowListener {
  DesktopWindow._();

  static final _instance = DesktopWindow._();

  /// Small enough for a narrow side-by-side window, large enough that the
  /// phone layout still fits.
  static const minimumSize = Size(360, 560);

  static const storageKey = 'window_bounds';

  /// How much of a saved window must lie on a display to put it back there.
  static const _minVisible = Size(120, 60);

  static bool get isSupported =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  /// Installed with the Windows setup (its uninstaller next to the exe),
  /// not unpacked from the ZIP: may start with Windows and update itself.
  /// Tests set it.
  static bool installedBySetup = !kIsWeb &&
      Platform.isWindows &&
      File('${File(Platform.resolvedExecutable).parent.path}\\unins000.exe').existsSync();

  Timer? _saveTimer;

  /// False after a start with `--hidden` (autostart) and while the window
  /// sits in the tray (Windows); true once it is shown again.
  static final visible = ValueNotifier<bool>(true);

  static bool _maximizeOnShow = false;

  static Future<void> initialize({bool hidden = false}) async {
    if (!isSupported) return;
    visible.value = !hidden;
    try {
      await windowManager.ensureInitialized();
      await windowManager.setMinimumSize(minimumSize);
      final prefs = await SharedPreferences.getInstance();
      final saved = decode(prefs.getString(storageKey));
      // Maximizing shows the window: a hidden one does it once shown.
      _maximizeOnShow = hidden && (saved?.maximized ?? false);
      if (saved != null) {
        final displays = [
          for (final d in await screenRetriever.getAllDisplays())
            (d.visiblePosition ?? Offset.zero) & (d.visibleSize ?? d.size),
        ];
        final bounds = restore(saved.bounds, displays);
        if (bounds != null) await windowManager.setBounds(bounds);
        if (saved.maximized && !hidden) await windowManager.maximize();
      }
      windowManager.addListener(_instance);
    } catch (e) {
      // A missing plugin (tests, unusual desktops) only loses the extras.
      debugPrint('Window setup: $e');
    }
  }

  /// The window appeared, however it was opened (the Windows runner reports
  /// the tray, a second start and [show] alike).
  static Future<void> onShown() async {
    visible.value = true;
    if (!_maximizeOnShow) return;
    _maximizeOnShow = false;
    try {
      await windowManager.maximize();
    } catch (e) {
      debugPrint('Window maximize: $e');
    }
  }

  /// Brings the window to the front, also out of the tray (a notification
  /// was clicked).
  static Future<void> show() async {
    if (!isSupported) return;
    try {
      await windowManager.show();
      await windowManager.focus();
    } catch (e) {
      debugPrint('Window show: $e');
    }
  }

  /// [saved] grown to the minimum size, or null when no display shows
  /// enough of it (a monitor was unplugged): then the system default wins.
  @visibleForTesting
  static Rect? restore(Rect saved, List<Rect> displays) {
    final width = saved.width < minimumSize.width ? minimumSize.width : saved.width;
    final height = saved.height < minimumSize.height ? minimumSize.height : saved.height;
    final bounds = saved.topLeft & Size(width, height);
    for (final display in displays) {
      final visible = bounds.intersect(display);
      if (visible.width >= _minVisible.width && visible.height >= _minVisible.height) {
        return bounds;
      }
    }
    return null;
  }

  @visibleForTesting
  static String encode(Rect bounds, {bool maximized = false}) => jsonEncode({
        'x': bounds.left,
        'y': bounds.top,
        'w': bounds.width,
        'h': bounds.height,
        if (maximized) 'max': true,
      });

  @visibleForTesting
  static ({Rect bounds, bool maximized})? decode(String? text) {
    if (text == null || text.isEmpty) return null;
    try {
      final json = jsonDecode(text);
      if (json is! Map) return null;
      double? value(String key) => (json[key] as num?)?.toDouble();
      final x = value('x'), y = value('y'), w = value('w'), h = value('h');
      if (x == null || y == null || w == null || h == null || w <= 0 || h <= 0) return null;
      return (bounds: Rect.fromLTWH(x, y, w, h), maximized: json['max'] == true);
    } on FormatException {
      return null;
    }
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), () => unawaited(_save()));
  }

  Future<void> _save() async {
    try {
      final maximized = await windowManager.isMaximized();
      if (await windowManager.isFullScreen()) return;
      final prefs = await SharedPreferences.getInstance();
      final previous = decode(prefs.getString(storageKey));
      // While maximized keep the normal bounds, so un-maximizing after the
      // next start returns to them.
      final bounds = maximized && previous != null
          ? previous.bounds
          : await windowManager.getBounds();
      await prefs.setString(storageKey, encode(bounds, maximized: maximized));
    } catch (e) {
      debugPrint('Window save: $e');
    }
  }

  // Linux only reports the ongoing events, macOS and Windows also the
  // final ones; saving is debounced either way.
  @override
  void onWindowResize() => _scheduleSave();

  @override
  void onWindowResized() => _scheduleSave();

  @override
  void onWindowMove() => _scheduleSave();

  @override
  void onWindowMoved() => _scheduleSave();

  @override
  void onWindowMaximize() => _scheduleSave();

  @override
  void onWindowUnmaximize() => _scheduleSave();
}
