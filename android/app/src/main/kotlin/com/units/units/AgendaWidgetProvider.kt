package com.units.units

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** "Exams & homework" (4×2): the next three of each, side by side. */
class AgendaWidgetProvider : HomeWidgetProvider() {
    companion object {
        private val EXAM_IDS = intArrayOf(R.id.ag_exam_1, R.id.ag_exam_2, R.id.ag_exam_3)
        private val HW_IDS = intArrayOf(R.id.ag_hw_1, R.id.ag_hw_2, R.id.ag_hw_3)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val palette = WidgetSupport.palette(context)
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_agenda)
            WidgetSupport.string(widgetData, "ag_title").takeIf { it.isNotEmpty() }
                ?.let { views.setTextViewText(R.id.ag_title, it) }
            WidgetSupport.string(widgetData, "ag_exams_title").takeIf { it.isNotEmpty() }
                ?.let { views.setTextViewText(R.id.ag_exams_title, it) }
            WidgetSupport.string(widgetData, "ag_hw_title").takeIf { it.isNotEmpty() }
                ?.let { views.setTextViewText(R.id.ag_hw_title, it) }

            val synced = widgetData.contains("ag_title")
            fill(views, widgetData, "ag_exam", EXAM_IDS,
                if (synced) WidgetSupport.string(widgetData, "ag_exams_empty") else context.getString(R.string.widget_tap_to_sync),
                palette)
            fill(views, widgetData, "ag_hw", HW_IDS,
                if (synced) WidgetSupport.string(widgetData, "ag_hw_empty") else "",
                palette)

            views.setOnClickPendingIntent(
                R.id.ag_exam_col,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("units://planner/exams")),
            )
            views.setOnClickPendingIntent(
                R.id.ag_hw_col,
                HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("units://planner/homework")),
            )
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun fill(
        views: RemoteViews,
        data: SharedPreferences,
        prefix: String,
        ids: IntArray,
        empty: String,
        palette: WidgetSupport.Palette,
    ) {
        val lines = ids.indices.map { WidgetSupport.string(data, "${prefix}_${it + 1}") }
        for ((index, id) in ids.withIndex()) {
            val line = lines[index]
            when {
                line.isNotEmpty() -> {
                    views.setTextViewText(id, line)
                    views.setTextColor(id, palette.primary)
                    views.setViewVisibility(id, View.VISIBLE)
                }
                index == 0 && empty.isNotEmpty() -> {
                    views.setTextViewText(id, empty)
                    views.setTextColor(id, palette.secondary)
                    views.setViewVisibility(id, View.VISIBLE)
                }
                else -> views.setViewVisibility(id, View.GONE)
            }
        }
    }
}
