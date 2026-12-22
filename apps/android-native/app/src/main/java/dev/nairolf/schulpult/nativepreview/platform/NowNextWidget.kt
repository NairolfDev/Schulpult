package dev.nairolf.schulpult.nativepreview.platform

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import dev.nairolf.schulpult.nativepreview.MainActivity
import dev.nairolf.schulpult.nativepreview.PlatformHooks
import dev.nairolf.schulpult.nativepreview.Look
import dev.nairolf.schulpult.nativepreview.R
import dev.nairolf.schulpult.nativepreview.SpColors
import dev.nairolf.schulpult.nativepreview.UiPrefs
import dev.nairolf.schulpult.nativepreview.subjectPair
import org.json.JSONObject
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** A separate now-and-next view of the same offline timetable snapshot. */
class NowNextWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = views(context)
        ids.forEach { manager.updateAppWidget(it, views) }
    }

    companion object {
        fun views(context: Context): RemoteViews {
            val view = RemoteViews(context.packageName, R.layout.now_next_widget)
            val payload = PlatformHooks.cachedTimetable(context)
            val now = LocalDateTime.now()
            val (current, next) = nowAndNext(payload, now)
            val time = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)
            val date = DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT)
            fun detail(row: WidgetLesson): String = listOfNotNull(
                row.start.toLocalDate().takeIf { it != now.toLocalDate() }?.format(date),
                row.start.format(time), row.room.takeIf { it.isNotBlank() },
            ).joinToString(" · ")
            view.setTextViewText(R.id.nn_now_subject, when {
                payload == null -> context.getString(R.string.widget_no_data)
                current != null -> current.subject.ifBlank { context.getString(R.string.widget_name) }
                next != null && next.start.toLocalDate() == now.toLocalDate() -> context.getString(R.string.widget_free)
                else -> context.getString(R.string.widget_no_lesson)
            })
            view.setTextViewText(R.id.nn_now_detail, when {
                payload == null -> context.getString(R.string.widget_open_app)
                current != null -> listOfNotNull(current.room.takeIf { it.isNotBlank() }, context.getString(R.string.widget_until, current.end.format(time))).joinToString(" · ")
                else -> ""
            })
            view.setTextViewText(R.id.nn_next_subject, next?.subject?.ifBlank { context.getString(R.string.widget_name) } ?: "–")
            view.setTextViewText(R.id.nn_next_detail, next?.let(::detail).orEmpty())
            val colors = WidgetLook(context)
            colors.paintLesson(view, R.id.nn_now_area, R.id.nn_now_spine, current?.subject, R.id.nn_now_label, R.id.nn_now_subject, R.id.nn_now_detail)
            colors.fill(view, R.id.nn_root) { it.canvas }
            // Nächste Stunde: Farbband im Farbblock, sonst ein Stück Linie oder Heftrücken davor.
            fun nextFill(c: SpColors) = next?.let { subjectPair(c.look, c.dark, it.subject, UiPrefs.subjectColor(it.subject)) } ?: (c.canvas to c.text1)
            colors.fill(view, R.id.nn_next_spine) { nextFill(it).first }
            colors.fill(view, R.id.nn_next_area) { if (it.look == Look.BLOCK) nextFill(it).first else it.canvas }
            colors.text(view, R.id.nn_next_label, R.id.nn_next_subject, R.id.nn_next_detail) { if (it.look == Look.BLOCK) nextFill(it).second else it.text1 }
            colors.text(view, R.id.nn_updated) { it.text2 }
            view.setTextViewText(R.id.nn_updated, updated(payload?.optString("at"), localized(context)))
            val launch = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            view.setOnClickPendingIntent(R.id.nn_root, PendingIntent.getActivity(context, 0, launch, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            return view
        }
    }
}

internal data class WidgetLesson(val start: LocalDateTime, val end: LocalDateTime, val subject: String, val room: String)

internal fun nowAndNext(payload: JSONObject?, now: LocalDateTime): Pair<WidgetLesson?, WidgetLesson?> {
    val days = payload?.optJSONArray("days") ?: return null to null
    val rows = mutableListOf<WidgetLesson>()
    for (day in 0 until days.length()) {
        val lessons = days.optJSONObject(day)?.optJSONArray("lessons") ?: continue
        for (index in 0 until lessons.length()) {
            val lesson = lessons.optJSONObject(index) ?: continue
            if (lesson.optString("st") == "cancelled") continue
            val start = runCatching { LocalDateTime.parse(lesson.optString("s")) }.getOrNull() ?: continue
            val end = runCatching { LocalDateTime.parse(lesson.optString("e")) }.getOrNull() ?: continue
            if (end <= start) continue
            val subject = lesson.optString("sub").ifBlank { lesson.optString("name") }
            rows.add(WidgetLesson(start, end, subject, lesson.optString("room")))
        }
    }
    rows.sortBy { it.start }
    val current = rows.firstOrNull { it.start <= now && now < it.end }
    val next = rows.firstOrNull { it.start > now && (current == null || it.start >= current.end) }
    return current to next
}
