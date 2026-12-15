package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/** Data the phone adds to the Wear payload besides the timetable: next Eduvidual deadline and unexcused periods. */
internal object WearExtras {
    data class Due(val course: String, val title: String, val at: Instant, val id: Long = 0, val courseId: Long = 0)

    /** Open assignment deadlines from cached data only, earliest first. Handed-in work is never listed. */
    fun openDeadlines(
        courses: List<SchoolEntry>,
        now: Instant,
        assignments: (Long) -> List<EduvidualItem>?,
        submission: (Long) -> EduvidualSubmission?,
    ): List<Due> = courses.flatMap { course ->
        assignments(course.id).orEmpty().mapNotNull { item ->
            val at = item.at?.takeIf { it.isAfter(now) } ?: return@mapNotNull null
            if (submission(item.id)?.state == "submitted") null else Due(course.title, item.title, at, item.id, course.id)
        }
    }.sortedBy { it.at }

    fun nextDeadline(courses: List<SchoolEntry>, now: Instant, assignments: (Long) -> List<EduvidualItem>?, submission: (Long) -> EduvidualSubmission?): Due? =
        openDeadlines(courses, now, assignments, submission).firstOrNull()

    fun dueJson(due: Due, zone: ZoneId = ZoneId.systemDefault()): JSONObject =
        JSONObject().put("date", due.at.atZone(zone).toLocalDate().toString()).put("sub", due.course).put("title", due.title)

    /** Unexcused class periods this school year, counted like the absence screen. Null without a loaded ledger. */
    fun absenceJson(ledger: JSONArray?, basis: JSONObject?, limit: Int, today: LocalDate): JSONObject? {
        if (ledger == null || limit <= 0) return null
        val calendar = NativeAbsenceStats.calendar(today, basis?.optJSONObject("year"), basis?.optJSONArray("grid"), basis?.optJSONArray("holidays"))
        val hours = NativeAbsenceStats.entries(ledger)
            .filter { it.start in calendar.start..calendar.end && it.status == NativeAbsenceStats.Status.OPEN }
            .sumOf { NativeAbsenceStats.units(it, calendar) }
        return JSONObject().put("h", hours).put("max", limit)
    }

    /** Same sum from the absence-only module fetch. */
    fun absenceFrom(modules: Map<String, JSONArray?>, limit: Int, today: LocalDate): JSONObject? =
        absenceJson(modules["absence_ledger"], modules["absence_calendar"]?.optJSONObject(0), limit, today)

    /** A new timetable snapshot keeps the previous extras until their own sources refresh; expired deadlines are dropped. */
    fun carryOver(previous: JSONObject?, snapshot: JSONObject, today: LocalDate) {
        if (previous == null) return
        previous.optJSONObject("abs")?.takeUnless { snapshot.has("abs") }?.let { snapshot.put("abs", it) }
        val due = previous.optJSONObject("due")?.takeUnless { snapshot.has("due") } ?: return
        val date = runCatching { LocalDate.parse(due.optString("date")) }.getOrNull() ?: return
        if (!date.isBefore(today)) snapshot.put("due", due)
    }
}
