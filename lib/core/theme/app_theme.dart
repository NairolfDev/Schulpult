import 'package:material_ui/material_ui.dart';

/// Brand colors of the Schulpult logo (indigo → violet).
abstract final class BrandColors {
  static const indigo = Color(0xFF4F46E5);
  static const violet = Color(0xFF7C3AED);
  static const deepIndigo = Color(0xFF4338CA);

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [indigo, violet],
  );
}

/// Selectable accent colors (`UserSettings.accentColor`).
abstract final class AccentPalette {
  static const _light = <String, Color>{
    'indigo': Color(0xFF4F46E5),
    'blue': Color(0xFF2563EB),
    'teal': Color(0xFF0D9488),
    'green': Color(0xFF16A34A),
    'orange': Color(0xFFEA580C),
    'pink': Color(0xFFDB2777),
  };
  static const _dark = <String, Color>{
    'indigo': Color(0xFF818CF8),
    'blue': Color(0xFF60A5FA),
    'teal': Color(0xFF2DD4BF),
    'green': Color(0xFF4ADE80),
    'orange': Color(0xFFFB923C),
    'pink': Color(0xFFF472B6),
  };

  static Color of(String key, Brightness brightness) {
    final map = brightness == Brightness.dark ? _dark : _light;
    return map[key] ?? map['indigo']!;
  }

  /// Swatch shown in the settings picker.
  static Color swatch(String key) => _light[key] ?? _light['indigo']!;

  /// Accent for a free hue (0–359), tuned per brightness for contrast.
  static Color fromHue(num hue, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return HSLColor.fromAHSL(1, hue.toDouble() % 360, dark ? 0.86 : 0.72, dark ? 0.72 : 0.47).toColor();
  }

  /// Brings any system color (wallpaper or desktop accent) into the same
  /// lightness band as the built-in accents, so text on it stays readable.
  static Color adapt(Color color, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final hsl = HSLColor.fromColor(color);
    // Nearly gray system colors stay calm instead of being blown up.
    final saturation = hsl.saturation < 0.12 ? hsl.saturation : hsl.saturation.clamp(0.45, 0.9);
    return hsl.withSaturation(saturation).withLightness(dark ? 0.72 : 0.45).toColor();
  }

  /// Resolves the accent of [key]: `system` uses [system] when available
  /// (falls back to indigo), `custom` uses [hue].
  static Color resolve(String key, Brightness brightness, {Color? system, int hue = 265}) {
    switch (key) {
      case 'system':
        return system == null ? of('indigo', brightness) : adapt(system, brightness);
      case 'custom':
        return fromHue(hue, brightness);
    }
    return of(key, brightness);
  }
}

/// Semantic color tokens exposed via `Theme.of(context).extension<AppColors>()`.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.canvas,
    required this.surface,
    required this.surfaceNested,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.onAccent,
    required this.signalChange,
    required this.signalDanger,
    required this.signalSuccess,
    required this.statusCancelled,
    required this.statusSubstitution,
    required this.statusRoomChange,
    required this.statusExam,
    required this.statusSpecial,
    required this.statusHomework,
    required this.pastOpacity,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceNested;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accent;
  final Color onAccent;

  /// Generic "changed" signal (amber).
  final Color signalChange;
  final Color signalDanger;
  final Color signalSuccess;

  final Color statusCancelled;
  final Color statusSubstitution;
  final Color statusRoomChange;
  final Color statusExam;
  final Color statusSpecial;
  final Color statusHomework;

  /// Opacity of lessons/days that are already over.
  final double pastOpacity;

  bool get isDark => canvas.computeLuminance() < 0.2;

  static AppColors light(Color accent) => AppColors(
        canvas: const Color(0xFFF5F6FA),
        surface: const Color(0xFFFFFFFF),
        surfaceNested: const Color(0xFFEEF0F6),
        border: const Color(0xFFE3E6EE),
        textPrimary: const Color(0xFF0F1222),
        textSecondary: const Color(0xFF545B6E),
        textTertiary: const Color(0xFF8A90A2),
        accent: accent,
        onAccent: Colors.white,
        signalChange: const Color(0xFFD97706),
        signalDanger: const Color(0xFFDC2626),
        signalSuccess: const Color(0xFF16A34A),
        statusCancelled: const Color(0xFFDC2626),
        statusSubstitution: const Color(0xFFEA580C),
        statusRoomChange: const Color(0xFFD97706),
        statusExam: const Color(0xFFDB2777),
        statusSpecial: const Color(0xFF7C3AED),
        statusHomework: const Color(0xFF0284C7),
        pastOpacity: 0.45,
      );

  /// Dark tokens; [amoled] turns the canvas pure black and the surfaces
  /// nearly black, separated by their borders.
  static AppColors dark(Color accent, {bool amoled = false}) => AppColors(
        canvas: amoled ? const Color(0xFF000000) : const Color(0xFF0B0D14),
        surface: amoled ? const Color(0xFF0A0B10) : const Color(0xFF141722),
        surfaceNested: amoled ? const Color(0xFF15171F) : const Color(0xFF1C2030),
        border: amoled ? const Color(0xFF22252F) : const Color(0xFF272C3D),
        textPrimary: const Color(0xFFF2F3F8),
        textSecondary: const Color(0xFFA2A8BA),
        textTertiary: const Color(0xFF6E7488),
        accent: accent,
        onAccent: amoled ? const Color(0xFF000000) : const Color(0xFF0B0D14),
        signalChange: const Color(0xFFFBBF24),
        signalDanger: const Color(0xFFF87171),
        signalSuccess: const Color(0xFF4ADE80),
        statusCancelled: const Color(0xFFF87171),
        statusSubstitution: const Color(0xFFFB923C),
        statusRoomChange: const Color(0xFFFBBF24),
        statusExam: const Color(0xFFF472B6),
        statusSpecial: const Color(0xFFA78BFA),
        statusHomework: const Color(0xFF38BDF8),
        pastOpacity: 0.42,
      );

  @override
  AppColors copyWith({Color? accent}) => AppColors(
        canvas: canvas,
        surface: surface,
        surfaceNested: surfaceNested,
        border: border,
        textPrimary: textPrimary,
        textSecondary: textSecondary,
        textTertiary: textTertiary,
        accent: accent ?? this.accent,
        onAccent: onAccent,
        signalChange: signalChange,
        signalDanger: signalDanger,
        signalSuccess: signalSuccess,
        statusCancelled: statusCancelled,
        statusSubstitution: statusSubstitution,
        statusRoomChange: statusRoomChange,
        statusExam: statusExam,
        statusSpecial: statusSpecial,
        statusHomework: statusHomework,
        pastOpacity: pastOpacity,
      );

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      canvas: l(canvas, other.canvas),
      surface: l(surface, other.surface),
      surfaceNested: l(surfaceNested, other.surfaceNested),
      border: l(border, other.border),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textTertiary: l(textTertiary, other.textTertiary),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      signalChange: l(signalChange, other.signalChange),
      signalDanger: l(signalDanger, other.signalDanger),
      signalSuccess: l(signalSuccess, other.signalSuccess),
      statusCancelled: l(statusCancelled, other.statusCancelled),
      statusSubstitution: l(statusSubstitution, other.statusSubstitution),
      statusRoomChange: l(statusRoomChange, other.statusRoomChange),
      statusExam: l(statusExam, other.statusExam),
      statusSpecial: l(statusSpecial, other.statusSpecial),
      statusHomework: l(statusHomework, other.statusHomework),
      pastOpacity: pastOpacity + (other.pastOpacity - pastOpacity) * t,
    );
  }
}

/// Subject color tokens for timetable blocks.
class SubjectTint {
  const SubjectTint({
    required this.stripe,
    required this.surface,
    required this.text,
  });

  final Color stripe;
  final Color surface;
  final Color text;
}

/// Cool hues only, so subjects never look like a status (red/orange/amber/pink).
const List<(Color, Color, Color, Color)> _subjectHues = [
  // light stripe, light text, dark stripe, dark text
  (Color(0xFF2563EB), Color(0xFF1E3A8A), Color(0xFF60A5FA), Color(0xFFBFDBFE)), // Blue
  (Color(0xFF4F46E5), Color(0xFF312E81), Color(0xFF818CF8), Color(0xFFC7D2FE)), // Indigo
  (Color(0xFF0284C7), Color(0xFF0C4A6E), Color(0xFF38BDF8), Color(0xFFBAE6FD)), // Sky
  (Color(0xFF0891B2), Color(0xFF164E63), Color(0xFF22D3EE), Color(0xFFA5F3FC)), // Cyan
  (Color(0xFF0D9488), Color(0xFF134E4A), Color(0xFF2DD4BF), Color(0xFF99F6E4)), // Teal
  (Color(0xFF059669), Color(0xFF064E3B), Color(0xFF34D399), Color(0xFFA7F3D0)), // Emerald
  (Color(0xFF16A34A), Color(0xFF14532D), Color(0xFF4ADE80), Color(0xFFBBF7D0)), // Green
  (Color(0xFF65A30D), Color(0xFF365314), Color(0xFFA3E635), Color(0xFFD9F99D)), // Lime
  (Color(0xFF475569), Color(0xFF1E293B), Color(0xFF94A3B8), Color(0xFFE2E8F0)), // Slate
  (Color(0xFF78716C), Color(0xFF292524), Color(0xFFA8A29E), Color(0xFFE7E5E4)), // Stone
];

int _fnv1a(String input) {
  var hash = 0x811C9DC5;
  for (final codeUnit in input.codeUnits) {
    hash ^= codeUnit;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

SubjectTint _tintFromStripe(Color stripe, Color text, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return SubjectTint(
    stripe: stripe,
    surface: stripe.withValues(alpha: dark ? 0.16 : 0.10),
    text: text,
  );
}

/// Deterministic subject tint. When [webUntisBackColor] (hex `RRGGBB`) is
/// given, that color is used instead of the Schulpult palette.
SubjectTint subjectTintFor(
  String subjectKey,
  Brightness brightness, {
  String? webUntisBackColor,
}) {
  final dark = brightness == Brightness.dark;
  final custom = parseHexColor(webUntisBackColor);
  if (custom != null) {
    final hsl = HSLColor.fromColor(custom);
    final stripe = hsl
        .withSaturation((hsl.saturation * 0.9).clamp(0.35, 0.85))
        .withLightness(dark ? 0.66 : 0.45)
        .toColor();
    final text = hsl
        .withSaturation((hsl.saturation * 0.8).clamp(0.3, 0.8))
        .withLightness(dark ? 0.86 : 0.24)
        .toColor();
    return _tintFromStripe(stripe, text, brightness);
  }
  final normalized = subjectKey.trim().toUpperCase();
  final hue = normalized.isEmpty
      ? _subjectHues[8]
      : _subjectHues[_fnv1a(normalized) % _subjectHues.length];
  return dark
      ? _tintFromStripe(hue.$3, hue.$4, brightness)
      : _tintFromStripe(hue.$1, hue.$2, brightness);
}

/// Parses `RRGGBB` / `#RRGGBB`; returns `null` for anything else.
Color? parseHexColor(String? raw) {
  if (raw == null) return null;
  final hex = raw.trim().replaceFirst('#', '');
  if (hex.length != 6) return null;
  final value = int.tryParse(hex, radix: 16);
  if (value == null) return null;
  return Color(0xFF000000 | value);
}

/// Application light and dark [ThemeData] definitions.
class AppTheme {
  const AppTheme._();

  static ThemeData get light => build(Brightness.light);
  static ThemeData get dark => build(Brightness.dark);

  static const radiusSmall = 10.0;
  static const radius = 14.0;
  static const radiusLarge = 20.0;

  /// [systemAccent] is the wallpaper/desktop color used for the `system`
  /// accent, [hue] the one for `custom`; [amoled] only affects dark mode.
  static ThemeData build(
    Brightness brightness, {
    String accent = 'indigo',
    bool compact = false,
    Color? systemAccent,
    int hue = 265,
    bool amoled = false,
    bool reduceMotion = false,
  }) {
    final isDark = brightness == Brightness.dark;
    final accentColor = AccentPalette.resolve(accent, brightness, system: systemAccent, hue: hue);
    final colors = isDark
        ? AppColors.dark(accentColor, amoled: amoled)
        : AppColors.light(accentColor);

    final colorScheme = ColorScheme.fromSeed(
      seedColor: accentColor,
      brightness: brightness,
    ).copyWith(
      primary: colors.accent,
      onPrimary: colors.onAccent,
      error: colors.signalDanger,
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
      borderRadius: BorderRadius.circular(radiusSmall + 2),
      borderSide: BorderSide(color: colors.border, width: 1),
    );
    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radiusSmall + 2),
    );
    const buttonText = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.1,
    );

    TextStyle t(double size, FontWeight weight, double spacing, Color color,
            [double? height]) =>
        TextStyle(
          fontSize: size,
          fontWeight: weight,
          letterSpacing: spacing,
          color: color,
          height: height,
        );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      visualDensity:
          compact ? VisualDensity.compact : VisualDensity.standard,
      scaffoldBackgroundColor: colors.canvas,
      dividerColor: colors.border,
      dividerTheme: DividerThemeData(color: colors.border, thickness: 1, space: 1),
      splashFactory: InkSparkle.splashFactory,
      textTheme: TextTheme(
        displaySmall: t(34, FontWeight.w800, -1.0, colors.textPrimary, 1.1),
        headlineLarge: t(30, FontWeight.w800, -0.8, colors.textPrimary, 1.15),
        headlineMedium: t(24, FontWeight.w700, -0.5, colors.textPrimary, 1.2),
        headlineSmall: t(20, FontWeight.w700, -0.4, colors.textPrimary, 1.25),
        titleLarge: t(18, FontWeight.w700, -0.3, colors.textPrimary),
        titleMedium: t(15, FontWeight.w600, -0.2, colors.textPrimary),
        titleSmall: t(13, FontWeight.w600, -0.1, colors.textPrimary),
        bodyLarge: t(16, FontWeight.w400, 0, colors.textPrimary, 1.4),
        bodyMedium: t(14, FontWeight.w400, 0, colors.textPrimary, 1.4),
        bodySmall: t(12, FontWeight.w400, 0, colors.textSecondary, 1.35),
        labelLarge: t(14, FontWeight.w600, -0.1, colors.textPrimary),
        labelMedium: t(12, FontWeight.w600, 0, colors.textSecondary),
        labelSmall: t(11, FontWeight.w600, 0.2, colors.textSecondary),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.canvas,
        foregroundColor: colors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: t(20, FontWeight.w700, -0.4, colors.textPrimary),
      ),
      cardTheme: CardThemeData(
        color: colors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLarge),
          side: BorderSide(color: colors.border, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          foregroundColor: colors.textPrimary,
          side: BorderSide(color: colors.border, width: 1),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: colors.textSecondary),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
          shape: WidgetStatePropertyAll(buttonShape),
          side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return colors.accent.withValues(alpha: isDark ? 0.20 : 0.12);
            }
            return colors.surface;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return colors.accent;
            return colors.textSecondary;
          }),
          textStyle: const WidgetStatePropertyAll(
            TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceNested,
        selectedColor: colors.accent.withValues(alpha: isDark ? 0.22 : 0.14),
        side: BorderSide(color: colors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: colors.textPrimary,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? colors.onAccent : null),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected) ? colors.accent : null),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.textSecondary,
        textColor: colors.textPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: colors.border,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusLarge + 4)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLarge + 4),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: colors.border),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFFE5E7EB) : const Color(0xFF1F2333),
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: TextStyle(
          fontSize: 12,
          color: isDark ? const Color(0xFF111318) : Colors.white,
        ),
        waitDuration: const Duration(milliseconds: 400),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.accent,
        linearTrackColor: colors.surfaceNested,
        circularTrackColor: colors.surfaceNested,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        height: 68,
        indicatorColor: colors.accent.withValues(alpha: isDark ? 0.22 : 0.14),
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
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? colors.accent : colors.textSecondary,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.accent.withValues(alpha: isDark ? 0.22 : 0.14),
        selectedIconTheme: IconThemeData(color: colors.accent),
        unselectedIconTheme: IconThemeData(color: colors.textSecondary),
        selectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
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
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: baseBorder,
        enabledBorder: baseBorder,
        focusedBorder: baseBorder.copyWith(
          borderSide: BorderSide(color: colors.accent, width: 1.6),
        ),
        errorBorder: baseBorder.copyWith(
          borderSide: BorderSide(color: colors.signalDanger),
        ),
        focusedErrorBorder: baseBorder.copyWith(
          borderSide: BorderSide(color: colors.signalDanger, width: 1.6),
        ),
        hintStyle: TextStyle(color: colors.textTertiary),
        labelStyle: TextStyle(color: colors.textSecondary),
      ),
      pageTransitionsTheme: reduceMotion
          ? const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: _InstantPageTransitionsBuilder(),
                TargetPlatform.fuchsia: _InstantPageTransitionsBuilder(),
                TargetPlatform.linux: _InstantPageTransitionsBuilder(),
                TargetPlatform.windows: _InstantPageTransitionsBuilder(),
                TargetPlatform.iOS: _InstantPageTransitionsBuilder(),
                TargetPlatform.macOS: _InstantPageTransitionsBuilder(),
              },
            )
          : const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
          TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      extensions: [colors],
    );
  }
}

/// Page transition without movement, for "reduce motion".
class _InstantPageTransitionsBuilder extends PageTransitionsBuilder {
  const _InstantPageTransitionsBuilder();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      child;
}

/// Whether decorative animations should be skipped. The app folds its own
/// "reduce motion" switch into [MediaQueryData.disableAnimations], so this
/// covers both the system setting and the in-app one.
extension ReduceMotionX on BuildContext {
  bool get reduceMotion => MediaQuery.maybeDisableAnimationsOf(this) ?? false;

  /// [duration], or zero when motion is reduced.
  Duration motion(Duration duration) => reduceMotion ? Duration.zero : duration;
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

/// Sizes that grow with the system text size (up to [max] times), so boxes
/// around text do not clip at 200 % font scale.
extension ScaledSizeX on BuildContext {
  double scaled(double base, {double max = 2.0}) =>
      MediaQuery.textScalerOf(this).scale(base).clamp(base, base * max);

  /// System font size of 130 % and more: rows should stack trailing badges
  /// below their text instead of squeezing it.
  bool get largeText => MediaQuery.textScalerOf(this).scale(10) >= 13;
}

/// Window size classes (Material 3).
enum WindowSize { compact, medium, expanded }

extension WindowSizeX on BuildContext {
  WindowSize get windowSize {
    final width = MediaQuery.sizeOf(this).width;
    if (width < 600) return WindowSize.compact;
    if (width < 1024) return WindowSize.medium;
    return WindowSize.expanded;
  }
}
