package dev.nairolf.schulpult.nativepreview.wear

import android.content.ComponentName
import android.content.Context
import android.util.Log
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester

/** Asks the system to redraw the tile and the complication. */
object Surfaces {
    fun refresh(context: Context) {
        try {
            TileService.getUpdater(context).requestUpdate(NowNextTileService::class.java)
        } catch (e: Exception) {
            Log.w("Schulpult", "Tile update failed", e)
        }
        try {
            ComplicationDataSourceUpdateRequester
                .create(context, ComponentName(context, NextLessonComplicationService::class.java))
                .requestUpdateAll()
        } catch (e: Exception) {
            Log.w("Schulpult", "Complication update failed", e)
        }
    }
}
