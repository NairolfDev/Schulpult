package com.units.units

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.ColorStateList
import android.net.Uri
import android.os.Build
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Unexcused hours with the same green → red scale as the app, plus quick print. */
class AbsenceWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val palette = WidgetSupport.palette(context)
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_absence)

            // New keys first, legacy keys (abs_open_*) as fallback for old data.
            val hoursText = WidgetSupport.string(widgetData, "abs_hours")
                .ifEmpty { WidgetSupport.string(widgetData, "abs_open_count") }
                .ifEmpty { "0" }
            val hours = hoursText.toIntOrNull() ?: 0
            val threshold = WidgetSupport.int(widgetData, "abs_threshold", 32).coerceAtLeast(1)
            // ARGB from the app's severity scale; 0 means "not synced yet".
            val storedColor = WidgetSupport.int(widgetData, "abs_color", 0)
            val color = when {
                storedColor != 0 -> storedColor
                hours > 0 -> palette.danger
                else -> palette.primary
            }

            views.setTextViewText(
                R.id.abs_title,
                WidgetSupport.string(widgetData, "abs_title")
                    .ifEmpty { context.getString(R.string.widget_absences_title) },
            )
            views.setTextViewText(R.id.abs_hours, hoursText)
            views.setTextColor(R.id.abs_hours, color)
            views.setTextViewText(
                R.id.abs_unit,
                WidgetSupport.string(widgetData, "abs_unit")
                    .ifEmpty { context.getString(R.string.widget_absence_unit) },
            )
            views.setTextViewText(
                R.id.abs_subtitle,
                WidgetSupport.string(widgetData, "abs_subtitle")
                    .ifEmpty { WidgetSupport.string(widgetData, "abs_open_subtitle") }
                    .ifEmpty { context.getString(R.string.widget_tap_to_sync) },
            )
            views.setTextViewText(
                R.id.widget_btn_quickprint,
                WidgetSupport.string(widgetData, "abs_button")
                    .ifEmpty { context.getString(R.string.widget_quick_print) },
            )

            views.setProgressBar(R.id.abs_progress, threshold, hours.coerceIn(0, threshold), false)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setColorStateList(R.id.abs_progress, "setProgressTintList", ColorStateList.valueOf(color))
                views.setColorStateList(
                    R.id.abs_progress,
                    "setProgressBackgroundTintList",
                    ColorStateList.valueOf(context.getColor(R.color.widget_track)),
                )
            }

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
