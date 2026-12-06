package com.units.units

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * "Now & next" (2×2): the running lesson with its room and time left, and
 * the lesson after it. Reads the day widget's rows and works out the state
 * at draw time.
 */
class NowNextWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val now = WidgetSupport.nowSeconds()
        val rows = WidgetSupport.dayRows(widgetData)
        val palette = WidgetSupport.palette(context)
        val content = content(context, widgetData, rows, now)

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_now_next)
            views.setTextViewText(R.id.nn_now_label, content.nowLabel)
            views.setTextViewText(R.id.nn_now_subject, content.nowSubject)
            views.setTextViewText(R.id.nn_now_detail, content.nowDetail)
            views.setTextColor(R.id.nn_now_subject, if (content.running) palette.accent else palette.primary)
            views.setTextViewText(R.id.nn_then_label, content.thenLabel)
            views.setTextViewText(R.id.nn_then_subject, content.thenSubject)
            views.setTextViewText(R.id.nn_then_detail, content.thenDetail)
            views.setOnClickPendingIntent(
                R.id.nn_root,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("units://timetable")),
            )
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
        WidgetSupport.scheduleRefresh(context, rows, now)
    }

    private data class Content(
        val nowLabel: String,
        val nowSubject: String,
        val nowDetail: String,
        val running: Boolean,
        val thenLabel: String,
        val thenSubject: String,
        val thenDetail: String,
    )

    private fun detail(row: WidgetSupport.LiveRow) =
        listOf(row.time.substringBefore('–'), row.room).filter { it.isNotEmpty() }.joinToString(" · ")

    private fun content(
        context: Context,
        data: SharedPreferences,
        rows: List<WidgetSupport.LiveRow>,
        now: Long,
    ): Content {
        val nowLabel = WidgetSupport.string(data, "nn_now").ifEmpty { context.getString(R.string.widget_now) }
        val thenLabel = WidgetSupport.string(data, "nn_then").ifEmpty { context.getString(R.string.widget_then) }
        val sync = context.getString(R.string.widget_tap_to_sync)
        if (rows.isEmpty() || WidgetSupport.stale(rows, now)) {
            return Content(nowLabel, context.getString(R.string.widget_timetable_title), sync, false, thenLabel, "", "")
        }
        val isToday = WidgetSupport.string(data, "tt_is_today") == "1"
        if (!isToday) {
            // Today is over (or free): show the first lesson of the next school day.
            val first = rows.firstOrNull { !it.cancelled } ?: rows.first()
            return Content(
                nowLabel,
                WidgetSupport.string(data, "tt_txt_over").ifEmpty { WidgetSupport.string(data, "tt_subtitle") },
                WidgetSupport.string(data, "tt_date"),
                false,
                thenLabel,
                first.subject,
                listOf(WidgetSupport.string(data, "tt_date"), detail(first)).filter { it.isNotEmpty() }.joinToString(" · "),
            )
        }
        val current = WidgetSupport.current(rows, now)
        val next = WidgetSupport.next(rows, now)
        val nowPart = if (current != null) {
            Triple(
                current.subject,
                listOf(current.room, WidgetSupport.minutesLeft(data, current, now)).filter { it.isNotEmpty() }.joinToString(" · "),
                true,
            )
        } else if (next != null) {
            Triple(WidgetSupport.string(data, "nn_free"), WidgetSupport.liveSubtitle(data, rows, now) ?: "", false)
        } else {
            Triple(WidgetSupport.string(data, "tt_txt_over"), "", false)
        }
        return Content(
            nowLabel,
            nowPart.first,
            nowPart.second,
            nowPart.third,
            thenLabel,
            next?.subject ?: "–",
            next?.let { detail(it) } ?: "",
        )
    }
}
