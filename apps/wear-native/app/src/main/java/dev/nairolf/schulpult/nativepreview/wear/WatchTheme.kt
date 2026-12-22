package dev.nairolf.schulpult.nativepreview.wear

import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material.Colors
import androidx.wear.compose.material.LocalTextStyle
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Typography

internal val LocalLook = staticCompositionLocalOf { watchColors(Look.LINIE) }
internal val colors: SpColors @Composable @ReadOnlyComposable get() = LocalLook.current

private val overpass = FontFamily(Font(R.font.overpass_regular, FontWeight.Normal), Font(R.font.overpass_semibold, FontWeight.SemiBold), Font(R.font.overpass_extrabold, FontWeight.ExtraBold), Font(R.font.overpass_black, FontWeight.Black))
private val atkinson = FontFamily(Font(R.font.atkinson_regular, FontWeight.Normal), Font(R.font.atkinson_bold, FontWeight.Bold))
private val playpen = FontFamily(Font(R.font.playpen_bold, FontWeight.Bold))
private val archivo = FontFamily(Font(R.font.archivo_regular, FontWeight.Normal), Font(R.font.archivo_semibold, FontWeight.SemiBold), Font(R.font.archivo_extrabold, FontWeight.ExtraBold))
private val archivoWide = FontFamily(Font(R.font.archivo_wide_black, FontWeight.Black))
internal val Look.bodyFont: FontFamily get() = when (this) { Look.LINIE -> overpass; Look.HEFT -> atkinson; Look.BLOCK -> archivo }
internal val Look.titleFont: FontFamily get() = when (this) { Look.LINIE -> overpass; Look.HEFT -> playpen; Look.BLOCK -> archivoWide }
private val Look.titleWeight: FontWeight get() = if (this == Look.HEFT) FontWeight.Bold else FontWeight.Black

/** Schrift des Looks mit Ziffern gleicher Breite. */
internal val TabularStyle: TextStyle @Composable @ReadOnlyComposable get() = LocalTextStyle.current.copy(fontFeatureSettings = "tnum")

@Composable
internal fun WatchTheme(look: Look, content: @Composable () -> Unit) {
    val c = watchColors(look)
    MaterialTheme(
        colors = Colors(
            primary = c.accent, primaryVariant = c.accent, secondary = c.now, secondaryVariant = c.now, background = c.canvas,
            surface = c.surface, error = c.cancelled, onPrimary = c.onAccent, onSecondary = c.onNow, onBackground = c.text1,
            onSurface = c.text1, onSurfaceVariant = c.text2, onError = c.canvas,
        ),
        typography = Typography(defaultFontFamily = look.bodyFont),
    ) { CompositionLocalProvider(LocalLook provides c, content = content) }
}

/** Einzeilig und so groß wie möglich: verkleinert sich, statt abgeschnitten zu werden. */
@Composable
internal fun BigText(value: String, color: Color, max: Int, modifier: Modifier = Modifier) {
    val look = colors.look
    BasicText(
        value, modifier, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis,
        autoSize = TextAutoSize.StepBased(minFontSize = 14.sp, maxFontSize = max.sp),
        style = TextStyle(color = color, fontFamily = look.titleFont, fontWeight = look.titleWeight, textAlign = TextAlign.Center, lineHeight = 1.05.em),
    )
}
