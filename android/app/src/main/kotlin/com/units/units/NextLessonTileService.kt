package com.units.units

import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin

/**
 * Quick settings tile: the running or next lesson with its room, from the
 * data the app last pushed to the widgets. A tap opens the timetable.
 */
class NextLessonTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        update()
    }

    override fun onTileAdded() {
        super.onTileAdded()
        update()
    }

    private fun update() {
        val tile = qsTile ?: return
        val data = HomeWidgetPlugin.getData(this)
        val now = WidgetSupport.nowSeconds()
        val rows = WidgetSupport.dayRows(data)
        val usable = rows.isNotEmpty() && !WidgetSupport.stale(rows, now) &&
            WidgetSupport.string(data, "tt_is_today") == "1"
        val current = if (usable) WidgetSupport.current(rows, now) else null
        val next = if (usable) WidgetSupport.next(rows, now) else null

        val label: String
        val subtitle: String
        when {
            current != null -> {
                label = current.subject
                subtitle = listOf(current.room, WidgetSupport.minutesLeft(data, current, now))
                    .filter { it.isNotEmpty() }.joinToString(" · ")
            }
            next != null -> {
                label = next.subject
                subtitle = listOf(next.time.substringBefore('–'), next.room)
                    .filter { it.isNotEmpty() }.joinToString(" · ")
            }
            rows.isNotEmpty() && !WidgetSupport.stale(rows, now) -> {
                label = getString(R.string.qs_tile_label)
                subtitle = WidgetSupport.string(data, "tt_subtitle")
            }
            else -> {
                label = getString(R.string.qs_tile_label)
                subtitle = getString(R.string.qs_tile_open)
            }
        }
        tile.label = label
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) tile.subtitle = subtitle
        tile.contentDescription = "$label, $subtitle"
        tile.icon = Icon.createWithResource(this, R.drawable.ic_qs_units)
        tile.state = if (current != null) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.updateTile()
    }

    override fun onClick() {
        super.onClick()
        val uri = Uri.parse("units://timetable")
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(HomeWidgetLaunchIntent.getActivity(this, MainActivity::class.java, uri))
        } else {
            val intent = Intent(this, MainActivity::class.java)
                .setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
                .setData(uri)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            @Suppress("DEPRECATION", "StartActivityAndCollapseDeprecated")
            startActivityAndCollapse(intent)
        }
    }
}
