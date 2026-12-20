package dev.nairolf.schulpult.nativepreview

import android.app.Activity
import android.content.Context
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat

/** Schulpult-Design wie lib/core/theme/app_theme.dart (Flutter). Kein Lila oder Violett. */
internal object Brand {
    val blue = Color(0xFF2563EB)
    val teal = Color(0xFF0D9488)
    val deepBlue = Color(0xFF1D4ED8)
    val gradient = Brush.linearGradient(listOf(blue, teal))
}

internal enum class ThemeMode { SYSTEM, LIGHT, DARK, AMOLED }

internal val accentKeys = listOf("blue", "teal", "green", "orange", "pink")
private val accentLight = mapOf("blue" to 0xFF2563EB, "teal" to 0xFF0D9488, "green" to 0xFF16A34A, "orange" to 0xFFEA580C, "pink" to 0xFFDB2777)
private val accentDark = mapOf("blue" to 0xFF60A5FA, "teal" to 0xFF2DD4BF, "green" to 0xFF4ADE80, "orange" to 0xFFFB923C, "pink" to 0xFFF472B6)
internal fun accentSwatch(key: String) = Color(accentLight[key] ?: accentLight.getValue("blue"))

/** Semantische Farben, 1:1 aus AppColors der Flutter-App. */
@Immutable
internal data class SpColors(
    val canvas: Color, val surface: Color, val nested: Color, val border: Color,
    val text1: Color, val text2: Color, val text3: Color,
    val accent: Color, val onAccent: Color,
    val cancelled: Color, val substitution: Color, val roomChange: Color, val exam: Color, val special: Color, val homework: Color,
    val success: Color, val dark: Boolean, val pastAlpha: Float = 0.45f,
)

internal fun spColors(dark: Boolean, amoled: Boolean, accentKey: String): SpColors {
    val accent = Color((if (dark) accentDark else accentLight)[accentKey] ?: accentLight.getValue("blue"))
    return if (!dark) SpColors(
        Color(0xFFF5F6FA), Color.White, Color(0xFFEEF0F6), Color(0xFFE3E6EE), Color(0xFF0F1222), Color(0xFF545B6E), Color(0xFF8A90A2),
        accent, Color.White, Color(0xFFDC2626), Color(0xFFEA580C), Color(0xFFD97706), Color(0xFFDB2777), Color(0xFFCA8A04), Color(0xFF0284C7), Color(0xFF16A34A), false,
    ) else SpColors(
        if (amoled) Color.Black else Color(0xFF0B0D14), if (amoled) Color(0xFF0A0B10) else Color(0xFF141722),
        if (amoled) Color(0xFF15171F) else Color(0xFF1C2030), if (amoled) Color(0xFF22252F) else Color(0xFF272C3D),
        Color(0xFFF2F3F8), Color(0xFFA2A8BA), Color(0xFF6E7488),
        accent, if (amoled) Color.Black else Color(0xFF0B0D14), Color(0xFFF87171), Color(0xFFFB923C), Color(0xFFFBBF24), Color(0xFFF472B6), Color(0xFFFACC15), Color(0xFF38BDF8), Color(0xFF4ADE80), true,
    )
}

internal val LocalSp = staticCompositionLocalOf { spColors(false, false, "blue") }
internal val sp: SpColors @Composable @ReadOnlyComposable get() = LocalSp.current

/** Gespeicherte Darstellung; Änderungen wirken sofort, weil der Zustand beobachtbar ist. */
internal object UiPrefs {
    var mode by mutableStateOf(ThemeMode.SYSTEM); private set
    var accent by mutableStateOf("blue"); private set
    private var loaded = false
    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val p = context.getSharedPreferences("native_settings", Context.MODE_PRIVATE)
        mode = ThemeMode.entries.firstOrNull { it.name == p.getString("themeMode", null) } ?: ThemeMode.SYSTEM
        accent = p.getString("accentColor", null)?.takeIf { it in accentKeys } ?: "blue"
    }
    fun setMode(context: Context, value: ThemeMode) { mode = value; context.getSharedPreferences("native_settings", Context.MODE_PRIVATE).edit().putString("themeMode", value.name).apply() }
    fun setAccent(context: Context, value: String) { accent = value; context.getSharedPreferences("native_settings", Context.MODE_PRIVATE).edit().putString("accentColor", value).apply() }
}

private val shapes = Shapes(
    extraSmall = RoundedCornerShape(8.dp), small = RoundedCornerShape(12.dp), medium = RoundedCornerShape(20.dp),
    large = RoundedCornerShape(24.dp), extraLarge = RoundedCornerShape(28.dp),
)

private fun typography(): Typography {
    val d = Typography()
    fun TextStyle.bold(size: Int, line: Int) = copy(fontWeight = FontWeight.Bold, fontSize = size.sp, lineHeight = line.sp, letterSpacing = (-0.3).sp)
    return d.copy(
        headlineLarge = d.headlineLarge.bold(32, 38), headlineMedium = d.headlineMedium.bold(28, 34), headlineSmall = d.headlineSmall.bold(24, 30),
        titleLarge = d.titleLarge.copy(fontWeight = FontWeight.Bold), titleMedium = d.titleMedium.copy(fontWeight = FontWeight.SemiBold),
        titleSmall = d.titleSmall.copy(fontWeight = FontWeight.SemiBold),
    )
}

@Composable
internal fun SchulpultTheme(content: @Composable () -> Unit) {
    val mode = UiPrefs.mode
    val dark = mode == ThemeMode.DARK || mode == ThemeMode.AMOLED || (mode == ThemeMode.SYSTEM && isSystemInDarkTheme())
    val c = remember(dark, mode, UiPrefs.accent) { spColors(dark, mode == ThemeMode.AMOLED, UiPrefs.accent) }
    val tint = c.accent.copy(alpha = if (dark) 0.22f else 0.14f)
    val base = if (dark) darkColorScheme() else lightColorScheme()
    val scheme = base.copy(
        primary = c.accent, onPrimary = c.onAccent, primaryContainer = tint, onPrimaryContainer = c.text1,
        secondary = Brand.teal, onSecondary = Color.White, secondaryContainer = c.nested, onSecondaryContainer = c.text1,
        tertiary = c.accent, onTertiary = c.onAccent, tertiaryContainer = tint, onTertiaryContainer = c.text1,
        background = c.canvas, onBackground = c.text1, surface = c.surface, onSurface = c.text1,
        surfaceVariant = c.nested, onSurfaceVariant = c.text2, surfaceTint = Color.Transparent,
        error = c.cancelled, onError = Color.White, errorContainer = c.cancelled.copy(alpha = 0.14f), onErrorContainer = c.cancelled,
        outline = c.text3, outlineVariant = c.border,
        surfaceContainerLowest = c.surface, surfaceContainerLow = c.surface, surfaceContainer = c.nested,
        surfaceContainerHigh = c.nested, surfaceContainerHighest = c.surface, surfaceBright = c.surface, surfaceDim = c.canvas,
        inverseSurface = c.text1, inverseOnSurface = c.canvas, inversePrimary = c.accent,
    )
    val view = LocalView.current
    if (!view.isInEditMode) SideEffect {
        val window = (view.context as? Activity)?.window ?: return@SideEffect
        val controller = WindowCompat.getInsetsController(window, view)
        controller.isAppearanceLightStatusBars = !dark
        controller.isAppearanceLightNavigationBars = !dark
        if (android.os.Build.VERSION.SDK_INT < 35) {
            @Suppress("DEPRECATION")
            window.statusBarColor = android.graphics.Color.TRANSPARENT
            @Suppress("DEPRECATION")
            window.navigationBarColor = android.graphics.Color.TRANSPARENT
        }
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.Q) {
            window.isNavigationBarContrastEnforced = false
        }
    }
    CompositionLocalProvider(LocalSp provides c) {
        MaterialTheme(colorScheme = scheme, shapes = shapes, typography = typography(), content = content)
    }
}

/** Fachfarbe: stabil aus dem Kürzel, nur kühle Töne, damit Fächer nie wie ein Status wirken (wie subjectTintFor). */
internal data class SubjectTint(val stripe: Color, val surface: Color, val text: Color)

private val subjectHues = listOf(
    longArrayOf(0xFF2563EB, 0xFF1E3A8A, 0xFF60A5FA, 0xFFBFDBFE), longArrayOf(0xFF0284C7, 0xFF0C4A6E, 0xFF38BDF8, 0xFFBAE6FD),
    longArrayOf(0xFF0891B2, 0xFF164E63, 0xFF22D3EE, 0xFFA5F3FC), longArrayOf(0xFF0D9488, 0xFF134E4A, 0xFF2DD4BF, 0xFF99F6E4),
    longArrayOf(0xFF059669, 0xFF064E3B, 0xFF34D399, 0xFFA7F3D0), longArrayOf(0xFF16A34A, 0xFF14532D, 0xFF4ADE80, 0xFFBBF7D0),
    longArrayOf(0xFF65A30D, 0xFF365314, 0xFFA3E635, 0xFFD9F99D), longArrayOf(0xFF475569, 0xFF1E293B, 0xFF94A3B8, 0xFFE2E8F0),
    longArrayOf(0xFF78716C, 0xFF292524, 0xFFA8A29E, 0xFFE7E5E4),
)

internal fun fnv1a(input: String): Long {
    var hash = 0x811C9DC5L
    for (ch in input) { hash = hash xor ch.code.toLong(); hash = (hash * 0x01000193L) and 0xFFFFFFFFL }
    return hash
}

internal fun subjectHueIndex(subject: String): Int {
    val key = subject.trim().uppercase()
    return if (key.isEmpty()) 7 else (fnv1a(key) % subjectHues.size).toInt()
}

internal fun subjectTint(subject: String, dark: Boolean): SubjectTint {
    val h = subjectHues[subjectHueIndex(subject)]
    val stripe = Color(if (dark) h[2] else h[0])
    return SubjectTint(stripe, stripe.copy(alpha = if (dark) 0.16f else 0.10f), Color(if (dark) h[3] else h[1]))
}
