package dev.nairolf.schulpult.nativepreview.platform

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import dev.nairolf.schulpult.nativepreview.CredentialVault
import dev.nairolf.schulpult.nativepreview.Lesson
import dev.nairolf.schulpult.nativepreview.PlatformHooks
import dev.nairolf.schulpult.nativepreview.R
import dev.nairolf.schulpult.nativepreview.SchoolHub
import dev.nairolf.schulpult.nativepreview.SchoolPart
import dev.nairolf.schulpult.nativepreview.SchoolSession
import dev.nairolf.schulpult.nativepreview.mondayOf
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Runs only after the user separately enables background updates. */
class SchoolSyncWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    override suspend fun doWork(): Result {
        if (!PlatformHooks.backgroundEnabled(applicationContext)) return Result.success()
        val vault = CredentialVault(applicationContext)
        val credentials = vault.load() ?: return Result.success()
        return try {
            val hub = SchoolHub.get(applicationContext)
            val session = hub.sessionFor(credentials)
            val today = LocalDate.now()
            // Vor dem Laden lesen, sonst wird neu mit neu verglichen.
            val old = PlatformHooks.cachedTimetable(applicationContext)
            val oldExams = session.items(SchoolPart.EXAMS)
            val monday = mondayOf(today)
            coroutineScope {
                launch { session.update(monday, today = today) }
                launch { session.week(monday.plusWeeks(1)) }
                launch { session.eduUpdate() }
            }
            val failed = session.store.state(session.scope, SchoolSession.weekKey(monday)).value.failure != null
            // Sign-out or opt-out while the request was in flight must not republish data.
            val current = vault.load()
            if (!PlatformHooks.backgroundEnabled(applicationContext) || current == null ||
                current.server != credentials.server || current.school != credentials.school ||
                current.username != credentials.username || current.password != credentials.password ||
                current.secret != credentials.secret || isStopped) return Result.success()
            val snapshot = PlatformHooks.snapshot(applicationContext, session, today) ?: return Result.retry()
            val settings = applicationContext.getSharedPreferences("native_settings", Context.MODE_PRIVATE)
            val summary = ChangeSummary.diff(old, snapshot, oldExams, session.items(SchoolPart.EXAMS)).only(
                settings.getBoolean("notifyCancellations", true), settings.getBoolean("notifySubstitutions", true),
                settings.getBoolean("notifyRoomChanges", true), settings.getBoolean("notifyNewExams", true))
            hub.publish(session, today)
            // Only kinds the user left on notify; a change that matches none of them stays silent (the widget still updates).
            if (!failed && !summary.isEmpty) notifyChanged(summary)
            if (failed) return Result.retry()
            hub.ahead(session)
            Result.success()
        } catch (e: CancellationException) { throw e } catch (_: Exception) { Result.retry() }
    }

    private fun notifyChanged(summary: ChangeSummary) {
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(applicationContext, android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return
        val manager = applicationContext.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, applicationContext.getString(R.string.sync_channel), NotificationManager.IMPORTANCE_DEFAULT))
        val notification = NotificationCompat.Builder(applicationContext, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_popup_sync)
            .setContentTitle(applicationContext.getString(if (summary.exams > 0 && summary.cancelled + summary.changed + summary.extra + summary.rooms == 0) R.string.sync_news_title else R.string.sync_changed_title))
            .setContentText(summary.text(PlatformHooks.wearLanguage(applicationContext) == "de").ifBlank { applicationContext.getString(R.string.sync_changed_body) })
            .setAutoCancel(true).build()
        manager.notify(7301, notification)
    }
    companion object {
        private const val CHANNEL = "school_changes"
        fun payload(lessons: List<Lesson>, includePast: Boolean = false, today: LocalDate = LocalDate.now()): JSONObject {
            val dayFormat = DateTimeFormatter.BASIC_ISO_DATE
            fun date(value: Int): LocalDate? = runCatching { LocalDate.parse(value.toString(), dayFormat) }.getOrNull()
            fun time(value: Int): LocalTime? = runCatching { LocalTime.of(value / 100, value % 100) }.getOrNull()
            val groups = lessons.groupBy { date(it.date) }.filterKeys { it != null && (includePast || !it.isBefore(today)) }.toSortedMap(compareBy { it })
            val days = JSONArray()
            groups.entries.take(if (includePast) 14 else 5).forEach { (day, rows) ->
                val date = day ?: return@forEach
                val items = JSONArray()
                rows.sortedBy { it.start }.distinctBy { Triple(it.start, it.subject, it.status == "cancelled") }.forEach { lesson ->
                    val start = time(lesson.start) ?: return@forEach
                    val end = time(lesson.end) ?: return@forEach
                    if (end <= start) return@forEach
                    items.put(JSONObject().put("s", LocalDateTime.of(date, start).toString()).put("e", LocalDateTime.of(date, end).toString())
                        .put("sub", lesson.subject).put("name", lesson.longName).put("room", lesson.room).put("teacher", lesson.teacher).put("st", lesson.status))
                }
                days.put(JSONObject().put("date", date.toString()).put("lessons", items))
            }
            return JSONObject().put("v", 1).put("at", LocalDateTime.now().toString()).put("lang", if (Locale.getDefault().language == "de") "de" else "en").put("days", days)
        }
    }
}
