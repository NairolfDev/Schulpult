package dev.nairolf.schulpult.nativepreview

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** Session-only updates: no alarms, services or network requests are scheduled. */
object LessonNotification {
    private const val CHANNEL = "running_lesson"
    private const val ID = 7302
    private const val PREFS = "running_lesson"
    fun enabled(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean("enabled", false)
    fun setEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean("enabled", enabled).apply()
        if (!enabled) clear(context)
    }
    fun clear(context: Context) = context.getSystemService(NotificationManager::class.java).cancel(ID)

    data class Period(val lesson: Lesson, val start: LocalDateTime, val end: LocalDateTime)
    fun periods(lessons: List<Lesson>): List<Period> = lessons.mapNotNull { lesson ->
        if (lesson.status == "cancelled") return@mapNotNull null
        runCatching {
            val day = LocalDate.parse(lesson.date.toString(), DateTimeFormatter.BASIC_ISO_DATE)
            val start = day.atTime(lesson.start / 100, lesson.start % 100)
            val end = day.atTime(lesson.end / 100, lesson.end % 100)
            if (end.isAfter(start)) Period(lesson, start, end) else null
        }.getOrNull()
    }.sortedBy { it.start }

    fun update(context: Context, lessons: List<Lesson>, english: Boolean, now: LocalDateTime = LocalDateTime.now()): Long {
        val periods = periods(lessons)
        val current = periods.firstOrNull { !now.isBefore(it.start) && now.isBefore(it.end) }
        val nextBoundary = periods.flatMap { listOf(it.start, it.end) }.filter { it.isAfter(now) }.minOrNull()
        val delay = nextBoundary?.let { java.time.Duration.between(now, it).toMillis().coerceAtLeast(1000) } ?: 86_400_000L
        if (current == null || !enabled(context) || (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)) {
            clear(context)
            return delay
        }
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, if (english) "Current lesson" else "Aktuelle Stunde", NotificationManager.IMPORTANCE_LOW))
        val endMillis = current.end.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        val next = periods.firstOrNull { !it.start.isBefore(current.end) && it.start.toLocalDate() == current.start.toLocalDate() }
        val endText = current.end.format(DateTimeFormatter.ofPattern("HH:mm"))
        val nextText = next?.let { " · " + (if (english) "Next: " else "Danach: ") + it.lesson.subject.ifBlank { it.lesson.longName } }
        val intent = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notification = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(current.lesson.subject.ifBlank { current.lesson.longName })
            .setContentText((if (english) "Ends at " else "Endet um ") + endText + nextText.orEmpty())
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setWhen(endMillis).setShowWhen(true).setUsesChronometer(true).setChronometerCountDown(true)
            .setTimeoutAfter((endMillis - System.currentTimeMillis()).coerceAtLeast(1))
            .setOnlyAlertOnce(true).setContentIntent(intent).build()
        manager.notify(ID, notification)
        return delay
    }
}
