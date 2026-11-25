import 'package:material_ui/material_ui.dart';

/// Semantic color tokens exposed via `Theme.of(context).extension<AppColors>()`.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.canvas,
    required this.surface,
    required this.surfaceNested,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.accent,
    required this.signalChange,
    required this.signalDanger,
    required this.signalSuccess,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceNested;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color accent;
  final Color signalChange;
  final Color signalDanger;
  final Color signalSuccess;

  static const light = AppColors(
    canvas: Color(0xFFF6F7F9),
    surface: Color(0xFFFFFFFF),
    surfaceNested: Color(0xFFEEF1F5),
    border: Color(0xFFE2E6ED),
    textPrimary: Color(0xFF111318),
    textSecondary: Color(0xFF525866),
    accent: Color(0xFF1D4ED8),
    signalChange: Color(0xFFB45309),
    signalDanger: Color(0xFFB91C1C),
    signalSuccess: Color(0xFF15803D),
  );

  static const dark = AppColors(
    canvas: Color(0xFF0C0E12),
    surface: Color(0xFF151820),
    surfaceNested: Color(0xFF1E232E),
    border: Color(0xFF262C38),
    textPrimary: Color(0xFFF3F5F8),
    textSecondary: Color(0xFF9AA3B2),
    accent: Color(0xFF60A5FA),
    signalChange: Color(0xFFFBBF24),
    signalDanger: Color(0xFFF87171),
    signalSuccess: Color(0xFF4ADE80),
  );

  @override
  AppColors copyWith({
    Color? canvas,
    Color? surface,
    Color? surfaceNested,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? accent,
    Color? signalChange,
    Color? signalDanger,
    Color? signalSuccess,
  }) {
    return AppColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceNested: surfaceNested ?? this.surfaceNested,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      accent: accent ?? this.accent,
      signalChange: signalChange ?? this.signalChange,
      signalDanger: signalDanger ?? this.signalDanger,
      signalSuccess: signalSuccess ?? this.signalSuccess,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    return AppColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceNested: Color.lerp(surfaceNested, other.surfaceNested, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      signalChange: Color.lerp(signalChange, other.signalChange, t)!,
      signalDanger: Color.lerp(signalDanger, other.signalDanger, t)!,
      signalSuccess: Color.lerp(signalSuccess, other.signalSuccess, t)!,
    );
  }
}

/// Application light and dark [ThemeData] definitions.
class AppTheme {
  const AppTheme._();

  static ThemeData get light => _build(Brightness.light, AppColors.light);
  static ThemeData get dark => _build(Brightness.dark, AppColors.dark);

  static ThemeData _build(Brightness brightness, AppColors colors) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: colors.accent,
      onPrimary: isDark ? const Color(0xFF0B1324) : Colors.white,
      secondary: colors.textSecondary,
      onSecondary: colors.surface,
      error: colors.signalDanger,
      onError: isDark ? const Color(0xFF2B0B0B) : Colors.white,
      surface: colors.surface,
      onSurface: colors.textPrimary,
      surfaceContainerLowest: colors.surface,
      surfaceContainerLow: colors.canvas,
      surfaceContainer: colors.surfaceNested,
      surfaceContainerHigh: colors.surfaceNested,
      surfaceContainerHighest: colors.border,
      onSurfaceVariant: colors.textSecondary,
      outline: colors.border,
      outlineVariant: colors.border,
    );

    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.border, width: 1),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.canvas,
      dividerColor: colors.border,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.canvas,
        foregroundColor: colors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.border, width: 1),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: colors.accent.withValues(alpha: isDark ? 0.18 : 0.12),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? colors.accent : colors.textSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? colors.accent : colors.textSecondary,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.accent.withValues(alpha: isDark ? 0.18 : 0.12),
        selectedIconTheme: IconThemeData(color: colors.accent),
        unselectedIconTheme: IconThemeData(color: colors.textSecondary),
        selectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: colors.accent,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: colors.textSecondary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: baseBorder,
        enabledBorder: baseBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.signalDanger, width: 1),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.signalDanger, width: 1.5),
        ),
        hintStyle: TextStyle(color: colors.textSecondary),
        labelStyle: TextStyle(color: colors.textSecondary),
      ),
      extensions: [colors],
    );
  }
}

/// Convenience accessor for [AppColors] on [BuildContext].
extension AppColorsX on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}

/// Applies tabular numerals to [base] for aligned times and counts.
TextStyle tabularStyle(TextStyle base) {
  final features = List<FontFeature>.from(base.fontFeatures ?? const []);
  if (!features.contains(const FontFeature.tabularFigures())) {
    features.add(const FontFeature.tabularFigures());
  }
  return base.copyWith(fontFeatures: features);
}
