package dev.nairolf.schulpult.nativepreview.platform

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import dev.nairolf.schulpult.nativepreview.MainActivity
import dev.nairolf.schulpult.nativepreview.PlatformHooks
import dev.nairolf.schulpult.nativepreview.R
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.TemporalAdjusters
import java.time.DayOfWeek
import java.util.Locale

/** Displays the full current week from the last successful timetable fetch. */
class WeeklyWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { manager.updateAppWidget(it, views(context)) }
    }

    companion object {
        internal fun formatWeek(payload: JSONObject?, today: LocalDate, locale: Locale, noLessons: String, cancelled: String): String? {
            val monday = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
            if (payload?.optString("week") != monday.toString()) return null
            val days = payload.optJSONArray("days") ?: return null
            val dateFormat = DateTimeFormatter.ofPattern("EEE d.M.", locale)
            val lines = mutableListOf<String>()
            for (offset in 0..6) {
                val date = monday.plusDays(offset.toLong())
                val rows = (0 until days.length()).mapNotNull { days.optJSONObject(it) }
                    .firstOrNull { it.optString("date") == date.toString() }?.optJSONArray("lessons")
                if (rows == null || rows.length() == 0) continue
                lines.add(date.format(dateFormat))
                for (i in 0 until rows.length()) {
                    val row = rows.optJSONObject(i) ?: continue
                    val start = row.optString("s").substringAfter('T', "").take(5)
                    val subject = row.optString("sub").ifBlank { row.optString("name") }
                    val room = row.optString("room")
                    val status = if (row.optString("st") == "cancelled") " · $cancelled" else ""
                    lines.add(listOf(start, subject, room).filter { it.isNotBlank() }.joinToString(" · ") + status)
                }
            }
            return lines.joinToString("\n").ifBlank { noLessons }
        }

        private fun strings(context: Context): Context {
            val locale = when (context.getSharedPreferences("native_settings", Context.MODE_PRIVATE).getString("language", "de")) {
                "en" -> Locale.UK
                "system" -> context.resources.configuration.locales[0] ?: Locale.GERMANY
                else -> Locale.GERMANY
            }
            return context.createConfigurationContext(android.content.res.Configuration(context.resources.configuration).apply { setLocale(locale) })
        }

        internal fun lines(context: Context): List<String> {
            val strings = strings(context)
            return (formatWeek(PlatformHooks.cachedWeeklyTimetable(context), LocalDate.now(), strings.resources.configuration.locales[0],
                strings.getString(R.string.widget_week_empty), strings.getString(R.string.widget_cancelled)) ?: strings.getString(R.string.widget_no_data)).lines()
        }

        fun views(context: Context): RemoteViews {
            val view = RemoteViews(context.packageName, R.layout.weekly_widget)
            val strings = strings(context)
            val monday = LocalDate.now().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
            val date = DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT).withLocale(strings.resources.configuration.locales[0])
            view.setTextViewText(R.id.weekly_title, strings.getString(R.string.widget_week_title, monday.format(date), monday.plusDays(6).format(date)))
            WidgetLook(context).paintList(view, R.id.weekly_root, R.id.weekly_title, R.id.weekly_updated)
            WidgetListService.attach(context, view, WidgetListService.WEEK)
            view.setTextViewText(R.id.weekly_updated, updated(PlatformHooks.cachedWeeklyTimetable(context)?.optString("at"), strings))
            val launch = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            view.setOnClickPendingIntent(R.id.weekly_root, PendingIntent.getActivity(context, 0, launch, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            return view
        }
    }
}
