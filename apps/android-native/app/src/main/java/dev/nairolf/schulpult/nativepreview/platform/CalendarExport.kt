package dev.nairolf.schulpult.nativepreview.platform

import android.content.Context
import android.content.Intent
import android.provider.CalendarContract

/** Opens the user's calendar editor. The user reviews and saves the event there. */
object CalendarExport {
    fun openEventEditor(context: Context, title: String, startMillis: Long, endMillis: Long, description: String = ""): Boolean {
        if (endMillis <= startMillis) return false
        val intent = Intent(Intent.ACTION_INSERT).setData(CalendarContract.Events.CONTENT_URI)
            .putExtra(CalendarContract.Events.TITLE, title)
            .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, startMillis)
            .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, endMillis)
            .putExtra(CalendarContract.Events.DESCRIPTION, description)
        if (context !is android.app.Activity) intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try { context.startActivity(intent); true } catch (_: android.content.ActivityNotFoundException) { false } catch (_: SecurityException) { false }
    }
}
