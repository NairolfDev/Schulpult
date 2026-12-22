package dev.nairolf.schulpult.nativepreview

import android.app.Activity
import android.content.Context
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat

internal enum class ThemeMode { SYSTEM, LIGHT, DARK, AMOLED }

internal val LocalSp = staticCompositionLocalOf { lookTokens(Look.LINIE, dark = false, amoled = false) }
internal val sp: SpColors @Composable @ReadOnlyComposable get() = LocalSp.current

internal val SpColors.cardShape: Shape get() = RoundedCornerShape(look.card.dp)
internal val SpColors.controlShape: Shape get() = RoundedCornerShape(look.control.dp)
internal val SpColors.tileShape: Shape get() = RoundedCornerShape(look.tile.dp)
/** Linker Seitenrand; im Heft beginnt der Inhalt rechts vom roten Rand des Papiers. */
internal val SpColors.sideStart: Dp get() = if (look == Look.HEFT) 42.dp else 16.dp
/** Seitenrand für ganze Screens. */
internal fun SpColors.page(top: Dp = 0.dp, bottom: Dp = 0.dp) = PaddingValues(start = sideStart, end = 16.dp, top = top, bottom = bottom)

/** Gespeicherte Darstellung; Änderungen wirken sofort, weil der Zustand beobachtbar ist. */
internal object UiPrefs {
    var mode by mutableStateOf(ThemeMode.SYSTEM); private set
    var look by mutableStateOf(Look.LINIE); private set
    /** Wurde der Look schon einmal gewählt oder die Auswahl geschlossen? Steuert, dass sie genau einmal von selbst kommt. */
    var lookChosen by mutableStateOf(false); private set
    private var loaded = false
    private fun prefs(context: Context) = context.getSharedPreferences("native_settings", Context.MODE_PRIVATE)
    fun load(context: Context) {
        if (loaded) return
        loaded = true
        val p = prefs(context)
        mode = savedMode(context)
        look = savedLook(context)
        lookChosen = p.getBoolean("lookChosen", false)
        subjectColors = SubjectColors.decode(p.getString("subjectColors", null))
    }
    /** Für Widgets und Uhr, die ohne laufende Oberfläche zeichnen. */
    fun savedLook(context: Context): Look = Look.of(prefs(context).getString("look", null))
    fun savedMode(context: Context): ThemeMode = ThemeMode.entries.firstOrNull { it.name == prefs(context).getString("themeMode", null) } ?: ThemeMode.SYSTEM
    fun setMode(context: Context, value: ThemeMode) { mode = value; prefs(context).edit().putString("themeMode", value.name).apply() }
    fun setLook(context: Context, value: Look) { look = value; prefs(context).edit().putString("look", value.key).apply() }
    /** Farben der Schule je Fach; leer, solange Schulpult die Farben wählt. Liegen gespeichert, weil auch Widgets sie brauchen. */
    var subjectColors by mutableStateOf(emptyMap<String, Int>()); private set
    fun subjectColor(subject: String): Int? = subjectColors[subject.trim().uppercase()]
    fun setSubjectColors(context: Context, value: Map<String, Int>) {
        if (value == subjectColors) return
        subjectColors = value
        prefs(context).edit().putString("subjectColors", SubjectColors.encode(value)).apply()
    }
    fun setLookChosen(context: Context) { lookChosen = true; prefs(context).edit().putBoolean("lookChosen", true).apply() }
}

private val overpass = FontFamily(Font(R.font.overpass_regular, FontWeight.Normal), Font(R.font.overpass_semibold, FontWeight.SemiBold), Font(R.font.overpass_extrabold, FontWeight.ExtraBold), Font(R.font.overpass_black, FontWeight.Black))
private val atkinson = FontFamily(Font(R.font.atkinson_regular, FontWeight.Normal), Font(R.font.atkinson_bold, FontWeight.Bold))
private val playpen = FontFamily(Font(R.font.playpen_bold, FontWeight.Bold))
private val archivo = FontFamily(Font(R.font.archivo_regular, FontWeight.Normal), Font(R.font.archivo_semibold, FontWeight.SemiBold), Font(R.font.archivo_extrabold, FontWeight.ExtraBold))
private val archivoWide = FontFamily(Font(R.font.archivo_wide_black, FontWeight.Black))

internal val Look.bodyFont: FontFamily get() = when (this) { Look.LINIE -> overpass; Look.HEFT -> atkinson; Look.BLOCK -> archivo }
internal val Look.titleFont: FontFamily get() = when (this) { Look.LINIE -> overpass; Look.HEFT -> playpen; Look.BLOCK -> archivoWide }
internal val Look.titleWeight: FontWeight get() = if (this == Look.HEFT) FontWeight.Bold else FontWeight.Black
internal val Look.strong: FontWeight get() = if (this == Look.HEFT) FontWeight.Bold else FontWeight.ExtraBold

/** Text mit Ziffern gleicher Breite; Titel 28 bis 32, Zwischentitel 18 bis 20, Text 15 bis 17, kleinste Schrift 13. */
private fun typography(look: Look): Typography {
    val d = Typography()
    fun TextStyle.title(size: Int, line: Int) = copy(fontFamily = look.titleFont, fontWeight = look.titleWeight, fontSize = size.sp, lineHeight = line.sp, letterSpacing = 0.sp)
    fun TextStyle.body(size: Int, line: Int, weight: FontWeight = FontWeight.Normal) =
        copy(fontFamily = look.bodyFont, fontWeight = weight, fontSize = size.sp, lineHeight = line.sp, letterSpacing = 0.sp, fontFeatureSettings = "tnum")
    // Der breite Titelschnitt braucht im selben Platz etwas weniger Größe.
    val wide = look == Look.BLOCK
    return Typography(
        displayLarge = d.displayLarge.title(56, 56), displayMedium = d.displayMedium.title(44, 46), displaySmall = d.displaySmall.title(36, 40),
        headlineLarge = d.headlineLarge.title(32, 38), headlineMedium = d.headlineMedium.title(if (wide) 28 else 30, 36), headlineSmall = d.headlineSmall.title(28, 34),
        titleLarge = if (look == Look.HEFT) d.titleLarge.title(20, 26) else d.titleLarge.body(20, 26, look.strong),
        titleMedium = d.titleMedium.body(18, 24, look.strong), titleSmall = d.titleSmall.body(16, 22, look.strong),
        bodyLarge = d.bodyLarge.body(16, 23), bodyMedium = d.bodyMedium.body(15, 21), bodySmall = d.bodySmall.body(14, 19),
        labelLarge = d.labelLarge.body(15, 20, FontWeight.SemiBold), labelMedium = d.labelMedium.body(13, 17, FontWeight.SemiBold), labelSmall = d.labelSmall.body(13, 17),
    )
}

/** Farbe der Symbole in Status- und Navigationsleiste passend zur Fläche dahinter, solange dieser Baustein sichtbar ist. */
@Composable
internal fun SystemBars(status: Color? = null, navigation: Color? = null) {
    val view = LocalView.current
    val c = sp
    if (view.isInEditMode) return
    DisposableEffect(view, status, navigation, c) {
        val controller = (view.context as? Activity)?.window?.let { WindowCompat.getInsetsController(it, view) }
        fun dark(symbolsOn: Color) = readableOn(symbolsOn) == Color.Black
        if (status != null) controller?.isAppearanceLightStatusBars = dark(status)
        if (navigation != null) controller?.isAppearanceLightNavigationBars = dark(navigation)
        onDispose {
            if (status != null) controller?.isAppearanceLightStatusBars = dark(c.header)
            if (navigation != null) controller?.isAppearanceLightNavigationBars = dark(c.canvas)
        }
    }
}

@Composable
internal fun SchulpultTheme(content: @Composable () -> Unit) {
    val mode = UiPrefs.mode
    val dark = mode == ThemeMode.DARK || mode == ThemeMode.AMOLED || (mode == ThemeMode.SYSTEM && isSystemInDarkTheme())
    val view = LocalView.current
    if (!view.isInEditMode) SideEffect {
        val window = (view.context as? Activity)?.window ?: return@SideEffect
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
    LookTheme(UiPrefs.look, dark, mode == ThemeMode.AMOLED) {
        SystemBars(sp.header, sp.canvas)
        content()
    }
}

/** Farben, Schrift und Formen eines Looks. Auch die Vorschauen der Auswahl zeichnen damit. */
@Composable
internal fun LookTheme(look: Look, dark: Boolean, amoled: Boolean, content: @Composable () -> Unit) {
    val c = remember(look, dark, amoled) { lookTokens(look, dark, amoled) }
    val tint = c.accent.copy(alpha = if (dark) 0.22f else 0.14f)
    val scheme = (if (dark) darkColorScheme() else lightColorScheme()).copy(
        primary = c.accent, onPrimary = c.onAccent, primaryContainer = tint, onPrimaryContainer = c.text1,
        secondary = c.accent, onSecondary = c.onAccent, secondaryContainer = c.nested, onSecondaryContainer = c.text1,
        tertiary = c.accent, onTertiary = c.onAccent, tertiaryContainer = tint, onTertiaryContainer = c.text1,
        background = c.canvas, onBackground = c.text1, surface = c.surface, onSurface = c.text1,
        surfaceVariant = c.nested, onSurfaceVariant = c.text2, surfaceTint = Color.Transparent,
        error = c.cancelled, onError = readableOn(c.cancelled), errorContainer = c.cancelled.copy(alpha = 0.14f), onErrorContainer = c.cancelled,
        outline = c.text2, outlineVariant = c.border,
        surfaceContainerLowest = c.surface, surfaceContainerLow = c.surface, surfaceContainer = c.nested,
        surfaceContainerHigh = c.nested, surfaceContainerHighest = c.surface, surfaceBright = c.surface, surfaceDim = c.canvas,
        inverseSurface = c.text1, inverseOnSurface = c.canvas, inversePrimary = c.accent,
    )
    val control = RoundedCornerShape(look.control.dp); val card = RoundedCornerShape(look.card.dp)
    val shapes = Shapes(extraSmall = control, small = control, medium = card, large = card, extraLarge = card)
    CompositionLocalProvider(LocalSp provides c) {
        MaterialTheme(colorScheme = scheme, shapes = shapes, typography = remember(look) { typography(look) }) {
            CompositionLocalProvider(LocalContentColor provides c.text1, content = content)
        }
    }
}

/** Alte kühle Fachtöne. Die Oberfläche nimmt subjectPair (Looks.kt); WeekLayoutTest hält diese Werte noch fest. */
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
