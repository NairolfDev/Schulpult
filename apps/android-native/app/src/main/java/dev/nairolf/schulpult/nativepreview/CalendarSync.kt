package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** One entry Schulpult wants in its own device calendar (same model as the Flutter app's calendar_sync). */
internal data class CalendarEntry(
    val key: String, val title: String, val startMs: Long, val endMs: Long,
    val description: String = "", val location: String = "", val allDay: Boolean = false, val alarmMinutes: Int? = null,
) {
    fun hash(): String = listOf(title, description, location, startMs, endMs, allDay, alarmMinutes).joinToString("|")
    /** The entry once its source withdrew it. */
    fun cancelled(de: Boolean) = CalendarEntry(key, (if (de) "Abgesagt: " else "Cancelled: ") + title,
        startMs, endMs, if (de) "Von der Quelle abgesagt bzw. zurückgenommen." else "Withdrawn by the source.", location, allDay)
    fun toJson(): JSONObject = JSONObject().put("title", title).put("start", startMs).put("end", endMs).put("description", description)
        .put("location", location).put("allDay", allDay).put("alarm", alarmMinutes ?: JSONObject.NULL)
    companion object {
        fun fromJson(key: String, o: JSONObject) = CalendarEntry(key, o.optString("title"), o.optLong("start"), o.optLong("end"),
            o.optString("description"), o.optString("location"), o.optBoolean("allDay"), if (o.isNull("alarm")) null else o.optInt("alarm"))
    }
}

/** What we know about an entry we wrote. [id] == null: the user deleted it, it is never recreated. */
internal data class TrackedEntry(val id: String?, val hash: String, val entry: CalendarEntry, val cancelled: Boolean = false)

internal object CalendarSync {
    fun encode(state: Map<String, TrackedEntry>): String = JSONObject().also { root ->
        state.forEach { (key, t) -> root.put(key, t.entry.toJson().put("id", t.id ?: JSONObject.NULL).put("hash", t.hash).put("cancelled", t.cancelled)) }
    }.toString()

    fun decode(text: String?): Map<String, TrackedEntry> = runCatching {
        val root = JSONObject(text ?: return emptyMap())
        root.keys().asSequence().associateWith { key ->
            val o = root.getJSONObject(key)
            TrackedEntry(if (o.isNull("id")) null else o.getString("id"), o.optString("hash"), CalendarEntry.fromJson(key, o), o.optBoolean("cancelled"))
        }
    }.getOrDefault(emptyMap())

    private fun date(value: Int): LocalDate? = runCatching { LocalDate.parse(value.toString(), DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull()
    private fun ms(day: LocalDate, hhmm: Int, zone: ZoneId) = LocalDateTime.of(day, java.time.LocalTime.of(hhmm / 100, hhmm % 100)).atZone(zone).toInstant().toEpochMilli()
    private fun midnight(day: LocalDate, zone: ZoneId) = day.atStartOfDay(zone).toInstant().toEpochMilli()
    private fun minutes(hhmm: Int) = hhmm / 100 * 60 + hhmm % 100

    /** Joins back-to-back periods of the same lesson (gap up to [maxGapMinutes]) into one, like Flutter's mergeConsecutiveLessons. */
    fun mergeConsecutive(lessons: List<Lesson>, maxGapMinutes: Int = 15): List<Lesson> {
        val out = mutableListOf<Lesson>()
        for (l in lessons.sortedWith(compareBy({ it.date }, { it.start }, { it.end }, { it.id }))) {
            val i = out.indexOfLast { c ->
                val gap = minutes(l.start) - minutes(c.end)
                c.date == l.date && gap in 0..maxGapMinutes && c.subject == l.subject && c.longName == l.longName &&
                    c.room == l.room && c.teacher == l.teacher && c.status == l.status
            }
            if (i >= 0) out[i] = out[i].copy(end = l.end) else out += l
        }
        return out
    }

    private fun lines(vararg parts: String?) = parts.filter { !it.isNullOrBlank() }.joinToString("\n")
    private fun subjectOf(row: JSONObject): String = when (val v = row.opt("subject")) {
        is JSONObject -> v.optString("name").ifBlank { v.optString("longName") }
        is String -> v
        else -> ""
    }

    /**
     * Entries for exams, cancelled and changed lessons, a later school start, WebUntis homework and Eduvidual deadlines.
     * Only entries that have not ended yet. Back-to-back identical periods count as one lesson (double period), as in Flutter.
     */
    fun desired(
        now: Instant, de: Boolean, lessons: List<Lesson>, exams: JSONArray?, homework: JSONArray?, edu: List<WearExtras.Due>,
        zone: ZoneId = ZoneId.systemDefault(),
    ): List<CalendarEntry> {
        val source = if (de) "Quelle" else "Source"
        val out = mutableListOf<CalendarEntry>()
        val real = mergeConsecutive(lessons.filter { it.status != "exam" && date(it.date) != null && it.end > it.start })
        for (l in real) {
            val cancelled = l.status == "cancelled"
            if (!cancelled && l.status != "changed") continue
            val day = date(l.date) ?: continue
            out += CalendarEntry(
                "untis-${if (cancelled) "cancel" else "subst"}-${l.date}-${l.start}-${l.subject}",
                "${if (cancelled) (if (de) "Entfall" else "Cancelled") else (if (de) "Supplierung" else "Substitution")}: ${l.longName.ifBlank { l.subject }}",
                ms(day, l.start, zone), ms(day, l.end, zone), location = l.room,
                description = lines(if (!cancelled && l.teacher.isNotBlank()) "${if (de) "Lehrkraft" else "Teacher"}: ${l.teacher}" else null, "$source: WebUntis"),
            )
        }
        val byDay = real.groupBy { it.date }
        if (byDay.isNotEmpty()) {
            val first = real.minOf { it.start }
            for ((dayNumber, day) in byDay) {
                val held = day.filter { it.status != "cancelled" }
                if (held.isEmpty()) continue
                val begin = held.minBy { it.start }
                if (begin.start <= first) continue
                val d = date(dayNumber) ?: continue
                out += CalendarEntry("untis-late-$dayNumber", if (de) "Später Schule" else "Later start", ms(d, first, zone), ms(d, begin.start, zone), alarmMinutes = 60,
                    description = lines(if (de) "Der Unterricht beginnt erst um %d:%02d Uhr.".format(begin.start / 100, begin.start % 100) else "Lessons start at %d:%02d.".format(begin.start / 100, begin.start % 100), "$source: WebUntis"))
            }
        }
        for (i in 0 until (exams?.length() ?: 0)) {
            val e = exams?.optJSONObject(i) ?: continue
            val dateNumber = e.optInt("date", e.optInt("examDate"))
            val d = date(dateNumber) ?: continue
            val timed = e.optInt("startTime") > 0 && e.optInt("endTime") > e.optInt("startTime")
            val subject = subjectOf(e)
            val name = e.optString("name").ifBlank { subject }
            val type = e.optString("examType").ifBlank { if (de) "Prüfung" else "Exam" }
            out += CalendarEntry("untis-exam-${e.optLong("id")}-$dateNumber", "$type: $name",
                if (timed) ms(d, e.optInt("startTime"), zone) else midnight(d, zone), if (timed) ms(d, e.optInt("endTime"), zone) else midnight(d.plusDays(1), zone),
                allDay = !timed, description = lines(if (subject.isNotBlank()) "${if (de) "Fach" else "Subject"}: $subject" else null, e.optString("text"), "$source: WebUntis"))
        }
        for (i in 0 until (homework?.length() ?: 0)) {
            val h = homework?.optJSONObject(i) ?: continue
            val d = date(h.optInt("dueDate")) ?: continue
            val text = h.optString("text")
            val first = text.lineSequence().firstOrNull().orEmpty().trim()
            val subject = subjectOf(h)
            out += CalendarEntry("untis-hw-${h.optLong("id")}", "${if (de) "Abgabe" else "Due"}: ${if (first.isEmpty()) subject else "$subject – $first"}",
                midnight(d, zone), midnight(d.plusDays(1), zone), allDay = true,
                description = lines(text, h.optString("teacher").takeIf { it.isNotBlank() }?.let { "${if (de) "Lehrkraft" else "Teacher"}: $it" }, "$source: WebUntis"))
        }
        for (a in edu) {
            val at = a.at.toEpochMilli()
            out += CalendarEntry("edu-${a.id}", "${if (de) "Abgabe" else "Due"}: ${a.title}", at, at + 60_000,
                description = lines("${if (de) "Kurs" else "Course"}: ${a.course}", "$source: Eduvidual"))
        }
        return out.filter { it.endMs > now.toEpochMilli() }
    }

    /**
     * Brings the calendar in line with [desired] and returns the new tracking state. Never touches entries it did not create;
     * one the user deleted stays deleted. An entry whose source dropped it becomes "Abgesagt: ..." while it still lies ahead,
     * but only for a source that delivered anything (an empty list usually means "not loaded") and, for lesson-based entries,
     * only on days in [lessonDays]. [upsert] returns the event id, null when the event to update is gone, or throws (entry kept, retried).
     */
    fun sync(
        desired: List<CalendarEntry>, tracked: Map<String, TrackedEntry>, now: Instant, de: Boolean,
        lessonDays: Set<Int>, upsert: (CalendarEntry, String?) -> String?,
    ): Map<String, TrackedEntry> {
        val next = LinkedHashMap<String, TrackedEntry>()
        val wanted = desired.associateBy { it.key }
        fun sourceOf(key: String) = key.substringBefore('-')
        val delivered = wanted.keys.map(::sourceOf).toSet()
        fun apply(entry: CalendarEntry, old: TrackedEntry?, cancelled: Boolean = false) {
            if (old != null && (old.id == null || old.hash == entry.hash())) { next[entry.key] = old; return }
            val id = try { upsert(entry, old?.id) } catch (_: Exception) { if (old != null) next[entry.key] = old; return }
            next[entry.key] = TrackedEntry(id, entry.hash(), entry, cancelled)
        }
        wanted.values.forEach { apply(it, tracked[it.key]) }
        for ((key, old) in tracked) {
            if (wanted.containsKey(key) || old.entry.endMs <= now.toEpochMilli()) continue
            val lessonBased = key.startsWith("untis-cancel") || key.startsWith("untis-subst") || key.startsWith("untis-late")
            val known = delivered.contains(sourceOf(key)) && (!lessonBased || key.split('-').getOrNull(2)?.toIntOrNull() in lessonDays)
            if (!known || old.cancelled) next[key] = old else apply(old.entry.cancelled(de), old, cancelled = true)
        }
        return next
    }
}
