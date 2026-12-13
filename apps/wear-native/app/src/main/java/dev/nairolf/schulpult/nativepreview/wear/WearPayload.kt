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
) {
    val cancelled get() = state == "cancelled"
    val label get() = name.ifEmpty { subject }
}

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

    fun isToday(epoch: Long, now: Long): Boolean = day(epoch) == day(now)

    fun day(epoch: Long): LocalDate = Instant.ofEpochMilli(epoch).atZone(zone).toLocalDate()

    fun time(epoch: Long): String =
        Instant.ofEpochMilli(epoch).atZone(zone).toLocalTime().format(TIME)

    companion object {
        /** Private file shared by the app, tile and complication. */
        const val PREFS = "schulpult_wear_native"
        const val KEY = "timetable_payload"
        private val TIME = DateTimeFormatter.ofPattern("HH:mm")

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
                        )
                    }
                }
                lessons.sortBy { it.start }
                WearPayload(
                    generatedAt = json.optString("at"),
                    language = if (json.optString("lang") == "de") "de" else "en",
                    lessons = lessons,
                    zone = zone,
                )
            } catch (e: Exception) {
                null
            }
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
    private val de = language == "de" || (language.isEmpty() && Locale.getDefault().language == "de")
    private val locale = if (de) Locale.GERMAN else Locale.ENGLISH

    val now get() = if (de) "JETZT" else "NOW"
    val next get() = if (de) "ALS NÄCHSTES" else "UP NEXT"
    val then get() = if (de) "DANACH" else "THEN"
    val free get() = if (de) "Frei" else "Free"
    val noLessons get() = if (de) "Keine Stunden" else "No lessons"
    val openPhone get() = if (de) "Öffne Schulpult am Handy." else "Open Schulpult on your phone."
    val today get() = if (de) "Heute" else "Today"
    val tomorrow get() = if (de) "Morgen" else "Tomorrow"

    fun until(time: String) = if (de) "bis $time" else "until $time"
    fun from(time: String) = if (de) "ab $time" else "from $time"

    fun dayLabel(day: LocalDate, today: LocalDate): String = when (day) {
        today -> this.today
        today.plusDays(1) -> tomorrow
        else -> day.format(DateTimeFormatter.ofPattern(if (de) "EEE, d. MMM" else "EEE, MMM d", locale))
    }
}
