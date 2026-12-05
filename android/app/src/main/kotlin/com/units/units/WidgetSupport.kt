package com.units.units

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Typeface
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StrikethroughSpan
import android.text.style.StyleSpan
import androidx.core.content.ContextCompat

/**
 * Shared helpers for the home screen widgets. The Dart side
 * (lib/core/services/widget_sync_service.dart) writes plain text plus a
 * `<key>_state` value per row/slot; this file maps those states to colors.
 */
object WidgetSupport {
    const val STATE_NORMAL = "normal"
    const val STATE_PAST = "past"
    const val STATE_CURRENT = "current"
    const val STATE_CANCELLED = "cancelled"
    const val STATE_CHANGED = "changed"
    const val STATE_EXAM = "exam"
    const val STATE_TODAY = "today"

    data class Palette(
        val primary: Int,
        val secondary: Int,
        val past: Int,
        val accent: Int,
        val danger: Int,
        val change: Int,
        val exam: Int,
    )

    fun palette(context: Context) = Palette(
        primary = ContextCompat.getColor(context, R.color.widget_text_primary),
        secondary = ContextCompat.getColor(context, R.color.widget_text_secondary),
        past = ContextCompat.getColor(context, R.color.widget_text_past),
        accent = ContextCompat.getColor(context, R.color.widget_accent),
        danger = ContextCompat.getColor(context, R.color.widget_danger),
        change = ContextCompat.getColor(context, R.color.widget_change),
        exam = ContextCompat.getColor(context, R.color.widget_exam),
    )

    fun textColor(state: String, palette: Palette): Int = when (state) {
        STATE_PAST -> palette.past
        STATE_CURRENT -> palette.accent
        STATE_CANCELLED -> palette.danger
        STATE_CHANGED -> palette.change
        STATE_EXAM -> palette.exam
        else -> palette.primary
    }

    /** Text with spans: bold for the running lesson, strike-through when cancelled. */
    fun styled(text: String, state: String): CharSequence {
        if (text.isEmpty()) return text
        return when (state) {
            STATE_CURRENT -> SpannableString(text).apply {
                setSpan(StyleSpan(Typeface.BOLD), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
            STATE_CANCELLED -> SpannableString(text).apply {
                setSpan(StrikethroughSpan(), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
            else -> text
        }
    }

    fun string(data: SharedPreferences, key: String): String =
        (data.all[key] as? String)?.takeIf { it.isNotBlank() } ?: ""

    /** home_widget stores Dart ints as Int or Long depending on their size. */
    fun int(data: SharedPreferences, key: String, fallback: Int): Int = when (val raw = data.all[key]) {
        is Int -> raw
        is Long -> raw.toInt()
        is String -> raw.toIntOrNull() ?: fallback
        else -> fallback
    }

    /** Current widget height in dp (portrait max height is the reliable one on phones). */
    fun heightDp(manager: AppWidgetManager, appWidgetId: Int, fallback: Int): Int {
        val options = manager.getAppWidgetOptions(appWidgetId) ?: return fallback
        val max = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        val min = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        return when {
            max > 0 -> max
            min > 0 -> min
            else -> fallback
        }
    }
}
