package dev.nairolf.schulpult.nativepreview.platform

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import dev.nairolf.schulpult.nativepreview.MainActivity
import dev.nairolf.schulpult.nativepreview.PlatformHooks
import dev.nairolf.schulpult.nativepreview.R
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

/** Shows the current or next cached lesson. The fetch timestamp remains visible. */
class TimetableWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { id -> manager.updateAppWidget(id, views(context)) }
    }

    companion object {
        fun views(context: Context): RemoteViews {
            val view = RemoteViews(context.packageName, R.layout.timetable_widget)
            val payload = PlatformHooks.cachedTimetable(context)
            val now = LocalDateTime.now()
            var selectedStart: LocalDateTime? = null
            var selected: org.json.JSONObject? = null
            val days = payload?.optJSONArray("days")
            if (days != null) for (d in 0 until days.length()) {
                val lessons = days.optJSONObject(d)?.optJSONArray("lessons") ?: continue
                for (i in 0 until lessons.length()) {
                    val lesson = lessons.optJSONObject(i) ?: continue
                    val start = runCatching { LocalDateTime.parse(lesson.optString("s")) }.getOrNull() ?: continue
                    val end = runCatching { LocalDateTime.parse(lesson.optString("e")) }.getOrNull() ?: continue
                    if (lesson.optString("st") == "cancelled" || !end.isAfter(now) || start.toLocalDate() != LocalDate.now()) continue
                    if (selectedStart == null || start.isBefore(selectedStart)) { selectedStart = start; selected = lesson }
                }
            }
            if (selected != null && selectedStart != null) {
                val lesson = selected
                val end = runCatching { LocalDateTime.parse(lesson.optString("e")) }.getOrNull()
                val name = lesson.optString("sub").ifBlank { lesson.optString("name") }
                val room = lesson.optString("room")
                val time = DateTimeFormatter.ofPattern("HH:mm")
                view.setTextViewText(R.id.widget_title, name.ifBlank { context.getString(R.string.widget_name) })
                view.setTextViewText(R.id.widget_detail, listOfNotNull("${selectedStart.format(time)}–${end?.format(time) ?: ""}", room.takeIf { it.isNotBlank() }).joinToString(" · "))
            } else {
                view.setTextViewText(R.id.widget_title, context.getString(R.string.widget_no_lesson))
                view.setTextViewText(R.id.widget_detail, context.getString(R.string.widget_open_app))
            }
            WidgetLook(context).paintLesson(view, R.id.widget_root, R.id.widget_spine, selected?.let { it.optString("sub").ifBlank { it.optString("name") } }, R.id.widget_title, R.id.widget_detail, R.id.widget_updated)
            view.setTextViewText(R.id.widget_updated, updated(payload?.optString("at"), localized(context)))
            val launch = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            val pending = PendingIntent.getActivity(context, 0, launch, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            view.setOnClickPendingIntent(R.id.widget_root, pending)
            return view
        }
    }
}
