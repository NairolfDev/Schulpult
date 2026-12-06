package com.units.units

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.service.quicksettings.TileService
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
 *
 * Rows also carry their start/end (epoch seconds) and their own kind, so the
 * widgets work out past/current/next themselves whenever they are drawn and
 * schedule a redraw at the next lesson boundary: no stale "current" lesson
 * until the app syncs again.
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

    /** One lesson row of the day widget (`tt_row_N_*`). */
    data class LiveRow(
        val text: String,
        val subject: String,
        val room: String,
        val time: String,
        val start: Long,
        val end: Long,
        val kind: String,
        val syncedState: String,
    ) {
        val cancelled get() = kind == STATE_CANCELLED
        fun isRunning(now: Long) = start > 0 && now in start until end
    }

    fun long(data: SharedPreferences, key: String): Long = when (val raw = data.all[key]) {
        is Long -> raw
        is Int -> raw.toLong()
        is String -> raw.toLongOrNull() ?: 0L
        else -> 0L
    }

    fun nowSeconds(): Long = System.currentTimeMillis() / 1000

    fun dayRows(data: SharedPreferences, count: Int = 8): List<LiveRow> = (1..count).mapNotNull { i ->
        val text = string(data, "tt_row_$i")
        if (text.isEmpty()) {
            null
        } else {
            LiveRow(
                text = text,
                subject = string(data, "tt_row_${i}_subject").ifEmpty { text },
                room = string(data, "tt_row_${i}_room"),
                time = string(data, "tt_row_${i}_time"),
                start = long(data, "tt_row_${i}_start"),
                end = long(data, "tt_row_${i}_end"),
                kind = string(data, "tt_row_${i}_kind").ifEmpty { STATE_NORMAL },
                syncedState = string(data, "tt_row_${i}_state").ifEmpty { STATE_NORMAL },
            )
        }
    }

    /**
     * State of a lesson right now. Falls back to the state computed at sync
     * time for data written by an older app version (no epochs).
     */
    fun liveState(start: Long, end: Long, kind: String, fallback: String, now: Long, dimPast: Boolean): String {
        if (start <= 0L || end <= 0L) return fallback
        if (kind == STATE_CANCELLED) return if (dimPast && end <= now) STATE_PAST else STATE_CANCELLED
        if (now in start until end) return STATE_CURRENT
        if (end <= now && dimPast) return STATE_PAST
        return kind
    }

    fun dimPast(data: SharedPreferences) = string(data, "tt_dim_past") != "0"

    private fun minutesUntil(target: Long, now: Long) = ((target - now + 59) / 60).coerceAtLeast(0)

    private fun fill(template: String, subject: String, minutes: Long) =
        template.replace("\u0001", subject).replace("4242", minutes.toString())

    /** The running lesson (not cancelled), if any. */
    fun current(rows: List<LiveRow>, now: Long) = rows.firstOrNull { !it.cancelled && it.isRunning(now) }

    /** The next lesson that has not started yet (not cancelled). */
    fun next(rows: List<LiveRow>, now: Long) = rows.firstOrNull { !it.cancelled && it.start > now }

    /** Whether the rows are from an earlier day than today (no sync since). */
    fun stale(rows: List<LiveRow>, now: Long): Boolean {
        val lastEnd = rows.maxOfOrNull { it.end } ?: return false
        if (lastEnd <= 0L) return false
        val midnight = java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, 0)
            set(java.util.Calendar.MINUTE, 0)
            set(java.util.Calendar.SECOND, 0)
            set(java.util.Calendar.MILLISECOND, 0)
        }.timeInMillis / 1000
        return lastEnd < midnight
    }

    /** "Now: Maths · 23 min left" etc., or null to keep the synced subtitle. */
    fun liveSubtitle(data: SharedPreferences, rows: List<LiveRow>, now: Long): String? {
        val tplNow = string(data, "tt_tpl_now")
        if (tplNow.isEmpty() || rows.none { it.start > 0L }) return null
        if (string(data, "tt_is_today") != "1") return null
        current(rows, now)?.let { return fill(tplNow, it.subject, minutesUntil(it.end, now)) }
        next(rows, now)?.let { return fill(string(data, "tt_tpl_next"), it.subject, minutesUntil(it.start, now)) }
        return string(data, "tt_txt_over").ifEmpty { null }
    }

    /** "23 min left" for the running lesson. */
    fun minutesLeft(data: SharedPreferences, row: LiveRow, now: Long): String =
        fill(string(data, "tt_tpl_left").ifEmpty { "4242 min" }, row.subject, minutesUntil(row.end, now))

    /**
     * Redraw the live widgets at the next lesson start or end (and every few
     * minutes while a lesson runs, for the countdown). The alarm is inexact
     * and does not wake the device; when the screen turns on it fires soon.
     */
    fun scheduleRefresh(context: Context, rows: List<LiveRow>, now: Long = nowSeconds()) {
        val boundaries = rows.flatMap { listOf(it.start, it.end) }.filter { it > now }
        var at = boundaries.minOrNull()
        if (current(rows, now) != null) at = minOf(at ?: Long.MAX_VALUE, now + 5 * 60)
        val alarm = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val intent = PendingIntent.getBroadcast(
            context,
            4711,
            Intent(context, WidgetRefreshReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (at == null) {
            alarm.cancel(intent)
            return
        }
        alarm.set(AlarmManager.RTC, at * 1000 + 1000, intent)
    }

    /** Providers whose content depends on the clock. */
    val liveProviders: List<Class<*>> = listOf(
        TimetableWidgetProvider::class.java,
        WeeklyTimetableWidgetProvider::class.java,
        NowNextWidgetProvider::class.java,
    )

    /** Asks every placed live widget (and the quick settings tile) to redraw. */
    fun refreshLive(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for (provider in liveProviders) {
            val ids = manager.getAppWidgetIds(ComponentName(context, provider))
            if (ids.isEmpty()) continue
            context.sendBroadcast(
                Intent(context, provider)
                    .setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids),
            )
        }
        try {
            TileService.requestListeningState(context, ComponentName(context, NextLessonTileService::class.java))
        } catch (_: Exception) {
            // Tile not added or not supported by this launcher.
        }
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
