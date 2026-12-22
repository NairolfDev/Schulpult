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

    /** Offene Abgaben aus den gespeicherten Kursinhalten. */
    fun assignmentDeadlines(edu: EduvidualCache.Scope, now: Instant): List<Due> =
        openDeadlines(edu.courses()?.value.orEmpty(), now, { edu.activities(EduvidualList.ASSIGNMENTS, it)?.value }, { edu.submission(it)?.value })

    /** Alle offenen Fristen: Abgaben und, was nur der Kalender kennt (Tests, noch nicht geladene Kurse). */
    fun openDeadlines(edu: EduvidualCache.Scope, now: Instant): List<Due> = withCalendar(
        assignmentDeadlines(edu, now), edu.deadlines()?.value.orEmpty(), { edu.activities(EduvidualList.ASSIGNMENTS, it)?.value.orEmpty() }, now)

    /** Eine Kalenderfrist zu einer bekannten Aufgabe zählt nicht noch einmal, auch wenn diese schon abgegeben ist. */
    fun withCalendar(open: List<Due>, calendar: List<EduDeadline>, known: (Long) -> List<EduvidualItem>, now: Instant): List<Due> =
        (open + calendar.filter { d ->
            d.at.isAfter(now) && (d.kind != "assign" || known(d.courseId).none { it.id == d.instance || it.module > 0 && it.module == d.instance || it.title == d.title })
        }.map { Due(it.course, it.title, it.at, -1 - fnv1a("${it.courseId}|${it.kind}|${it.instance}|${it.title}"), it.courseId) }).sortedBy { it.at }

    /** Fristen stehen im Kalender und in den Aufgabenlisten aller Kurse: Eine der beiden Quellen muss ganz da sein. */
    fun deadlineState(calendar: LoadState, courses: LoadState, assignments: List<LoadState>?): LoadState {
        if (calendar.hasContent) return calendar
        val lists = (assignments ?: return courses).filter { it != LoadState.FORBIDDEN }
        return lists.firstOrNull { !it.hasContent } ?: if (lists.isEmpty() && assignments.isNotEmpty()) LoadState.FORBIDDEN else LoadState.CONTENT
    }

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
