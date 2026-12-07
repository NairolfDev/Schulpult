package com.units.units

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.ContentValues
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Reminders
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar
import java.util.TimeZone
import java.util.concurrent.Executors

/**
 * Channel `schulpult/calendar`: Schulpult's own local calendar on the device.
 * Only events in that calendar are ever written; nothing else is read.
 */
class CalendarBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val io = Executors.newSingleThreadExecutor()
    private var pendingAccess: MethodChannel.Result? = null
    private val resolver get() = activity.contentResolver

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasAccess" -> result.success(hasAccess())
            "requestAccess" -> requestAccess(result)
            "ensureCalendar" -> background(result) { ensureCalendar(call.argument<String>("name")!!, call.argument<String>("id")) }
            "upsert" -> background(result) { upsert(call) }
            "deleteCalendar" -> background(result) { deleteCalendar(call.argument<String>("id")!!) }
            else -> result.notImplemented()
        }
    }

    private fun background(result: MethodChannel.Result, body: () -> Any?) {
        io.execute {
            try {
                val value = body()
                activity.runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                activity.runOnUiThread { result.error("calendar", e.message, null) }
            }
        }
    }

    private fun hasAccess() = PERMISSIONS.all {
        ContextCompat.checkSelfPermission(activity, it) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestAccess(result: MethodChannel.Result) {
        if (hasAccess()) return result.success(true)
        pendingAccess?.success(false)
        pendingAccess = result
        ActivityCompat.requestPermissions(activity, PERMISSIONS, REQUEST_CODE)
    }

    fun onPermissionResult(requestCode: Int, grants: IntArray) {
        if (requestCode != REQUEST_CODE) return
        pendingAccess?.success(grants.isNotEmpty() && grants.all { it == PackageManager.PERMISSION_GRANTED })
        pendingAccess = null
    }

    /** Local calendars have no sync adapter, so we act as one for them. */
    private fun asAdapter(uri: Uri, name: String): Uri = uri.buildUpon()
        .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
        .appendQueryParameter(Calendars.ACCOUNT_NAME, name)
        .appendQueryParameter(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
        .build()

    private fun ensureCalendar(name: String, id: String?): String {
        resolver.query(
            Calendars.CONTENT_URI, arrayOf(Calendars._ID),
            "${Calendars.ACCOUNT_NAME} = ? AND ${Calendars.ACCOUNT_TYPE} = ?",
            arrayOf(name, CalendarContract.ACCOUNT_TYPE_LOCAL), null,
        )?.use { c ->
            val ids = generateSequence { if (c.moveToNext()) c.getLong(0).toString() else null }.toList()
            if (id != null && id in ids) return id
            ids.firstOrNull()?.let { return it }
        }
        val values = ContentValues().apply {
            put(Calendars.ACCOUNT_NAME, name)
            put(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            put(Calendars.NAME, name)
            put(Calendars.CALENDAR_DISPLAY_NAME, name)
            put(Calendars.CALENDAR_COLOR, 0xFF2563EB.toInt())
            put(Calendars.CALENDAR_ACCESS_LEVEL, Calendars.CAL_ACCESS_OWNER)
            put(Calendars.OWNER_ACCOUNT, name)
            put(Calendars.VISIBLE, 1)
            put(Calendars.SYNC_EVENTS, 1)
            put(Calendars.CALENDAR_TIME_ZONE, TimeZone.getDefault().id)
        }
        val uri = resolver.insert(asAdapter(Calendars.CONTENT_URI, name), values)
            ?: throw IllegalStateException("Kalender konnte nicht angelegt werden")
        return ContentUris.parseId(uri).toString()
    }

    /** Returns the event id, or null if the event to update is gone (deleted by the user). */
    private fun upsert(call: MethodCall): String? {
        val calendarId = call.argument<String>("calendarId")!!.toLong()
        val id = call.argument<String>("id")?.toLong()
        val allDay = call.argument<Boolean>("allDay") == true
        val start = call.argument<Number>("start")!!.toLong()
        val end = call.argument<Number>("end")!!.toLong()
        val alarm = call.argument<Int>("alarmMinutes")
        val values = ContentValues().apply {
            put(Events.CALENDAR_ID, calendarId)
            put(Events.TITLE, call.argument<String>("title"))
            put(Events.DESCRIPTION, call.argument<String>("description"))
            put(Events.EVENT_LOCATION, call.argument<String>("location"))
            put(Events.ALL_DAY, if (allDay) 1 else 0)
            // All-day events must sit on UTC midnight.
            put(Events.DTSTART, if (allDay) utcMidnight(start) else start)
            put(Events.DTEND, if (allDay) utcMidnight(end) else end)
            put(Events.EVENT_TIMEZONE, if (allDay) "UTC" else TimeZone.getDefault().id)
            put(Events.HAS_ALARM, if (alarm != null) 1 else 0)
        }
        val eventId = if (id == null) {
            ContentUris.parseId(resolver.insert(Events.CONTENT_URI, values) ?: throw IllegalStateException("Termin konnte nicht gespeichert werden"))
        } else {
            if (!exists(id, calendarId)) return null
            resolver.update(ContentUris.withAppendedId(Events.CONTENT_URI, id), values, null, null)
            resolver.delete(Reminders.CONTENT_URI, "${Reminders.EVENT_ID} = ?", arrayOf(id.toString()))
            id
        }
        if (alarm != null) {
            resolver.insert(Reminders.CONTENT_URI, ContentValues().apply {
                put(Reminders.EVENT_ID, eventId)
                put(Reminders.MINUTES, alarm)
                put(Reminders.METHOD, Reminders.METHOD_ALERT)
            })
        }
        return eventId.toString()
    }

    private fun exists(id: Long, calendarId: Long): Boolean =
        resolver.query(
            ContentUris.withAppendedId(Events.CONTENT_URI, id), arrayOf(Events.DELETED, Events.CALENDAR_ID), null, null, null,
        )?.use { c -> c.moveToFirst() && c.getInt(0) == 0 && c.getLong(1) == calendarId } ?: false

    private fun deleteCalendar(id: String): Any? {
        resolver.query(Calendars.CONTENT_URI, arrayOf(Calendars.ACCOUNT_NAME), "${Calendars._ID} = ? AND ${Calendars.ACCOUNT_TYPE} = ?",
            arrayOf(id, CalendarContract.ACCOUNT_TYPE_LOCAL), null)?.use { c ->
            if (c.moveToFirst()) {
                val name = c.getString(0)
                resolver.delete(ContentUris.withAppendedId(asAdapter(Calendars.CONTENT_URI, name), id.toLong()), null, null)
            }
        }
        return null
    }

    private fun utcMidnight(ms: Long): Long {
        val local = Calendar.getInstance().apply { timeInMillis = ms }
        return Calendar.getInstance(TimeZone.getTimeZone("UTC")).apply {
            clear()
            set(local.get(Calendar.YEAR), local.get(Calendar.MONTH), local.get(Calendar.DAY_OF_MONTH))
        }.timeInMillis
    }

    companion object {
        private const val REQUEST_CODE = 4711
        private val PERMISSIONS = arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR)
    }
}
