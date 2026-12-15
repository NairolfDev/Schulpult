package dev.nairolf.schulpult.nativepreview

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.time.ZonedDateTime
import java.util.UUID
import org.json.JSONArray
import org.json.JSONObject

internal object NextLessonReminderScheduler {
    const val OPEN_TIMETABLE = "dev.nairolf.schulpult.nativepreview.OPEN_TIMETABLE"
    private const val CHANNEL = "units_lessons"
    private const val PREFS = "next_lesson_reminders"
    private const val ENABLED = "enabled"
    private const val PENDING = "pending"
    private const val TAG = "next_lesson_reminder:"
    private const val NOTIFICATION_ID = 7303
    private const val ACTION = "dev.nairolf.schulpult.nativepreview.NEXT_LESSON_REMINDER"
    private const val ALARM_FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT

    fun enabled(context: Context): Boolean = prefs(context).getBoolean(ENABLED, false)

    @Synchronized
    fun setEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(ENABLED, enabled).apply()
        if (!enabled) clear(context)
    }

    @Synchronized
    fun reschedule(
        context: Context,
        lessons: List<Lesson>,
        english: Boolean,
        leadMinutes: Int = NextLessonReminderPlanner.DEFAULT_LEAD_MINUTES,
        account: Credentials,
    ) {
        if (!enabled(context) || !canNotify(context)) {
            clear(context)
            return
        }

        val plan = NextLessonReminderPlanner.plan(lessons, ZonedDateTime.now(), english, leadMinutes)
            .associateBy { reminder ->
                val identity = listOf(reminder.lessonId, reminder.at, reminder.startsAt, reminder.title, reminder.body)
                    .joinToString("\u0000")
                UUID.nameUUIDFromBytes(identity.toByteArray()).toString()
            }
        val alarms = context.getSystemService(AlarmManager::class.java)
        val old = pending(context)
        for (key in old - plan.keys) cancel(context, alarms, key)
        val saved = JSONArray()
        for ((key, reminder) in plan) {
            saved.put(JSONObject().put("id", key).put("at", reminder.at.toEpochMilli()).put("startsAt", reminder.startsAt.toEpochMilli())
                .put("title", reminder.title).put("body", reminder.body).put("english", english))
            if (key in old && existingAlarm(context, key) != null) continue
            val intent = alarmIntent(context, key)
                .putExtra("title", reminder.title)
                .putExtra("body", reminder.body)
                .putExtra("english", english)
                .putExtra("startsAt", reminder.startsAt.toEpochMilli())
            val alarm = PendingIntent.getBroadcast(context, 0, intent, ALARM_FLAGS)
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.at.toEpochMilli(), alarm)
        }
        prefs(context).edit().putStringSet(PENDING, plan.keys.toSet()).commit()
        ReminderRestore.save(context, "lesson", account, saved)
    }

    @Synchronized
    fun restore(context: Context) {
        if (!enabled(context) || !canNotify(context)) return
        val entries = ReminderRestore.load(context, "lesson") ?: return
        val members = pending(context)
        val alarms = context.getSystemService(AlarmManager::class.java)
        val now = System.currentTimeMillis()
        for (i in 0 until entries.length()) {
            val row = entries.optJSONObject(i) ?: continue
            val key = row.optString("id")
            val at = row.optLong("at")
            val startsAt = row.optLong("startsAt")
            if (!ReminderRestorePolicy.eligible(true, key in members, at, now, startsAt)) continue
            val intent = alarmIntent(context, key).putExtra("title", row.optString("title"))
                .putExtra("body", row.optString("body")).putExtra("english", row.optBoolean("english"))
                .putExtra("startsAt", startsAt)
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, PendingIntent.getBroadcast(context, 0, intent, ALARM_FLAGS))
        }
    }

    @Synchronized
    fun clear(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        for (key in pending(context)) cancel(context, alarms, key)
        prefs(context).edit().remove(PENDING).apply()
        ReminderRestore.clear(context, "lesson")
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.activeNotifications.filter { it.tag?.startsWith(TAG) == true }.forEach {
            manager.cancel(it.tag, it.id)
        }
    }

    @Synchronized
    fun deliver(context: Context, intent: Intent) {
        if (intent.action != ACTION) return
        val key = intent.data?.lastPathSegment ?: return
        val pending = pending(context)
        if (key !in pending) return
        prefs(context).edit().putStringSet(PENDING, pending - key).apply()
        if (!enabled(context) || !canNotify(context)) return
        if (System.currentTimeMillis() >= intent.getLongExtra("startsAt", 0)) return
        val title = intent.getStringExtra("title") ?: return
        val body = intent.getStringExtra("body").orEmpty()
        val english = intent.getBooleanExtra("english", false)
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, if (english) "Upcoming lesson" else "Nächste Stunde", NotificationManager.IMPORTANCE_HIGH),
        )
        val openApp = PendingIntent.getActivity(
            context,
            NOTIFICATION_ID,
            Intent(context, MainActivity::class.java)
                .setAction(OPEN_TIMETABLE)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setContentIntent(openApp)
            .setAutoCancel(true)
            .build()
        try {
            manager.notify(TAG + key, NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Permission may have been revoked after checking it above.
        }
    }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun pending(context: Context): Set<String> = prefs(context).getStringSet(PENDING, emptySet()).orEmpty()

    private fun canNotify(context: Context): Boolean =
        (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED) && context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    private fun alarmIntent(context: Context, key: String) = Intent(context, NextLessonReminderReceiver::class.java)
        .setAction(ACTION)
        .setData(Uri.Builder().scheme("units").authority("next-lesson").appendPath(key).build())

    private fun existingAlarm(context: Context, key: String): PendingIntent? =
        PendingIntent.getBroadcast(context, 0, alarmIntent(context, key), ALARM_FLAGS or PendingIntent.FLAG_NO_CREATE)

    private fun cancel(context: Context, alarms: AlarmManager, key: String) {
        val alarm = existingAlarm(context, key) ?: return
        alarms.cancel(alarm)
        alarm.cancel()
    }
}

class NextLessonReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = NextLessonReminderScheduler.deliver(context, intent)
}
