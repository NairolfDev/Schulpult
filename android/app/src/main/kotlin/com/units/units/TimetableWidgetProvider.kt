package com.units.units

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class TimetableWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_timetable)

            val dateText = widgetData.getString("tt_date", null)
                ?.takeIf { it.isNotBlank() }
                ?: "Stundenplan"
            val subtitleText = widgetData.getString("tt_subtitle", null)
                ?.takeIf { it.isNotBlank() }
                ?: "Tippen zum Synchronisieren"
            val row1 = widgetData.getString("tt_row_1", null)
                ?.takeIf { it.isNotBlank() }
                ?: "Noch keine Stunden geladen"
            val row2 = widgetData.getString("tt_row_2", "") ?: ""
            val row3 = widgetData.getString("tt_row_3", "") ?: ""

            views.setTextViewText(R.id.tt_date, dateText)
            views.setTextViewText(R.id.tt_subtitle, subtitleText)
            views.setTextViewText(R.id.tt_row_1, row1)

            if (row2.isNotBlank()) {
                views.setTextViewText(R.id.tt_row_2, row2)
                views.setViewVisibility(R.id.tt_row_2, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.tt_row_2, View.GONE)
            }

            if (row3.isNotBlank()) {
                views.setTextViewText(R.id.tt_row_3, row3)
                views.setViewVisibility(R.id.tt_row_3, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.tt_row_3, View.GONE)
            }

            val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("units://timetable"),
            )
            views.setOnClickPendingIntent(R.id.widget_timetable_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
