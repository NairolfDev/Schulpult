package com.units.units

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Fired by the inexact alarm from [WidgetSupport.scheduleRefresh]. */
class WidgetRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        WidgetSupport.refreshLive(context)
    }
}
