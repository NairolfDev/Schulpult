package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.*
import java.time.format.DateTimeFormatter

internal object PlannerReminderInput {
    private fun rows(array: JSONArray?): List<JSONObject> = if (array == null) emptyList() else (0 until array.length()).mapNotNull { array.optJSONObject(it) }
    private fun date(value: String): LocalDate? = runCatching { if (value.length == 8) LocalDate.parse(value, DateTimeFormatter.BASIC_ISO_DATE) else LocalDate.parse(value.take(10)) }.getOrNull()
    private fun subject(row: JSONObject): String = when (val value = row.opt("subject")) { is JSONObject -> value.optString("name").ifBlank { value.optString("longName") }; is String -> value; else -> "" }
    fun build(now: ZonedDateTime, english: Boolean, settings: PlannerReminders.Settings, lessons: List<Lesson>, exams: JSONArray?, homework: JSONArray?, planner: JSONObject, absences: JSONArray? = null, eduDue: List<PlannerReminders.EduDue> = emptyList()): PlannerReminders.Input {
        val doneRows = planner.optJSONArray("homeworkDone")
        val done = if (doneRows == null) emptySet() else (0 until doneRows.length()).map { doneRows.optString(it) }.toSet()
        val examItems = rows(exams).mapNotNull { row ->
            val day = date(row.optString("date").ifBlank { row.optString("examDate") }) ?: return@mapNotNull null
            val rawTime = row.optInt("startTime", 0)
            val time = if (rawTime > 0) runCatching { LocalTime.of(rawTime / 100, rawTime % 100) }.getOrNull() else null
            PlannerReminders.Exam(row.optString("id"), day, subject(row), row.optString("name"), row.optString("examType"), time)
        }
        val hwItems = rows(homework).mapNotNull { row ->
            val day = date(row.optString("dueDate").ifBlank { row.optString("date") }) ?: return@mapNotNull null
            val id = row.optString("id")
            PlannerReminders.Homework(id, day, subject(row), row.optString("text"), row.optBoolean("completed") || id in done)
        }
        val todoItems = rows(planner.optJSONArray("todos")).map { row ->
            val stored = row.optString("remindAt")
            val reminder = runCatching { OffsetDateTime.parse(stored).atZoneSameInstant(now.zone) }.getOrNull()
                ?: runCatching { LocalDateTime.parse(stored).atZone(now.zone) }.getOrNull()
            val check = rows(row.optJSONArray("checklist"))
            PlannerReminders.Todo(row.optString("id"), row.optString("title"), reminder, date(row.optString("due")), row.optString("subject"), row.optBoolean("done"), check.count { it.optBoolean("done") }, check.size)
        }
        val days = lessons.groupBy { it.date }.mapNotNull { (raw, dayLessons) ->
            val day = date(raw.toString()) ?: return@mapNotNull null
            val active = dayLessons.filter { it.status != "cancelled" }.sortedBy { it.start }
            val first = active.firstOrNull()?.let { "%02d:%02d · %s%s".format(it.start / 100, it.start % 100, it.longName.ifBlank { it.subject }, if (it.room.isBlank()) "" else " · ${it.room}") }.orEmpty()
            PlannerReminders.Day(day, first, active.size, dayLessons.size - active.size, active.count { it.status == "changed" })
        }
        return PlannerReminders.Input(now, english, settings, days, examItems, hwItems, todoItems,
            absences?.let(NativeAbsenceStats::entries).orEmpty(), eduDue)
    }
}
