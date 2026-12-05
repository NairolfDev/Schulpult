import 'package:material_ui/material_ui.dart';

/// Colors of the phone app's dark theme, on a black (OLED) background.
abstract final class WearColors {
  static const background = Color(0xFF000000);
  static const surface = Color(0xFF161A26);
  static const surfaceHigh = Color(0xFF222839);
  static const accent = Color(0xFFA5B4FC);
  static const brand = Color(0xFF4F46E5);
  static const textPrimary = Color(0xFFF2F3F8);
  static const textSecondary = Color(0xFFA2A8BA);
  static const textTertiary = Color(0xFF6E7488);
  static const cancelled = Color(0xFFF87171);
  static const changed = Color(0xFFFBBF24);
  static const exam = Color(0xFFF472B6);
  static const extra = Color(0xFFA78BFA);
  static const ok = Color(0xFF4ADE80);
  static const warning = Color(0xFFFB923C);
}

ThemeData wearTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: WearColors.brand,
        brightness: Brightness.dark,
      ).copyWith(
        primary: WearColors.accent,
        surface: WearColors.background,
        onSurface: WearColors.textPrimary,
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: WearColors.background,
    visualDensity: VisualDensity.compact,
  );
}
