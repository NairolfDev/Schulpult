import 'package:dynamic_color/dynamic_color.dart' show DynamicColorPlugin;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// The operating system's accent: the wallpaper color on Android 12+
/// (Material You) or the desktop accent on macOS, Windows and Linux.
///
/// `null` where the platform has none (older Android, iOS, web); the
/// `system` accent then falls back to indigo.
abstract final class SystemAccent {
  static final ValueNotifier<Color?> color = ValueNotifier<Color?>(null);

  /// Whether this platform can report an accent at all.
  static bool get isSupported =>
      !kIsWeb &&
      const {
        TargetPlatform.android,
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      }.contains(defaultTargetPlatform);

  /// Reads the accent again (called at start and when the app returns to the
  /// foreground, since the wallpaper may have changed meanwhile).
  static Future<Color?> refresh() async {
    if (!isSupported) return null;
    try {
      Color? next;
      if (defaultTargetPlatform == TargetPlatform.android) {
        final palette = await DynamicColorPlugin.getCorePalette();
        if (palette != null) next = Color(palette.primary.get(40));
      } else {
        next = await DynamicColorPlugin.getAccentColor();
      }
      if (next != null) color.value = next;
      return next;
    } catch (_) {
      // Missing plugin (tests) or a platform error: keep the fallback.
      return null;
    }
  }
}
