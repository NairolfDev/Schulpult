package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter

/** WebUntis-Hausübungen wie _HomeworkTab in lib/features/tasks/tasks_screen.dart und PlannerStore.isHomeworkDone. */
internal object NativeHomework {
    data class Item(val id: Long, val subject: String, val text: String, val remark: String, val teacher: String, val due: LocalDate, val completed: Boolean, val done: Boolean) {
        /** In WebUntis erledigte Hausübungen lassen sich hier nicht wieder öffnen. */
        val locked get() = completed
        fun overdue(today: LocalDate) = !done && due.isBefore(today)
    }

    private fun day(raw: String) = runCatching { if (raw.length == 8) LocalDate.parse(raw, DateTimeFormatter.BASIC_ISO_DATE) else LocalDate.parse(raw.take(10)) }.getOrNull()
    private fun name(value: Any?): String = when (value) { is JSONObject -> value.optString("name").ifBlank { value.optString("longName") }; is String -> value; else -> "" }

    fun doneIds(planner: JSONObject): Set<Long> = planner.optJSONArray("homeworkDone")?.let { a -> (0 until a.length()).mapNotNull { a.opt(it)?.toString()?.toLongOrNull() }.toSet() }.orEmpty()

    /** Zeilen ohne Fälligkeitsdatum werden übersprungen; sortiert nach Fälligkeit. */
    fun items(rows: JSONArray?, done: Set<Long>): List<Item> = (0 until (rows?.length() ?: 0)).mapNotNull { rows?.optJSONObject(it) }.mapNotNull { r ->
        val due = day(r.opt("dueDate")?.toString().orEmpty()) ?: return@mapNotNull null
        val id = r.optLong("id")
        val completed = r.optBoolean("completed")
        Item(id, name(r.opt("subject")), r.optString("text"), r.optString("remark"), r.optString("teacher").ifBlank { name(r.opt("teacher")) }, due, completed, completed || id in done)
    }.sortedWith(compareBy({ it.due }, { it.id }))

    /** Anstehend aufsteigend; vergangen (höchstens 30) absteigend. Ohne [showAll] nur offene. */
    fun split(items: List<Item>, today: LocalDate, showAll: Boolean): Pair<List<Item>, List<Item>> {
        val shown = items.filter { showAll || !it.done }
        return shown.filter { !it.due.isBefore(today) } to shown.filter { it.due.isBefore(today) }.sortedByDescending { it.due }.take(30)
    }

    /** Eduvidual-Aufgabe aus dem Zwischenspeicher; [submitted] nach dem zuletzt gespeicherten Abgabestatus. */
    data class Edu(val id: Long, val course: String, val title: String, val due: java.time.LocalDateTime?, val submitted: Boolean)
    /** Eine Zeile der gemeinsamen Liste: WebUntis ([web]) oder Eduvidual ([edu]). */
    data class Row(val due: java.time.LocalDateTime, val web: Item? = null, val edu: Edu? = null)

    /** Wie _HomeworkTab: beide Quellen nach Fälligkeit; Eduvidual ohne Frist zuletzt und nie vergangen, ohne [showAll] nur Offenes. Vergangene absteigend, höchstens 30. */
    fun merge(web: List<Item>, edu: List<Edu>, now: java.time.LocalDateTime, showAll: Boolean): Pair<List<Row>, List<Row>> {
        val today = now.toLocalDate()
        val rows = web.filter { showAll || !it.done }.map { Row(it.due.atStartOfDay(), web = it) } +
            edu.filter { showAll || !it.submitted }.map { Row(it.due ?: java.time.LocalDateTime.of(9999, 1, 1, 0, 0), edu = it) }
        val sorted = rows.sortedBy { it.due }
        fun past(r: Row) = r.web?.let { it.due.isBefore(today) } ?: (r.edu?.due?.isBefore(now) == true)
        return sorted.filterNot(::past) to sorted.filter(::past).reversed().take(30)
    }
}
