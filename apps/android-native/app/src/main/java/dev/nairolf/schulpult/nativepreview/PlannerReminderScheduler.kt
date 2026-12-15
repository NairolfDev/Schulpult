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
import java.util.UUID
import org.json.JSONArray
import org.json.JSONObject

/** Local alarms for the currently authenticated school profile. */
internal object PlannerReminderScheduler {
    private const val PREFS = "planner_reminders"
    private const val PENDING = "pending"
    private const val GENERATION = "generation"
    const val OPEN_PLANNER = "dev.nairolf.schulpult.nativepreview.OPEN_PLANNER"
    const val OPEN_ABSENCES = "dev.nairolf.schulpult.nativepreview.OPEN_ABSENCES"
    const val OPEN_EDUVIDUAL = "dev.nairolf.schulpult.nativepreview.OPEN_EDUVIDUAL"
    /** Eduvidual reminders carry the assignment so a tap opens it directly. */
    const val EXTRA_ASSIGNMENT = "edu_assignment"
    const val EXTRA_COURSE = "edu_course"
    const val EXTRA_EXPORT = "open_export"
    private const val ACTION = "dev.nairolf.schulpult.nativepreview.PLANNER_REMINDER"
    private const val CHANNEL = "units_planner_reminders"
    private const val TAG = "planner_reminder:"
    private const val FLAGS = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT

    /** Where a tap on a reminder of this kind (enum name, any case) leads. */
    fun openAction(kind: String) = when (kind.lowercase()) { "excuse" -> OPEN_ABSENCES; "edu" -> OPEN_EDUVIDUAL; else -> OPEN_PLANNER }

    fun scheduledCount(context: Context): Int = pending(context).count { key ->
        PendingIntent.getBroadcast(context, 0, alarmIntent(context, key), FLAGS or PendingIntent.FLAG_NO_CREATE) != null
    }

    fun sendTest(context: Context, english: Boolean): Boolean {
        if (!canNotify(context)) return false
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL,
            if (english) "Planner reminders" else "Planer-Erinnerungen", NotificationManager.IMPORTANCE_DEFAULT))
        val note = NotificationCompat.Builder(context, CHANNEL).setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(if (english) "Test reminder" else "Test-Erinnerung")
            .setContentText(if (english) "Schulpult can display a notification." else "Schulpult kann eine Mitteilung anzeigen.")
            .setAutoCancel(true).build()
        return try { manager.notify(TAG + "test", 0, note); true } catch (_: SecurityException) { false }
    }

    @Synchronized fun reschedule(context: Context, input: PlannerReminders.Input, account: Credentials) {
        clearAlarms(context)
        ReminderRestore.clear(context, "planner")
        if (!canNotify(context)) return
        val alarms = context.getSystemService(AlarmManager::class.java)
        val plan = PlannerReminders.plan(input)
        val generation = UUID.randomUUID().toString()
        // Persist membership before registration so a near-future alarm cannot race delivery.
        if (!prefs(context).edit().putStringSet(PENDING, plan.map { it.id.toString() }.toSet())
                .putString(GENERATION, generation).commit()) return
        val saved = JSONArray()
        plan.forEach { reminder ->
            saved.put(JSONObject().put("id", reminder.id.toString()).put("at", reminder.at.toEpochMilli())
                .put("title", reminder.title).put("body", reminder.body).put("english", input.english)
                .put("kind", reminder.kind.name).put("assignment", reminder.assignment).put("course", reminder.course))
            val intent = alarmIntent(context, reminder.id.toString())
                .putExtra("title", reminder.title).putExtra("body", reminder.body)
                .putExtra(GENERATION, generation).putExtra("english", input.english)
                .putExtra("kind", reminder.kind.name)
                .putExtra("at", reminder.at.toEpochMilli())
                .putExtra(EXTRA_ASSIGNMENT, reminder.assignment).putExtra(EXTRA_COURSE, reminder.course)
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.at.toEpochMilli(), PendingIntent.getBroadcast(context, 0, intent, FLAGS))
        }
        ReminderRestore.save(context, "planner", account, saved)
    }
    @Synchronized fun restore(context: Context) {
        if (!canNotify(context)) return
        val entries = ReminderRestore.load(context, "planner") ?: return
        val generation = prefs(context).getString(GENERATION, null) ?: return
        val members = pending(context)
        val settings = context.getSharedPreferences("native_settings", Context.MODE_PRIVATE)
        val alarms = context.getSystemService(AlarmManager::class.java)
        val now = System.currentTimeMillis()
        for (i in 0 until entries.length()) {
            val row = entries.optJSONObject(i) ?: continue
            val key = row.optString("id")
            val at = row.optLong("at")
            val kind = row.optString("kind").lowercase()
            if (kind !in setOf("briefing", "exam", "homework", "todo", "excuse", "edu")) continue
            val setting = when (kind) { "exam" -> "exams"; "todo" -> "todos"; else -> kind }
            if (!ReminderRestorePolicy.eligible(settings.getBoolean("plannerReminder_$setting", false), key in members, at, now)) continue
            val intent = alarmIntent(context, key).putExtra("title", row.optString("title"))
                .putExtra("body", row.optString("body")).putExtra(GENERATION, generation)
                .putExtra("english", row.optBoolean("english")).putExtra("kind", kind).putExtra("at", at)
                .putExtra(EXTRA_ASSIGNMENT, row.optLong("assignment")).putExtra(EXTRA_COURSE, row.optLong("course"))
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, PendingIntent.getBroadcast(context, 0, intent, FLAGS))
        }
    }
    @Synchronized fun clear(context: Context) {
        clearAlarms(context)
        ReminderRestore.clear(context, "planner")
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.activeNotifications.filter { it.tag?.startsWith(TAG) == true }.forEach { manager.cancel(it.tag, it.id) }
    }
    @Synchronized fun deliver(context: Context, intent: Intent) {
        if (intent.action != ACTION) return
        val key = intent.data?.lastPathSegment ?: return
        val generation = intent.getStringExtra(GENERATION) ?: return
        if (prefs(context).getString(GENERATION, null) != generation) return
        val pending = pending(context)
        if (key !in pending) return
        prefs(context).edit().putStringSet(PENDING, pending - key).apply()
        if (!canNotify(context)) return
        // Avoid surfacing obsolete alarms after prolonged shutdown or doze.
        val at = intent.getLongExtra("at", 0)
        if (at <= 0 || System.currentTimeMillis() - at > 24 * 60 * 60 * 1000L) return
        val title = intent.getStringExtra("title") ?: return
        val body = intent.getStringExtra("body").orEmpty()
        val english = intent.getBooleanExtra("english", false)
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, if (english) "Planner reminders" else "Planer-Erinnerungen", NotificationManager.IMPORTANCE_DEFAULT))
        val open = Intent(context, MainActivity::class.java).setAction(openAction(intent.getStringExtra("kind") ?: if (intent.getBooleanExtra("absence", false)) "excuse" else ""))
            .putExtra(EXTRA_ASSIGNMENT, intent.getLongExtra(EXTRA_ASSIGNMENT, 0)).putExtra(EXTRA_COURSE, intent.getLongExtra(EXTRA_COURSE, 0))
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val activity = PendingIntent.getActivity(context, key.toIntOrNull() ?: return, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notification = NotificationCompat.Builder(context, CHANNEL).setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title).setContentText(body).setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setCategory(NotificationCompat.CATEGORY_REMINDER).setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setContentIntent(activity).setAutoCancel(true).build()
        try { manager.notify(TAG + key, 0, notification) } catch (_: SecurityException) { }
    }
    private fun clearAlarms(context: Context) {
        val alarms = context.getSystemService(AlarmManager::class.java)
        pending(context).forEach { key ->
            PendingIntent.getBroadcast(context, 0, alarmIntent(context, key), FLAGS or PendingIntent.FLAG_NO_CREATE)?.let { alarms.cancel(it); it.cancel() }
        }
        prefs(context).edit().remove(PENDING).remove(GENERATION).commit()
    }
    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun pending(context: Context) = prefs(context).getStringSet(PENDING, emptySet()).orEmpty().toSet()
    private fun canNotify(context: Context) = (Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) && context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()
    private fun alarmIntent(context: Context, key: String) = Intent(context, PlannerReminderReceiver::class.java).setAction(ACTION).setData(Uri.Builder().scheme("units").authority("planner-reminder").appendPath(key).build())
}
class PlannerReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = PlannerReminderScheduler.deliver(context, intent)
}
