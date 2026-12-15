package dev.nairolf.schulpult.nativepreview

import java.time.*
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/** Pure local reminder planning. Callers supply already refreshed, non-secret data. */
internal object PlannerReminders {
    enum class Kind { BRIEFING, EXAM, HOMEWORK, TODO, EXCUSE, EDU }
    data class EduDue(val id: Long, val course: String, val title: String, val at: Instant, val courseId: Long = 0)
    data class Exam(val id: String, val date: LocalDate, val subject: String, val name: String = "", val type: String = "", val time: LocalTime? = null, val rooms: String = "")
    data class Homework(val id: String, val due: LocalDate, val subject: String, val text: String = "", val done: Boolean = false)
    data class Todo(val id: String, val title: String, val remindAt: ZonedDateTime?, val due: LocalDate? = null, val subject: String = "", val done: Boolean = false, val checklistDone: Int = 0, val checklistTotal: Int = 0)
    data class Day(val date: LocalDate, val first: String = "", val active: Int = 0, val cancelled: Int = 0, val changed: Int = 0)
    data class Settings(val briefing: Boolean = false, val exams: Boolean = false, val homework: Boolean = false, val todos: Boolean = false, val briefingTime: LocalTime = LocalTime.of(6, 45), val eveningTime: LocalTime = LocalTime.of(18, 0), val examDays: Long = 1, val excuse: Boolean = false, val excuseDays: Long = 7, val edu: Boolean = false)
    data class Reminder(val id: Int, val kind: Kind, val at: Instant, val title: String, val body: String, val destination: String, val assignment: Long = 0, val course: Long = 0)
    data class Input(val now: ZonedDateTime, val english: Boolean, val settings: Settings, val days: List<Day> = emptyList(), val exams: List<Exam> = emptyList(), val homework: List<Homework> = emptyList(), val todos: List<Todo> = emptyList(), val absences: List<NativeAbsenceStats.Entry> = emptyList(), val eduDue: List<EduDue> = emptyList())

    // Matches Flutter's FNV-1a over UTF-16 code units and kind index.
    fun id(kind: Kind, key: String): Int {
        var hash = 0x811c9dc5L
        key.forEach { hash = ((hash xor it.code.toLong()) * 0x01000193L) and 0xffffffffL }
        val index = when (kind) { Kind.BRIEFING -> 0; Kind.EXAM -> 2; Kind.HOMEWORK -> 3; Kind.TODO -> 4; Kind.EXCUSE -> 5; Kind.EDU -> 6 }
        return 10_000_000 + index * 1_000_000 + (hash % 1_000_000).toInt()
    }
    fun plan(input: Input): List<Reminder> {
        val now = input.now; val today = now.toLocalDate(); val s = input.settings; val en = input.english
        val dateFmt = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(if (en) Locale.ENGLISH else Locale.GERMAN)
        fun stamp(day: LocalDate) = day.format(DateTimeFormatter.BASIC_ISO_DATE)
        fun at(day: LocalDate, time: LocalTime) = day.atTime(time).atZone(now.zone).toInstant()
        val out = mutableListOf<Reminder>()
        fun add(kind: Kind, key: String, time: Instant, title: String, body: String, dest: String, assignment: Long = 0, course: Long = 0) {
            if (time.isAfter(now.toInstant())) out += Reminder(id(kind, key), kind, time, title, body, dest, assignment, course)
        }
        val openHomework = input.homework.filter { !it.done && !it.due.isBefore(today) }
        if (s.briefing) input.days.filter { !it.date.isBefore(today) && it.date.isBefore(today.plusDays(8)) }.forEach { day ->
            val parts = mutableListOf<String>()
            if (day.first.isNotBlank()) parts += if (en) "Start: ${day.first}" else "Beginn: ${day.first}"
            if (day.cancelled > 0) parts += if (en) "${day.cancelled} cancelled" else "${day.cancelled} entfallen"
            if (day.changed > 0) parts += if (en) "${day.changed} changes" else "${day.changed} Änderungen"
            val hw = openHomework.filter { it.due == day.date }.map { it.subject }.distinct().joinToString(", ")
            if (hw.isNotBlank()) parts += if (en) "Homework: $hw" else "Hausaufgaben: $hw"
            val exams = input.exams.filter { it.date == day.date }.joinToString(", ") { it.subject.ifBlank { it.name } }
            if (exams.isNotBlank()) parts += if (en) "Exams: $exams" else "Prüfungen: $exams"
            val count = input.todos.count { !it.done && it.due == day.date }
            if (count > 0) parts += if (en) "$count tasks" else "$count Aufgaben"
            val weekday = day.date.dayOfWeek.getDisplayName(java.time.format.TextStyle.FULL, if (en) Locale.ENGLISH else Locale.GERMAN)
            val title = if (day.active == 0) { if (en) "$weekday: all lessons cancelled" else "$weekday: alle Stunden entfallen" } else { if (en) "$weekday: ${day.active} lessons" else "$weekday: ${day.active} Stunden" }
            add(Kind.BRIEFING, "b:${stamp(day.date)}", at(day.date, s.briefingTime), title, parts.joinToString(" · "), "units://timetable")
        }
        if (s.exams) input.exams.filter { !it.date.isBefore(today) }.forEach { exam ->
            val name = exam.subject.ifBlank { exam.name }; val n = s.examDays.coerceAtLeast(0)
            val title = if (en) { if (n == 1L) "$name tomorrow" else "$name in $n days" } else { if (n == 1L) "$name morgen" else "$name in $n Tagen" }
            val body = listOf(exam.name.takeIf { it.isNotBlank() && it != name }, exam.type.takeIf { it.isNotBlank() }, exam.date.format(dateFmt), exam.time?.toString(), exam.rooms.takeIf { it.isNotBlank() }?.let { if (en) "Room $it" else "Raum $it" }).filterNotNull().joinToString(" · ")
            add(Kind.EXAM, "e:${exam.id}:${stamp(exam.date)}", at(exam.date.minusDays(n), s.eveningTime), title, body, "units://planner/exams")
        }
        if (s.homework) openHomework.groupBy { it.due }.forEach { (due, items) ->
            val subjects = items.map { it.subject }.distinct().joinToString(", ")
            add(Kind.HOMEWORK, "h:${stamp(due)}", at(due.minusDays(1), s.eveningTime), if (en) "Homework: $subjects" else "Hausaufgaben: $subjects", items.joinToString("\n") { if (it.text.isBlank()) it.subject else "${it.subject}: ${it.text}" }, "units://planner/homework")
        }
        if (s.todos) input.todos.filter { !it.done && it.remindAt != null && !it.remindAt.toInstant().isAfter(today.plusDays(30).atStartOfDay(now.zone).toInstant()) }.forEach { todo ->
            val body = listOfNotNull(todo.subject.takeIf { it.isNotBlank() }, todo.due?.let { (if (en) "Due: " else "Fällig: ") + it.format(dateFmt) }, if (todo.checklistTotal > 0) "${todo.checklistDone}/${todo.checklistTotal}" else null).joinToString(" · ")
            add(Kind.TODO, "t:${todo.id}", todo.remindAt!!.toInstant(), todo.title, body, "units://planner/mine")
        }
        if (s.excuse) input.absences.filter { it.status == NativeAbsenceStats.Status.OPEN }
            .groupBy { it.deadline ?: it.end.plusDays(s.excuseDays) }.forEach { (deadline, entries) ->
                val title = if (en) "Excuse deadline tomorrow" else "Entschuldigungsfrist morgen"
                val body = entries.map { it.start }.distinct().sorted().joinToString(", ") { it.format(dateFmt) }
                add(Kind.EXCUSE, "x:${stamp(deadline)}", at(deadline.minusDays(1), s.eveningTime), title, body, "units://absences")
            }
        // Reminds on the evening before an open Eduvidual deadline; handing in stays a separate, confirmed step.
        if (s.edu) input.eduDue.filter { it.at.isAfter(now.toInstant()) }.forEach { due ->
            val day = due.at.atZone(now.zone).toLocalDate()
            val title = if (en) "Eduvidual deadline tomorrow" else "Eduvidual-Abgabe morgen"
            val body = listOf(due.course, due.title, due.at.atZone(now.zone).format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.SHORT).withLocale(if (en) Locale.ENGLISH else Locale.GERMAN))).filter { it.isNotBlank() }.joinToString(" · ")
            add(Kind.EDU, "d:${due.id}:${stamp(day)}", at(day.minusDays(1), s.eveningTime), title, body, "units://eduvidual", due.id, due.courseId)
        }
        val ordered = out.sortedWith(compareBy({ it.at }, { it.id })).distinctBy { it.id }
        if (ordered.size <= 60) return ordered
        val todos = ordered.filter { it.kind == Kind.TODO }.take(30)
        return (todos + ordered.filter { it.kind != Kind.TODO }.take(60 - todos.size)).sortedWith(compareBy({ it.at }, { it.id }))
    }
}
