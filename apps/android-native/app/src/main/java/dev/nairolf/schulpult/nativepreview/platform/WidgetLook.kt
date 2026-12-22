package dev.nairolf.schulpult.nativepreview.platform

import android.content.Context
import android.content.res.Configuration
import android.os.Build
import android.widget.RemoteViews
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import dev.nairolf.schulpult.nativepreview.Look
import dev.nairolf.schulpult.nativepreview.R
import dev.nairolf.schulpult.nativepreview.SpColors
import dev.nairolf.schulpult.nativepreview.ThemeMode
import dev.nairolf.schulpult.nativepreview.UiPrefs
import dev.nairolf.schulpult.nativepreview.darker
import dev.nairolf.schulpult.nativepreview.lookTokens
import dev.nairolf.schulpult.nativepreview.subjectPair

/** Farben der Widgets im gewählten Look. Ab Android 12 trägt ein Widget helle und dunkle Farbe zugleich, davor gilt der Stand beim Zeichnen. */
internal class WidgetLook(private val context: Context) {
    init { UiPrefs.load(context) }
    val look = UiPrefs.savedLook(context)
    private val mode = UiPrefs.savedMode(context)
    private val day = lookTokens(look, mode == ThemeMode.DARK || mode == ThemeMode.AMOLED, mode == ThemeMode.AMOLED)
    private val night = lookTokens(look, mode != ThemeMode.LIGHT, mode == ThemeMode.AMOLED)

    private fun RemoteViews.color(id: Int, method: String, pick: (SpColors) -> Color) {
        if (Build.VERSION.SDK_INT >= 31) setColorInt(id, method, pick(day).toArgb(), pick(night).toArgb())
        else {
            val dark = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
            setInt(id, method, pick(if (dark) night else day).toArgb())
        }
    }
    fun fill(view: RemoteViews, id: Int, pick: (SpColors) -> Color) = view.color(id, "setBackgroundColor", pick)
    fun text(view: RemoteViews, vararg ids: Int, pick: (SpColors) -> Color) = ids.forEach { view.color(it, "setTextColor", pick) }

    /** Fläche der gezeigten Stunde: im Linienplan die Rolle `now`, sonst die Fachfarbe. */
    fun lesson(c: SpColors, subject: String?): Pair<Color, Color> =
        if (look == Look.LINIE || subject == null) c.now to c.onNow else subjectPair(look, c.dark, subject, UiPrefs.subjectColor(subject))

    /** Oberer Teil mit der gezeigten Stunde; das Heft bekommt links seinen dunkleren Rücken. */
    fun paintLesson(view: RemoteViews, area: Int, spine: Int, subject: String?, vararg texts: Int) {
        fill(view, area) { lesson(it, subject).first }
        fill(view, spine) { c -> lesson(c, subject).first.let { if (look == Look.HEFT) darker(it, 0.24f) else it } }
        text(view, *texts) { lesson(it, subject).second }
    }

    /** Listen-Widgets: Kopfstreifen in `header`, Grund in `canvas`. */
    fun paintList(view: RemoteViews, root: Int, title: Int, vararg small: Int) {
        fill(view, root) { it.canvas }
        fill(view, title) { it.header }
        text(view, title) { it.onHeader }
        text(view, *small) { it.text2 }
    }
    fun paintRow(view: RemoteViews) = text(view, R.id.widget_row) { it.text1 }
}
