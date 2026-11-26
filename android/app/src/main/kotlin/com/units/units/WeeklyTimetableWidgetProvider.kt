package com.units.units

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import androidx.core.content.ContextCompat
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class WeeklyTimetableWidgetProvider : HomeWidgetProvider() {
    companion object {
        private val DAY_HEADER_IDS = intArrayOf(
            R.id.wk_day_hdr_0,
            R.id.wk_day_hdr_1,
            R.id.wk_day_hdr_2,
            R.id.wk_day_hdr_3,
            R.id.wk_day_hdr_4,
        )

        private val SLOT_IDS = arrayOf(
            intArrayOf(
                R.id.wk_d0_s0, R.id.wk_d0_s1, R.id.wk_d0_s2,
                R.id.wk_d0_s3, R.id.wk_d0_s4, R.id.wk_d0_s5,
            ),
            intArrayOf(
                R.id.wk_d1_s0, R.id.wk_d1_s1, R.id.wk_d1_s2,
                R.id.wk_d1_s3, R.id.wk_d1_s4, R.id.wk_d1_s5,
            ),
            intArrayOf(
                R.id.wk_d2_s0, R.id.wk_d2_s1, R.id.wk_d2_s2,
                R.id.wk_d2_s3, R.id.wk_d2_s4, R.id.wk_d2_s5,
            ),
            intArrayOf(
                R.id.wk_d3_s0, R.id.wk_d3_s1, R.id.wk_d3_s2,
                R.id.wk_d3_s3, R.id.wk_d3_s4, R.id.wk_d3_s5,
            ),
            intArrayOf(
                R.id.wk_d4_s0, R.id.wk_d4_s1, R.id.wk_d4_s2,
                R.id.wk_d4_s3, R.id.wk_d4_s4, R.id.wk_d4_s5,
            ),
        )
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val primaryColor = ContextCompat.getColor(context, R.color.widget_text_primary)
        val secondaryColor = ContextCompat.getColor(context, R.color.widget_text_secondary)
        val accentColor = ContextCompat.getColor(context, R.color.widget_accent)
        val dangerColor = ContextCompat.getColor(context, R.color.widget_danger)
        val changeColor = ContextCompat.getColor(context, R.color.widget_change)

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_weekly_timetable)

            val rangeText = widgetData.getString("wk_range", "") ?: ""
            views.setTextViewText(R.id.wk_range, rangeText)

            val todayIndex = when (val raw = widgetData.all["wk_today_index"]) {
                is Int -> raw
                is Long -> raw.toInt()
                is String -> raw.toIntOrNull() ?: -1
                else -> -1
            }

            for (day in 0 until 5) {
                val hdrId = DAY_HEADER_IDS[day]
                if (day == todayIndex) {
                    views.setTextColor(hdrId, accentColor)
                    views.setInt(hdrId, "setBackgroundResource", R.drawable.widget_day_today_bg)
                } else {
                    views.setTextColor(hdrId, secondaryColor)
                    views.setInt(hdrId, "setBackgroundResource", 0)
                }

                for (slot in 0 until 6) {
                    val slotId = SLOT_IDS[day][slot]
                    val slotText = widgetData.getString("wk_d${day}_s${slot}", "") ?: ""
                    if (slotText.isBlank()) {
                        views.setViewVisibility(slotId, View.GONE)
                    } else {
                        views.setTextViewText(slotId, slotText)
                        views.setViewVisibility(slotId, View.VISIBLE)
                        val color = when {
                            slotText.startsWith("×") -> dangerColor
                            slotText.startsWith("↕") -> changeColor
                            else -> primaryColor
                        }
                        views.setTextColor(slotId, color)
                    }
                }
            }

            val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("units://timetable"),
            )
            views.setOnClickPendingIntent(R.id.widget_weekly_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
