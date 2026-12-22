package dev.nairolf.schulpult.nativepreview.platform

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import androidx.compose.ui.graphics.toArgb
import dev.nairolf.schulpult.nativepreview.UiPrefs
import dev.nairolf.schulpult.nativepreview.lookTokens
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Reminders
import androidx.core.content.ContextCompat
import dev.nairolf.schulpult.nativepreview.CalendarEntry
import dev.nairolf.schulpult.nativepreview.CalendarSync
import java.time.Instant
import java.time.ZoneId
import java.util.TimeZone

/**
 * Schulpult's own local calendar on the device (CalendarContract), as in the Flutter app. Only events in that calendar are
 * ever written; nothing else is read. Off by default: it needs the switch and the user's calendar permission.
 */
internal object DeviceCalendar {
    val PERMISSIONS = arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR)
    private const val NAME = "Schulpult"
    private const val PREFS = "device_calendar"
    private fun prefs(context: Context) = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun hasAccess(context: Context) = PERMISSIONS.all { ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED }
    fun enabled(context: Context) = prefs(context).getBoolean("enabled", false)
    fun setEnabled(context: Context, value: Boolean) { prefs(context).edit().putBoolean("enabled", value).apply() }

    /** Local calendars have no sync adapter, so we act as one for them. */
    private fun asAdapter(uri: Uri): Uri = uri.buildUpon()
        .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
        .appendQueryParameter(Calendars.ACCOUNT_NAME, NAME)
        .appendQueryParameter(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL).build()

    private fun ensureCalendar(context: Context, known: String?): String {
        val resolver = context.contentResolver
        resolver.query(Calendars.CONTENT_URI, arrayOf(Calendars._ID), "${Calendars.ACCOUNT_NAME} = ? AND ${Calendars.ACCOUNT_TYPE} = ?",
            arrayOf(NAME, CalendarContract.ACCOUNT_TYPE_LOCAL), null)?.use { c ->
            val ids = generateSequence { if (c.moveToNext()) c.getLong(0).toString() else null }.toList()
            if (known != null && known in ids) return known
            ids.firstOrNull()?.let { return it }
        }
        val values = ContentValues().apply {
            put(Calendars.ACCOUNT_NAME, NAME); put(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            put(Calendars.NAME, NAME); put(Calendars.CALENDAR_DISPLAY_NAME, NAME)
            put(Calendars.CALENDAR_COLOR, lookTokens(UiPrefs.savedLook(context), dark = false, amoled = false).accent.toArgb())
            put(Calendars.CALENDAR_ACCESS_LEVEL, Calendars.CAL_ACCESS_OWNER)
            put(Calendars.OWNER_ACCOUNT, NAME); put(Calendars.VISIBLE, 1); put(Calendars.SYNC_EVENTS, 1)
            put(Calendars.CALENDAR_TIME_ZONE, TimeZone.getDefault().id)
        }
        val uri = resolver.insert(asAdapter(Calendars.CONTENT_URI), values) ?: error("calendar not created")
        return ContentUris.parseId(uri).toString()
    }

    /** Event id, or null if the event to update is gone (deleted by the user). */
    private fun upsert(context: Context, calendarId: Long, e: CalendarEntry, id: String?): String? {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(Events.CALENDAR_ID, calendarId); put(Events.TITLE, e.title); put(Events.DESCRIPTION, e.description)
            put(Events.EVENT_LOCATION, e.location); put(Events.ALL_DAY, if (e.allDay) 1 else 0)
            put(Events.DTSTART, if (e.allDay) utcMidnight(e.startMs) else e.startMs)
            put(Events.DTEND, if (e.allDay) utcMidnight(e.endMs) else e.endMs)
            put(Events.EVENT_TIMEZONE, if (e.allDay) "UTC" else TimeZone.getDefault().id)
            put(Events.HAS_ALARM, if (e.alarmMinutes != null) 1 else 0)
        }
        val eventId = if (id == null) {
            ContentUris.parseId(resolver.insert(Events.CONTENT_URI, values) ?: error("event not saved"))
        } else {
            val existing = id.toLong()
            val alive = resolver.query(ContentUris.withAppendedId(Events.CONTENT_URI, existing), arrayOf(Events.DELETED, Events.CALENDAR_ID), null, null, null)
                ?.use { it.moveToFirst() && it.getInt(0) == 0 && it.getLong(1) == calendarId } ?: false
            if (!alive) return null
            resolver.update(ContentUris.withAppendedId(Events.CONTENT_URI, existing), values, null, null)
            resolver.delete(Reminders.CONTENT_URI, "${Reminders.EVENT_ID} = ?", arrayOf(id))
            existing
        }
        e.alarmMinutes?.let {
            resolver.insert(Reminders.CONTENT_URI, ContentValues().apply {
                put(Reminders.EVENT_ID, eventId); put(Reminders.MINUTES, it); put(Reminders.METHOD, Reminders.METHOD_ALERT)
            })
        }
        return eventId.toString()
    }

    /** All-day events sit on UTC midnight of the local date. */
    internal fun utcMidnight(ms: Long): Long =
        Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault()).toLocalDate().atStartOfDay(ZoneId.of("UTC")).toInstant().toEpochMilli()

    /** Writes [desired] for [profile]. Blocking; call off the main thread. Never throws: the calendar must not break a refresh. */
    fun sync(context: Context, profile: String, desired: List<CalendarEntry>, lessonDays: Set<Int>, de: Boolean, now: Instant = Instant.now()) {
        try {
            if (!enabled(context) || !hasAccess(context)) return
            val p = prefs(context)
            val calendarId = ensureCalendar(context, p.getString("calendar", null))
            if (p.getString("calendar", null) != calendarId) p.edit().putString("calendar", calendarId).remove("state_$profile").apply()
            val next = CalendarSync.sync(desired, CalendarSync.decode(p.getString("state_$profile", null)), now, de, lessonDays) { e, id -> upsert(context, calendarId.toLong(), e, id) }
            p.edit().putString("state_$profile", CalendarSync.encode(next)).apply()
        } catch (_: Exception) {
            // Retried at the next refresh.
        }
    }

    /** Turning the sync off removes Schulpult's calendar with all its events. */
    fun remove(context: Context) {
        val p = prefs(context)
        try {
            val id = p.getString("calendar", null)
            if (id != null && hasAccess(context)) {
                context.contentResolver.delete(ContentUris.withAppendedId(asAdapter(Calendars.CONTENT_URI), id.toLong()), null, null)
            }
        } catch (_: Exception) { }
        p.edit().clear().apply()
    }
}
