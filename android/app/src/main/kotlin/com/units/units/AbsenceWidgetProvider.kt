package com.units.units

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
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

            val openCountText = widgetData.getString("abs_open_count", null)
                ?.takeIf { it.isNotBlank() }
                ?: "0"
            val openCount = openCountText.toIntOrNull() ?: 0
            val subtitleText = widgetData.getString("abs_open_subtitle", null)
                ?.takeIf { it.isNotBlank() }
                ?: "Tippen zum Synchronisieren"

            val countColorRes = if (openCount > 0) {
                R.color.widget_danger
            } else {
                R.color.widget_text_primary
            }

            views.setTextViewText(R.id.abs_open_count, openCountText)
            views.setTextColor(
                R.id.abs_open_count,
                ContextCompat.getColor(context, countColorRes),
            )
            views.setTextViewText(R.id.abs_open_subtitle, subtitleText)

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

            views.setOnClickPendingIntent(R.id.widget_absence_root, openAbsencesIntent)
            views.setOnClickPendingIntent(R.id.widget_btn_quickprint, quickPrintIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
