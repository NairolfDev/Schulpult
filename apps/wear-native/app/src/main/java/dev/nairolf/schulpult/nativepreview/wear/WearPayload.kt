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

/** Anfrage an das Handy, neu zu laden. Der gespeicherte Stand bleibt dabei immer sichtbar. */
enum class WearRefresh { IDLE, WAITING, NO_PHONE, NO_ANSWER }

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
    /** Optional school and class label shown in the footer (e.g. "Muster-Gymnasium · 6B"). */
    val profile: String = "",
    /** Gewählter Look ("look"); ältere Handys schicken ihn nicht, dann gilt der Linienplan. */
    val look: Look = Look.LINIE,
) {
    val texts get() = WearTexts(language)

    /** Lessons that take place (not cancelled), sorted by start. */
    private val active = lessons.filter { !it.cancelled }

    fun at(time: Long): WearNow = WearNow(
        current = active.firstOrNull { it.start <= time && it.end > time },
        next = active.firstOrNull { it.start > time },
    )

    /** Whether today has any lesson (including cancelled) in this snapshot. */
    fun hasLessonsToday(now: Long): Boolean {
        val today = day(now)
        return lessons.any { day(it.start) == today }
    }

    /** Whether today has at least one lesson and every lesson today is cancelled. */
    fun allCancelledToday(now: Long): Boolean {
        val today = day(now)
        val todays = lessons.filter { day(it.start) == today }
        return todays.isNotEmpty() && todays.all { it.cancelled }
    }

    /** Große Zahl: Minuten bis zum Ende der laufenden oder bis zur nächsten Stunde heute, über zwei Stunden als h:mm, sonst „Frei“. */
    fun headline(now: Long): String {
        val state = at(now)
        val target = state.current?.end ?: state.next?.start?.takeIf { isToday(it, now) } ?: return texts.free
        val minutes = ((target - now + 59_999) / 60_000).toInt().coerceAtLeast(1)
        return if (state.current == null && minutes > 120) "%d:%02d h".format(minutes / 60, minutes % 60) else "$minutes min"
    }

    /** Unter „Frei“: die erste Stunde des nächsten Schultags, sonst der Grund. */
    fun freeLine(now: Long): String = at(now).next?.let {
        "${texts.dayLabel(day(it.start), day(now))}, ${time(it.start)}: " + listOf(it.subject.ifEmpty { it.label }, it.room).filter(String::isNotEmpty).joinToString(" · ")
    } ?: emptyDayMessage(now)

    /** Short "Danach" / "Then" summary for the hero card and tile. */
    fun nextSummary(next: WearLesson, now: Long): String {
        val title = next.subject.ifEmpty { next.label }
        val whenText = if (isToday(next.start, now)) time(next.start)
        else texts.dayLabel(day(next.start), day(now))
        return listOf(title, next.room, whenText).filter(String::isNotEmpty).joinToString(" · ")
    }

    /** Timestamp label for the footer ("07:42" today, else "Mo., 7. Dez. 07:42"). */
    fun updatedLabel(now: Long): String? {
        val atEpoch = epoch(generatedAt, zone) ?: return null
        val t = time(atEpoch)
        return if (isToday(atEpoch, now)) t else "${texts.shortDate(day(atEpoch))} $t"
    }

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

    /**
     * Message shown when there is no current or next lesson.
     * Distinguishes cleared/offline/empty days, all-cancelled days, and finished school days.
     */
    fun emptyDayMessage(now: Long): String = when {
        transferOff -> texts.transferOff
        isCleared -> texts.openPhone
        allCancelledToday(now) -> texts.allCancelled
        hasLessonsToday(now) -> texts.schoolOver
        else -> texts.noLessons
    }

    companion object {
        /** Private file shared by the app, tile and complication. */
        const val PREFS = "schulpult_wear_native"
        const val KEY = "timetable_payload"
        const val LINK = "phone_connected"
        private val TIME = DateTimeFormatter.ofPattern("HH:mm")

        /**
         * Cool dark-mode subject hues from lib/core/theme/app_theme.dart (zero purple/violet):
         * Blue, Sky, Cyan, Teal, Emerald, Green, Lime, Slate, Stone.
         */
        private val SUBJECT_PALETTE = intArrayOf(
            0xFF60A5FA.toInt(),
            0xFF38BDF8.toInt(),
            0xFF22D3EE.toInt(),
            0xFF2DD4BF.toInt(),
            0xFF34D399.toInt(),
            0xFF4ADE80.toInt(),
            0xFFA3E635.toInt(),
            0xFF94A3B8.toInt(),
            0xFFA8A29E.toInt(),
        )

        /** Bisherige Fachfarbe. Die Oberfläche nimmt lessonPair aus Looks.kt; WearPayloadTest hält diese Werte noch fest. */
        fun subjectColor(subject: String): Int {
            if (subject.isBlank()) return 0xFF93C5FD.toInt()
            return SUBJECT_PALETTE[subjectHueIndex(subject)]
        }

        /** Sanitizes an optional ARGB color from JSON, rejecting transparent/invalid values. */
        internal fun parseColor(lesson: JSONObject): Int? {
            if (!lesson.has("c") || lesson.isNull("c")) return null
            val raw = lesson.opt("c")
            if (raw !is Number) return null
            val value = raw.toLong().toInt()
            val alpha = (value ushr 24) and 0xFF
            return if (alpha == 0) (value or 0xFF000000.toInt()) else value
        }

        /** Safe JSON string read that treats JSON null as missing rather than literal "null". */
        private fun JSONObject.str(key: String, fallback: String = ""): String =
            if (isNull(key)) fallback else optString(key, fallback)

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
                        val start = epoch(l.str("s"), zone) ?: return null
                        val end = epoch(l.str("e"), zone) ?: return null
                        if (end <= start) return null
                        lessons += WearLesson(
                            start = start,
                            end = end,
                            subject = l.str("sub"),
                            name = l.str("name"),
                            room = l.str("room"),
                            state = l.str("st", "normal"),
                            color = parseColor(l),
                            teacher = l.str("teacher"),
                        )
                    }
                }
                lessons.sortBy { it.start }
                WearPayload(
                    generatedAt = json.str("at"),
                    language = if (json.str("lang") == "en") "en" else "de",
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
                    profile = json.str("profile").trim(),
                    look = Look.of(json.str("look")),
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
            val date = runCatching { LocalDate.parse(row.str("date")) }.getOrNull() ?: return null
            val subject = row.str("sub")
            val title = row.str("title")
            return if (subject.isNotBlank() || title.isNotBlank()) WearExam(date, subject, title) else null
        }

        private fun epoch(text: String, zone: ZoneId): Long? = try {
            LocalDateTime.parse(text).atZone(zone).toInstant().toEpochMilli()
        } catch (e: Exception) {
            null
        }
    }
}

/** The few texts of the app, tile and complication, in German and English. */
class WearTexts(language: String) {
    private val de = language != "en" && !(language.isEmpty() && Locale.getDefault().language == "en")
    private val locale = if (de) Locale.GERMAN else Locale.ENGLISH

    val now get() = if (de) "JETZT" else "NOW"
    val next get() = if (de) "ALS NÄCHSTES" else "UP NEXT"
    val then get() = if (de) "DANACH" else "THEN"
    val free get() = if (de) "Frei" else "Free"
    val noLessons get() = if (de) "Keine Stunden" else "No lessons"
    val allCancelled get() = if (de) "Alles entfällt" else "All cancelled"
    val schoolOver get() = if (de) "Schluss für heute" else "Done for today"
    val openPhone get() = if (de) "Öffne Schulpult am Handy." else "Open Schulpult on your phone."
    val today get() = if (de) "Heute" else "Today"
    val tomorrow get() = if (de) "Morgen" else "Tomorrow"
    val nextExam get() = if (de) "Nächste Prüfung" else "Next exam"
    val nextDeadline get() = if (de) "Nächste Abgabe" else "Next deadline"
    val absences get() = if (de) "Unentschuldigte Fehlstunden" else "Unexcused class periods"
    val staleShort get() = if (de) "Gespeicherter Stand" else "Saved snapshot"
    val transferOff get() = if (de) "Übertragung am Handy ausgeschaltet." else "Transfer is turned off on the phone."
    val phoneOffline get() = if (de) "Handy nicht verbunden. Gespeicherter Stand." else "Phone not connected. Saved snapshot."
    val refresh get() = if (de) "Aktualisieren" else "Refresh"
    val refreshing get() = if (de) "Handy lädt neu …" else "Phone is refreshing …"
    val refreshFailed get() = if (de) "Handy nicht erreichbar. Gespeicherter Stand." else "Phone not reachable. Saved snapshot."
    val refreshUnchanged get() = if (de) "Keine neuen Daten vom Handy." else "No new data from the phone."

    /** Text unter dem Knopf „Aktualisieren“; null, solange nichts angefragt wurde. */
    fun refreshNote(state: WearRefresh): String? = when (state) {
        WearRefresh.IDLE -> null
        WearRefresh.WAITING -> refreshing
        WearRefresh.NO_PHONE -> refreshFailed
        WearRefresh.NO_ANSWER -> refreshUnchanged
    }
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
    fun left(number: String) = if (de) "noch $number" else "$number left"
    fun away(number: String) = "in $number"
    fun nowLine(subject: String) = if (de) "Jetzt: $subject" else "Now: $subject"
    fun untilLesson(subject: String) = if (de) "bis $subject" else "until $subject"
    /** Wort zum Status einer Stunde; leer, wenn alles nach Plan läuft. */
    fun state(state: String): String = when (state) { "cancelled" -> cancelled; "exam" -> exam; "changed" -> changed; "extra" -> extra; else -> "" }
    fun thenLine(summary: String) = if (de) "Danach: $summary" else "Then: $summary"
    fun fromPhone(time: String) = if (de) "Vom Handy · $time" else "From phone · $time"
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
        else -> shortDate(day)
    }

    fun shortDate(day: LocalDate): String =
        day.format(DateTimeFormatter.ofPattern(if (de) "EEE, d. MMM" else "EEE, MMM d", locale))
}
