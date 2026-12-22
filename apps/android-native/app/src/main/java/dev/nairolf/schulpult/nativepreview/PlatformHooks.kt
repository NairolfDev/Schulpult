package dev.nairolf.schulpult.nativepreview

import android.content.Context
import android.content.Intent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import dev.nairolf.schulpult.nativepreview.platform.TimetableWidget
import dev.nairolf.schulpult.nativepreview.platform.NowNextWidget
import dev.nairolf.schulpult.nativepreview.platform.WeeklyWidget
import dev.nairolf.schulpult.nativepreview.platform.AgendaWidget
import dev.nairolf.schulpult.nativepreview.platform.AbsenceWidget
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import kotlinx.coroutines.suspendCancellableCoroutine
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** Phone-side platform actions. Only publish data from a successful school fetch. */
object PlatformHooks {
    const val WEAR_PATH = "/schulpult-native/timetable"
    private const val PREFERENCES = "timetable_widget"
    private const val SNAPSHOT = "snapshot"

    /** Saves the last fetched v1 snapshot for the widget and sends the same data to Wear OS. */
    suspend fun publishTimetable(context: Context, snapshot: JSONObject, weekly: JSONObject) {
        require(snapshot.optInt("v") == 1 && snapshot.optJSONArray("days") != null) { "Expected Wear timetable v1" }
        WearExtras.carryOver(cachedTimetable(context), snapshot, LocalDate.now())
        if (snapshot.isNull("due")) snapshot.remove("due")
        val encoded = snapshot.toString()
        require(encoded.toByteArray(Charsets.UTF_8).size < 90_000) { "Wear payload is too large" }
        val app = context.applicationContext
        app.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().putString(SNAPSHOT, encoded).putString("weekly", weekly.toString()).apply()
        refreshWidgets(app)
        // The device option only stops the watch transfer; phone widgets keep working.
        if (wearTransferEnabled(app)) sendToWear(app, snapshot)
    }

    /** Kopie der Nachricht mit dem Look; der gespeicherte Stand auf dem Handy bleibt ohne ihn. */
    internal fun withLook(payload: JSONObject, look: Look): JSONObject = JSONObject(payload.toString()).put("look", look.key)

    /** Jede Nachricht an die Uhr trägt den gewählten Look; ältere Uhren überlesen das Feld. */
    private suspend fun sendToWear(app: Context, payload: JSONObject) {
        val encoded = withLook(payload, UiPrefs.savedLook(app)).toString()
        val request = PutDataMapRequest.create(WEAR_PATH).apply {
            dataMap.putString("payload", encoded)
        }.asPutDataRequest().setUrgent()
        suspendCancellableCoroutine<Unit> { continuation ->
            Wearable.getDataClient(app).putDataItem(request)
                .addOnSuccessListener { if (continuation.isActive) continuation.resume(Unit) }
                .addOnFailureListener { error -> if (continuation.isActive) continuation.resumeWithException(error) }
        }
    }

    /** Device option (not part of the cloud sync): send data to the watch. On by default. */
    fun wearTransferEnabled(context: Context): Boolean = context.applicationContext
        .getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getBoolean("wear_transfer", true)

    /** Off replaces the watch copy with an empty payload the watch reports as "turned off"; on sends the saved snapshot again. Silent without a watch. */
    suspend fun setWearTransfer(context: Context, enabled: Boolean) {
        val app = context.applicationContext
        app.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().putBoolean("wear_transfer", enabled).commit()
        try {
            if (!enabled) {
                sendToWear(app, emptyWearPayload(wearLanguage(app), java.time.LocalDateTime.now(), off = true))
            } else {
                val snapshot = cachedTimetable(app) ?: return
                publishTimetable(app, snapshot, cachedWeeklyTimetable(app) ?: return)
            }
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            // The option is saved; the watch catches up at the next sync.
        }
    }

    /** A newer, empty v1 payload. With [off] the watch shows that the transfer is turned off on the phone. */
    internal fun emptyWearPayload(language: String, at: java.time.LocalDateTime, off: Boolean, signedOut: Boolean = false): JSONObject =
        JSONObject().put("v", 1).put("at", at.toString()).put("lang", language).put("days", org.json.JSONArray())
            .also { if (off) it.put("off", 1); if (signedOut) it.put("out", 1) }

    /** Sets or removes ("null") the watch extras "due" and "abs" and resends the saved snapshot. Silent without a watch or snapshot. */
    suspend fun updateWearExtras(context: Context, key: String, value: JSONObject?) {
        try {
            val app = context.applicationContext
            val snapshot = cachedTimetable(app) ?: return
            if (value == null) snapshot.remove(key) else snapshot.put(key, value)
            // Replace the stored copy so the carry-over cannot bring a removed value back.
            val weekly = cachedWeeklyTimetable(app) ?: return
            app.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().putString(SNAPSHOT, snapshot.toString()).apply()
            publishTimetable(app, snapshot, weekly)
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            // The phone copy is saved; the watch catches up at the next sync.
        }
    }

    /** Payload for widgets and watch from the stored data only; "at" is the time of the shown timetable. Null without a timetable. */
    internal fun snapshot(context: Context, session: SchoolSession, today: LocalDate = LocalDate.now()): JSONObject? {
        val app = context.applicationContext
        val (current, at) = session.lessons(mondayOf(today)) ?: return null
        val following = session.lessons(mondayOf(today).plusWeeks(1))?.first.orEmpty()
        val snapshot = buildWearPayload(current + following, session.items(SchoolPart.EXAMS), wearLanguage(app), today).put("at", localTime(at))
        val limit = app.getSharedPreferences("native_settings", Context.MODE_PRIVATE).getInt("absenceThresholdHours:${ProfileBook.idOf(session.credentials)}", 32)
        val calendar = ModuleSnapshots.read(session.store, session.scope, "absence_calendar")?.optJSONArray("items")?.optJSONObject(0)
        WearExtras.absenceJson(session.items(SchoolPart.ABSENCES), calendar, limit, today)?.let { snapshot.put("abs", it) }
        // Verbunden und nichts offen: ausdrücklich leer, sonst bliebe die alte Frist stehen.
        session.edu?.takeIf { session.deadlineState(it).hasContent }?.let {
            snapshot.put("due", WearExtras.openDeadlines(it, java.time.Instant.now()).firstOrNull()?.let(WearExtras::dueJson) ?: JSONObject.NULL)
        }
        return snapshot
    }
    private fun localTime(at: java.time.Instant) = java.time.LocalDateTime.ofInstant(at, java.time.ZoneId.systemDefault()).truncatedTo(java.time.temporal.ChronoUnit.SECONDS).toString()

    /** Zeit eines Standes für Widgets in der Zeitzone des Geräts; versteht UTC-Zeitpunkte und Ortszeiten. Null, wenn unlesbar. */
    internal fun widgetTime(at: String, locale: java.util.Locale, zone: java.time.ZoneId = java.time.ZoneId.systemDefault()): String? {
        val local = runCatching { java.time.Instant.parse(at).atZone(zone).toLocalDateTime() }.getOrNull()
            ?: runCatching { java.time.LocalDateTime.parse(at) }.getOrNull() ?: return null
        return DateTimeFormatter.ofLocalizedDateTime(java.time.format.FormatStyle.SHORT).withLocale(locale).format(local)
    }

    /** Nach einem Wechsel des Looks: Widgets neu zeichnen und der Uhr den gespeicherten Stand mit dem neuen Look schicken. */
    suspend fun lookChanged(context: Context) {
        val app = context.applicationContext
        refreshWidgets(app)
        try {
            if (wearTransferEnabled(app)) sendToWear(app, cachedTimetable(app) ?: return)
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            // Keine Uhr erreichbar: Der nächste Abgleich bringt den Look mit.
        }
    }

    /** Refreshes local widget views without claiming that a network fetch occurred. */
    fun refreshWidgets(context: Context) {
        val app = context.applicationContext
        val manager = AppWidgetManager.getInstance(app)
        listOf(TimetableWidget::class.java, NowNextWidget::class.java, WeeklyWidget::class.java, AgendaWidget::class.java, AbsenceWidget::class.java).forEach { provider ->
            val ids = manager.getAppWidgetIds(ComponentName(app, provider))
            // Listen in Widgets laden ihre Zeilen nur auf diese Meldung hin neu.
            if (ids.isNotEmpty()) manager.notifyAppWidgetViewDataChanged(ids, dev.nairolf.schulpult.nativepreview.R.id.widget_list)
            if (ids.isNotEmpty()) app.sendBroadcast(Intent(app, provider).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            })
        }
    }

    /** Removes cached school data from this device on sign-out. */
    fun clearTimetable(context: Context) {
        context.applicationContext.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().remove(SNAPSHOT).remove("weekly").apply()
        refreshWidgets(context)
    }

    /** Replaces the watch copy with an empty, newer payload carrying the own sign-out marker "out":1 (sign-out and profile change). */
    suspend fun clearWearTimetable(context: Context) {
        val app = context.applicationContext
        sendToWear(app, emptyWearPayload(wearLanguage(app), java.time.LocalDateTime.now(), off = false, signedOut = true))
    }

    /** Build the same v1 payload for foreground and background fetches. */
    fun buildWearPayload(lessons: List<Lesson>, exams: JSONArray?, language: String, today: LocalDate = LocalDate.now()): JSONObject {
        val snapshot = dev.nairolf.schulpult.nativepreview.platform.SchoolSyncWorker.payload(lessons, today = today)
            .put("lang", language)
        upcomingWearExam(exams, today)?.let { snapshot.put("exam", it) }
        return snapshot
    }

    internal fun upcomingWearExam(exams: JSONArray?, today: LocalDate): JSONObject? {
        if (exams == null) return null
        return (0 until exams.length()).mapNotNull { exams.optJSONObject(it) }.mapNotNull { row ->
            val dateNumber = row.optInt("date", row.optInt("examDate"))
            val date = runCatching { LocalDate.parse(dateNumber.toString(), DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull()
                ?.takeUnless { it.isBefore(today) } ?: return@mapNotNull null
            val subject = when (val value = row.opt("subject")) {
                is JSONObject -> value.optString("name").ifBlank { value.optString("longName") }
                is String -> value
                else -> ""
            }
            val title = row.optString("name").ifBlank { row.optString("examType") }
            if (subject.isBlank() && title.isBlank()) return@mapNotNull null
            Triple(date, row.optInt("startTime"), JSONObject().put("date", date.toString()).put("sub", subject).put("title", title))
        }.minWithOrNull(compareBy({ it.first }, { it.second }))?.third
    }

    internal fun wearLanguage(context: Context): String {
        val settings = context.getSharedPreferences("native_settings", Context.MODE_PRIVATE)
        return when (settings.getString("language", "de")) {
            "en" -> "en"
            "system" -> if (context.resources.configuration.locales[0].language == "en") "en" else "de"
            else -> "de"
        }
    }

    fun buildWeeklyPayload(lessons: List<Lesson>, at: String): JSONObject =
        dev.nairolf.schulpult.nativepreview.platform.SchoolSyncWorker.payload(lessons, includePast = true).put("at", at).put("week", java.time.LocalDate.now().with(java.time.temporal.TemporalAdjusters.previousOrSame(java.time.DayOfWeek.MONDAY)).toString())

    internal fun cachedWeeklyTimetable(context: Context): JSONObject? = try {
        context.applicationContext.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .getString("weekly", null)?.let(::JSONObject)
    } catch (_: Exception) { null }

    /** Call only after the user explicitly enables background synchronization. */
    fun scheduleSync(context: Context) {
        val app = context.applicationContext
        require(CredentialVault(app).load() != null) { "A saved sign-in is required" }
        app.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().putBoolean("background_enabled", true).commit()
        val constraints = androidx.work.Constraints.Builder().setRequiredNetworkType(androidx.work.NetworkType.CONNECTED).build()
        val request = androidx.work.PeriodicWorkRequestBuilder<dev.nairolf.schulpult.nativepreview.platform.SchoolSyncWorker>(2, java.util.concurrent.TimeUnit.HOURS)
            .setConstraints(constraints).build()
        androidx.work.WorkManager.getInstance(app).enqueueUniquePeriodicWork("school_timetable_sync", androidx.work.ExistingPeriodicWorkPolicy.UPDATE, request)
    }

    fun cancelSync(context: Context) {
        val app = context.applicationContext
        app.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().putBoolean("background_enabled", false).commit()
        androidx.work.WorkManager.getInstance(app).cancelUniqueWork("school_timetable_sync")
    }

    fun backgroundEnabled(context: Context): Boolean = context.applicationContext
        .getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getBoolean("background_enabled", false)

    internal fun cachedTimetable(context: Context): JSONObject? = try {
        context.applicationContext.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .getString(SNAPSHOT, null)?.let(::JSONObject)
    } catch (_: Exception) { null }
}
