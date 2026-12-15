package dev.nairolf.schulpult.nativepreview.platform

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import dev.nairolf.schulpult.nativepreview.MainActivity
import dev.nairolf.schulpult.nativepreview.NextLessonReminderScheduler
import dev.nairolf.schulpult.nativepreview.PlatformHooks
import dev.nairolf.schulpult.nativepreview.R
import org.json.JSONObject
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** Quick Settings tile: shows the current or next lesson from the saved timetable and opens it on tap. */
class TimetableTileService : TileService() {
    override fun onStartListening() {
        val tile = qsTile ?: return
        val payload = PlatformHooks.cachedTimetable(this)
        tile.label = getString(R.string.tile_label)
        tile.state = if (payload == null) Tile.STATE_INACTIVE else Tile.STATE_ACTIVE
        if (Build.VERSION.SDK_INT >= 29) tile.subtitle = subtitle(this, payload, LocalDateTime.now())
        tile.updateTile()
    }

    override fun onClick() {
        val intent = Intent(this, MainActivity::class.java).setAction(NextLessonReminderScheduler.OPEN_TIMETABLE)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        } else {
            @Suppress("DEPRECATION") startActivityAndCollapse(intent)
        }
    }

    companion object {
        internal fun subtitle(context: Context, payload: JSONObject?, now: LocalDateTime): String {
            if (payload == null) return context.getString(R.string.widget_no_data)
            val (current, next) = nowAndNext(payload, now)
            val time = DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)
            return when {
                current != null -> context.getString(R.string.tile_until, current.subject, current.end.format(time))
                next != null -> context.getString(R.string.tile_next, next.subject, next.start.format(time))
                else -> context.getString(R.string.widget_no_lesson)
            }
        }
    }
}
