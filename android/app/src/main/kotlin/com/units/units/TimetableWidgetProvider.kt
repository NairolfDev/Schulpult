package com.units.units

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

/** Day widget: up to 8 lessons, past ones greyed, the running one highlighted. */
class TimetableWidgetProvider : HomeWidgetProvider() {
    companion object {
        private const val ROWS = 8
        private const val HEADER_DP = 58
        private const val ROW_DP = 24

        private val ROW_IDS = intArrayOf(
            R.id.tt_row_1, R.id.tt_row_2, R.id.tt_row_3, R.id.tt_row_4,
            R.id.tt_row_5, R.id.tt_row_6, R.id.tt_row_7, R.id.tt_row_8,
        )
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val palette = WidgetSupport.palette(context)
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_timetable)

            val now = WidgetSupport.nowSeconds()
            val live = WidgetSupport.dayRows(widgetData, ROWS)
            val stale = WidgetSupport.stale(live, now)
            val dimPast = WidgetSupport.dimPast(widgetData)

            val date = WidgetSupport.string(widgetData, "tt_date")
            val subtitle = when {
                stale -> context.getString(R.string.widget_tap_to_sync)
                else -> WidgetSupport.liveSubtitle(widgetData, live, now)
                    ?: WidgetSupport.string(widgetData, "tt_subtitle")
            }
            views.setTextViewText(
                R.id.tt_date,
                date.ifEmpty { context.getString(R.string.widget_timetable_title) },
            )
            views.setTextViewText(
                R.id.tt_subtitle,
                subtitle.ifEmpty { context.getString(R.string.widget_tap_to_sync) },
            )

            val rows = live.map { row ->
                row.text to WidgetSupport.liveState(row.start, row.end, row.kind, row.syncedState, now, dimPast)
            }

            // Show as many rows as fit; skip finished lessons first when space is short.
            val height = WidgetSupport.heightDp(appWidgetManager, appWidgetId, 180)
            val capacity = ((height - HEADER_DP) / ROW_DP).coerceIn(1, ROWS)
            val start = if (rows.size > capacity) {
                val firstOpen = rows.indexOfFirst { it.second != WidgetSupport.STATE_PAST }
                (if (firstOpen < 0) rows.size - capacity else firstOpen).coerceIn(0, rows.size - capacity)
            } else {
                0
            }
            val visible = rows.drop(start).take(capacity)

            for ((index, id) in ROW_IDS.withIndex()) {
                val row = visible.getOrNull(index)
                if (row == null) {
                    if (index == 0 && rows.isEmpty()) {
                        views.setTextViewText(id, context.getString(R.string.widget_no_lessons_loaded))
                        views.setTextColor(id, palette.secondary)
                        views.setInt(id, "setBackgroundResource", 0)
                        views.setViewVisibility(id, View.VISIBLE)
                    } else {
                        views.setViewVisibility(id, View.GONE)
                    }
                    continue
                }
                val (text, state) = row
                views.setTextViewText(id, WidgetSupport.styled(text, state))
                views.setTextColor(id, WidgetSupport.textColor(state, palette))
                views.setInt(
                    id,
                    "setBackgroundResource",
                    if (state == WidgetSupport.STATE_CURRENT) R.drawable.widget_current_bg else 0,
                )
                views.setViewVisibility(id, View.VISIBLE)
            }

            val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("units://timetable"),
            )
            views.setOnClickPendingIntent(R.id.widget_timetable_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
        WidgetSupport.scheduleRefresh(context, WidgetSupport.dayRows(widgetData, ROWS))
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), HomeWidgetPlugin.getData(context))
    }
}
