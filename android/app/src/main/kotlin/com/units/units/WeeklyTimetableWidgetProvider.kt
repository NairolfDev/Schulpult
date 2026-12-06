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
import java.text.DateFormatSymbols
import java.util.Calendar

/** Week widget: Mon–Fri columns with up to 8 (merged) lessons each. */
class WeeklyTimetableWidgetProvider : HomeWidgetProvider() {
    companion object {
        private const val DAYS = 5
        private const val SLOTS = 8

        /** Below this height a slot shows only the subject (one line). */
        private const val COMPACT_BELOW_DP = 300

        private val DAY_HEADER_IDS = intArrayOf(
            R.id.wk_day_hdr_0, R.id.wk_day_hdr_1, R.id.wk_day_hdr_2,
            R.id.wk_day_hdr_3, R.id.wk_day_hdr_4,
        )

        private val SLOT_IDS = arrayOf(
            intArrayOf(
                R.id.wk_d0_s0, R.id.wk_d0_s1, R.id.wk_d0_s2, R.id.wk_d0_s3,
                R.id.wk_d0_s4, R.id.wk_d0_s5, R.id.wk_d0_s6, R.id.wk_d0_s7,
            ),
            intArrayOf(
                R.id.wk_d1_s0, R.id.wk_d1_s1, R.id.wk_d1_s2, R.id.wk_d1_s3,
                R.id.wk_d1_s4, R.id.wk_d1_s5, R.id.wk_d1_s6, R.id.wk_d1_s7,
            ),
            intArrayOf(
                R.id.wk_d2_s0, R.id.wk_d2_s1, R.id.wk_d2_s2, R.id.wk_d2_s3,
                R.id.wk_d2_s4, R.id.wk_d2_s5, R.id.wk_d2_s6, R.id.wk_d2_s7,
            ),
            intArrayOf(
                R.id.wk_d3_s0, R.id.wk_d3_s1, R.id.wk_d3_s2, R.id.wk_d3_s3,
                R.id.wk_d3_s4, R.id.wk_d3_s5, R.id.wk_d3_s6, R.id.wk_d3_s7,
            ),
            intArrayOf(
                R.id.wk_d4_s0, R.id.wk_d4_s1, R.id.wk_d4_s2, R.id.wk_d4_s3,
                R.id.wk_d4_s4, R.id.wk_d4_s5, R.id.wk_d4_s6, R.id.wk_d4_s7,
            ),
        )

        private val WEEKDAYS = intArrayOf(
            Calendar.MONDAY, Calendar.TUESDAY, Calendar.WEDNESDAY, Calendar.THURSDAY, Calendar.FRIDAY,
        )
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val palette = WidgetSupport.palette(context)
        val shortWeekdays = DateFormatSymbols.getInstance().shortWeekdays

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_weekly_timetable)
            val compact = WidgetSupport.heightDp(appWidgetManager, appWidgetId, 220) < COMPACT_BELOW_DP

            views.setTextViewText(
                R.id.wk_title,
                WidgetSupport.string(widgetData, "wk_title").ifEmpty { context.getString(R.string.widget_week_title) },
            )
            views.setTextViewText(
                R.id.wk_range,
                WidgetSupport.string(widgetData, "wk_range").ifEmpty { context.getString(R.string.widget_tap_to_sync) },
            )

            val todayIndex = WidgetSupport.int(widgetData, "wk_today_index", -1)
            val now = WidgetSupport.nowSeconds()
            val dimPast = WidgetSupport.dimPast(widgetData)

            for (day in 0 until DAYS) {
                val hdrId = DAY_HEADER_IDS[day]
                val header = WidgetSupport.string(widgetData, "wk_hdr_$day")
                    .ifEmpty { shortWeekdays[WEEKDAYS[day]] }
                val hdrState = WidgetSupport.string(widgetData, "wk_hdr_${day}_state").ifEmpty {
                    if (day == todayIndex) WidgetSupport.STATE_TODAY else WidgetSupport.STATE_NORMAL
                }
                views.setTextViewText(hdrId, header)
                when (hdrState) {
                    WidgetSupport.STATE_TODAY -> {
                        views.setTextColor(hdrId, palette.accent)
                        views.setInt(hdrId, "setBackgroundResource", R.drawable.widget_day_today_bg)
                    }
                    WidgetSupport.STATE_PAST -> {
                        views.setTextColor(hdrId, palette.past)
                        views.setInt(hdrId, "setBackgroundResource", 0)
                    }
                    else -> {
                        views.setTextColor(hdrId, palette.secondary)
                        views.setInt(hdrId, "setBackgroundResource", 0)
                    }
                }

                for (slot in 0 until SLOTS) {
                    val slotId = SLOT_IDS[day][slot]
                    val raw = WidgetSupport.string(widgetData, "wk_d${day}_s$slot")
                    if (raw.isEmpty()) {
                        views.setViewVisibility(slotId, View.GONE)
                        continue
                    }
                    val synced = WidgetSupport.string(widgetData, "wk_d${day}_s${slot}_state")
                        .ifEmpty { WidgetSupport.STATE_NORMAL }
                    val state = WidgetSupport.liveState(
                        WidgetSupport.long(widgetData, "wk_d${day}_s${slot}_start"),
                        WidgetSupport.long(widgetData, "wk_d${day}_s${slot}_end"),
                        WidgetSupport.string(widgetData, "wk_d${day}_s${slot}_kind").ifEmpty { synced },
                        synced,
                        now,
                        dimPast,
                    )
                    val text = if (compact) raw.substringBefore('\n') else raw
                    views.setTextViewText(slotId, WidgetSupport.styled(text, state))
                    views.setTextColor(slotId, WidgetSupport.textColor(state, palette))
                    views.setInt(
                        slotId,
                        "setBackgroundResource",
                        when (state) {
                            WidgetSupport.STATE_CURRENT -> R.drawable.widget_current_bg
                            WidgetSupport.STATE_PAST -> R.drawable.widget_slot_past_bg
                            else -> R.drawable.widget_slot_bg
                        },
                    )
                    views.setViewVisibility(slotId, View.VISIBLE)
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
