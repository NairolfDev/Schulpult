package dev.nairolf.schulpult.nativepreview.wear

import android.content.Context
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** One lesson of the payload, with epoch milliseconds for start and end. */
data class WearLesson(
    val start: Long,
    val end: Long,
    val subject: String,
    val name: String,
    val room: String,
    val state: String,
    val color: Int?,
    val teacher: String = "",
) {
    val cancelled get() = state == "cancelled"
    val label get() = name.ifEmpty { subject }

    fun progressAt(now: Long): Float = if (end > start) {
        ((now - start).toDouble() / (end - start)).coerceIn(0.0, 1.0).toFloat()
    } else 0f
}

data class WearExam(val day: LocalDate, val subject: String, val title: String)

data class WearAbsence(val hours: Int, val threshold: Int)

/** What the app, the tile and the complication tell about the data they show. */
enum class WearStatus { CURRENT, STALE, TRANSFER_OFF, PHONE_OFFLINE }

/** Current and next lesson at one moment. */
data class WearNow(val current: WearLesson?, val next: WearLesson?)

/**
 * The timetable snapshot the phone sends (see packages/units_watch_payload).
 * The watch app keeps it in private preferences, where the tile
 * and the complication can read it independently.
 */
class WearPayload(
    val generatedAt: String,
    val language: String,
    val lessons: List<WearLesson>,
    private val zone: ZoneId = ZoneId.systemDefault(),
    val exam: WearExam? = null,
    val deadline: WearExam? = null,
    val absence: WearAbsence? = null,
    /** The phone turned the transfer off: the watch holds no timetable and says so. */
    val transferOff: Boolean = false,
    /** The phone signed out or switched profile ("out":1). Older payloads lack the field and stay valid. */
    val signedOut: Boolean = false,
) {
    val texts get() = WearTexts(language)

    /** Lessons that take place (not cancelled), sorted by start. */
    private val active = lessons.filter { !it.cancelled }

    fun at(time: Long): WearNow = WearNow(
        current = active.firstOrNull { it.start <= time && it.end > time },
        next = active.firstOrNull { it.start > time },
    )

    /** Times after [time] at which [at] changes, at most [limit]. */
    fun boundariesAfter(time: Long, limit: Int): List<Long> =
        active.flatMap { listOf(it.start, it.end) }
            .filter { it > time }
            .distinct()
            .sorted()
            .take(limit)

    /** One status for every surface, so the app, tile and complication never disagree. */
    fun status(now: Long, phoneConnected: Boolean? = null): WearStatus = when {
        transferOff -> WearStatus.TRANSFER_OFF
        phoneConnected == false -> WearStatus.PHONE_OFFLINE
        isStale(now) -> WearStatus.STALE
        else -> WearStatus.CURRENT
    }

    /**
     * The phone sends the "out" marker on sign-out or profile change (see PlatformHooks.clearWearTimetable).
     * Legacy payloads without the marker: an empty snapshot counts as cleared, too (reads "open the phone").
     */
    val isCleared get() = signedOut || !transferOff && lessons.isEmpty() && exam == null && deadline == null && absence == null

    fun isToday(epoch: Long, now: Long): Boolean = day(epoch) == day(now)
    fun isStale(now: Long): Boolean = epoch(generatedAt, zone)?.let { now - it >= 36 * 3_600_000L } ?: true

    fun day(epoch: Long): LocalDate = Instant.ofEpochMilli(epoch).atZone(zone).toLocalDate()

    fun time(epoch: Long): String =
        Instant.ofEpochMilli(epoch).atZone(zone).toLocalTime().format(TIME)

    companion object {
        /** Private file shared by the app, tile and complication. */
        const val PREFS = "schulpult_wear_native"
        const val KEY = "timetable_payload"
        const val LINK = "phone_connected"
        private val TIME = DateTimeFormatter.ofPattern("HH:mm")

        /** Uhrzeit für die Kopfzeile. */
        fun clock(now: Long, @Suppress("UNUSED_PARAMETER") language: String, zone: ZoneId = ZoneId.systemDefault()): String =
            Instant.ofEpochMilli(now).atZone(zone).toLocalTime().format(TIME)

        /** Phone connection as last seen via NodeClient; null if never checked. */
        fun phoneConnected(context: Context): Boolean? =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).takeIf { it.contains(LINK) }?.getBoolean(LINK, false)

        fun load(context: Context): WearPayload? =
            parse(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null))

        fun parse(text: String?, zone: ZoneId = ZoneId.systemDefault()): WearPayload? {
            if (text.isNullOrEmpty()) return null
            return try {
                val json = JSONObject(text)
                val version = json.optInt("v", 0)
                if (version < 1 || version > 1) return null
                LocalDateTime.parse(json.getString("at"))
                val lessons = mutableListOf<WearLesson>()
                val days = json.getJSONArray("days")
                for (d in 0 until days.length()) {
                    val day = days.getJSONObject(d)
                    LocalDate.parse(day.getString("date"))
                    val list = day.getJSONArray("lessons")
                    for (i in 0 until list.length()) {
                        val l = list.getJSONObject(i)
                        val start = epoch(l.optString("s"), zone) ?: return null
                        val end = epoch(l.optString("e"), zone) ?: return null
                        if (end <= start) return null
                        lessons += WearLesson(
                            start = start,
                            end = end,
                            subject = l.optString("sub"),
                            name = l.optString("name"),
                            room = l.optString("room"),
                            state = l.optString("st", "normal"),
                            color = if (l.has("c")) l.optLong("c").toInt() else null,
                            teacher = l.optString("teacher"),
                        )
                    }
                }
                lessons.sortBy { it.start }
                WearPayload(
                    generatedAt = json.optString("at"),
                    language = if (json.optString("lang") == "en") "en" else "de",
                    lessons = lessons,
                    zone = zone,
                    exam = dateItem(json.optJSONObject("exam")),
                    deadline = dateItem(json.optJSONObject("due")),
                    absence = json.optJSONObject("abs")?.let {
                        val hours = it.optInt("h", -1)
                        val limit = it.optInt("max", -1)
                        if (hours >= 0 && limit > 0) WearAbsence(hours, limit) else null
                    },
                    transferOff = json.optInt("off", 0) == 1,
                    signedOut = json.optInt("out", 0) == 1,
                )
            } catch (e: Exception) {
                null
            }
        }

        /** Older data never replaces newer data, except over the "transfer off" marker: switching it on again resends a saved snapshot. */
        fun accepts(current: WearPayload?, incoming: WearPayload): Boolean {
            val newAt = try { LocalDateTime.parse(incoming.generatedAt) } catch (_: Exception) { return false }
            if (current == null || current.transferOff) return true
            val oldAt = try { LocalDateTime.parse(current.generatedAt) } catch (_: Exception) { return true }
            return !newAt.isBefore(oldAt)
        }

        private fun dateItem(row: JSONObject?): WearExam? {
            if (row == null) return null
            val date = runCatching { LocalDate.parse(row.optString("date")) }.getOrNull() ?: return null
            val subject = row.optString("sub")
            val title = row.optString("title")
            return if (subject.isNotBlank() || title.isNotBlank()) WearExam(date, subject, title) else null
        }

        private fun epoch(text: String, zone: ZoneId): Long? = try {
            LocalDateTime.parse(text).atZone(zone).toInstant().toEpochMilli()
        } catch (e: Exception) {
            null
        }
    }
}

/** The few texts of the tile and the complication, in German and English. */
class WearTexts(language: String) {
    private val de = language != "en" && !(language.isEmpty() && Locale.getDefault().language == "en")
    private val locale = if (de) Locale.GERMAN else Locale.ENGLISH

    val now get() = if (de) "JETZT" else "NOW"
    val next get() = if (de) "ALS NÄCHSTES" else "UP NEXT"
    val then get() = if (de) "DANACH" else "THEN"
    val free get() = if (de) "Frei" else "Free"
    val noLessons get() = if (de) "Keine Stunden" else "No lessons"
    val openPhone get() = if (de) "Öffne Schulpult am Handy." else "Open Schulpult on your phone."
    val today get() = if (de) "Heute" else "Today"
    val tomorrow get() = if (de) "Morgen" else "Tomorrow"
    val nextExam get() = if (de) "Nächste Prüfung" else "Next exam"
    val nextDeadline get() = if (de) "Nächste Eduvidual-Abgabe" else "Next Eduvidual deadline"
    val absences get() = if (de) "Unentschuldigte Fehlstunden" else "Unexcused class periods"
    val staleShort get() = if (de) "Gespeicherter Stand" else "Saved snapshot"
    val transferOff get() = if (de) "Übertragung am Handy ausgeschaltet." else "Transfer is turned off on the phone."
    val phoneOffline get() = if (de) "Handy nicht verbunden. Gespeicherter Stand." else "Phone not connected. Saved snapshot."
    val phoneOfflineShort get() = if (de) "Handy getrennt" else "Phone offline"

    /** Short note for a status; null when the data is current. */
    fun note(status: WearStatus): String? = when (status) {
        WearStatus.CURRENT -> null
        WearStatus.STALE -> stale
        WearStatus.TRANSFER_OFF -> transferOff
        WearStatus.PHONE_OFFLINE -> phoneOffline
    }

    /** Very short label for tile and complication; null when the data is current. */
    fun badge(status: WearStatus): String? = when (status) {
        WearStatus.CURRENT -> null
        WearStatus.STALE -> staleShort
        WearStatus.PHONE_OFFLINE -> phoneOfflineShort
        WearStatus.TRANSFER_OFF -> transferOff
    }
    val cancelled get() = if (de) "Entfall" else "Cancelled"
    val exam get() = if (de) "Prüfung" else "Exam"
    val changed get() = if (de) "Geändert" else "Changed"
    val extra get() = if (de) "Zusatzstunde" else "Extra lesson"
    val absenceShort get() = if (de) "Fehlstunden" else "Absences"
    fun minutesLeft(m: Int) = if (de) "noch $m min" else "$m min left"
    fun inMinutes(m: Int): String {
        val t = if (m < 60) "$m min" else if (m % 60 == 0) "${m / 60} h" else "${m / 60} h ${m % 60} min"
        return if (de) "in $t" else "in $t"
    }
    val stale get() = if (de) "Gespeicherter Stand. Öffne Schulpult am Handy zum Aktualisieren." else "Saved snapshot. Open Schulpult on your phone to refresh."

    fun until(time: String) = if (de) "bis $time" else "until $time"
    fun from(time: String) = if (de) "ab $time" else "from $time"

    fun dayLabel(day: LocalDate, today: LocalDate): String = when (day) {
        today -> this.today
        today.plusDays(1) -> tomorrow
        else -> day.format(DateTimeFormatter.ofPattern(if (de) "EEE, d. MMM" else "EEE, MMM d", locale))
    }
}
