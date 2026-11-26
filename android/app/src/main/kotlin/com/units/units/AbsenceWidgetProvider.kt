package com.units.units

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class AbsenceWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_absence)

            val openCount = widgetData.getString("abs_open_count", null)
                ?.takeIf { it.isNotBlank() }
                ?: "0"
            val excusedCount = widgetData.getString("abs_excused_count", null)
                ?.takeIf { it.isNotBlank() }
                ?: "0"
            val deadline = widgetData.getString("abs_deadline", null)
                ?.takeIf { it.isNotBlank() }
                ?: "Tippen zum Synchronisieren"

            views.setTextViewText(R.id.abs_open_count, openCount)
            views.setTextViewText(R.id.abs_excused_count, excusedCount)
            views.setTextViewText(R.id.abs_deadline, deadline)

            val openAbsencesIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("units://absences"),
            )
            val quickPrintIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("units://absences/quickprint"),
            )
            val reportIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("units://absences/report"),
            )

            views.setOnClickPendingIntent(R.id.widget_absence_root, openAbsencesIntent)
            views.setOnClickPendingIntent(R.id.widget_btn_quickprint, quickPrintIntent)
            views.setOnClickPendingIntent(R.id.widget_btn_report, reportIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
