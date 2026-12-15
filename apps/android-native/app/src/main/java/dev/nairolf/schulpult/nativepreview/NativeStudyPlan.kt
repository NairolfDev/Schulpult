package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.UUID

/** Prüfungen aus dem WebUntis-Zwischenspeicher, Lernplan und Klassenbuch wie PlannerLogic und tasks_screen.dart in Flutter. */
internal object NativeStudyPlan {
    data class Exam(val id: Long, val date: LocalDate, val start: Int, val end: Int, val subject: String, val title: String, val text: String, val rooms: String)
    data class ClassbookEntry(val id: Long, val date: LocalDate?, val subject: String, val category: String, val text: String)

    private fun rows(a: JSONArray?) = (0 until (a?.length() ?: 0)).mapNotNull { a?.optJSONObject(it) }
    private fun day(raw: String) = runCatching { if (raw.length == 8) LocalDate.parse(raw, DateTimeFormatter.BASIC_ISO_DATE) else LocalDate.parse(raw.take(10)) }.getOrNull()
    private fun name(value: Any?): String = when (value) { is JSONObject -> value.optString("name").ifBlank { value.optString("longName") }; is String -> value; else -> "" }

    /** Wie UntisExam.fromJson; ohne gültiges Datum wird die Zeile übersprungen. */
    fun exams(items: JSONArray?): List<Exam> = rows(items).mapNotNull { r ->
        val date = day(r.opt("date")?.toString().orEmpty().ifBlank { r.opt("examDate")?.toString().orEmpty() }) ?: return@mapNotNull null
        val label = r.optString("name").ifBlank { r.optString("examType") }
        val rooms = r.optJSONArray("rooms")?.let { a -> (0 until a.length()).map { name(a.opt(it)) } }.orEmpty().filter { it.isNotBlank() }
        val subject = name(r.opt("subject"))
        Exam(r.optLong("id"), date, r.optInt("startTime"), r.optInt("endTime"), subject, listOf(subject, label).filter { it.isNotBlank() }.joinToString(" · "), r.optString("text"), rooms.joinToString(", "))
    }.sortedWith(compareBy({ it.date }, { it.start }))

    /** Kommende zuerst aufsteigend, vergangene (höchstens 20) absteigend. */
    fun split(exams: List<Exam>, today: LocalDate): Pair<List<Exam>, List<Exam>> =
        exams.filter { !it.date.isBefore(today) } to exams.filter { it.date.isBefore(today) }.sortedByDescending { it.date }.take(20)

    /** Wie PlannerLogic.studyDays: gleichmäßig verteilt, die letzte Einheit am Vortag; leer, wenn die Prüfung heute oder früher ist. */
    fun studyDays(today: LocalDate, exam: LocalDate, sessions: Int = 4): List<LocalDate> {
        val days = ChronoUnit.DAYS.between(today, exam).toInt()
        if (days <= 0) return emptyList()
        val n = sessions.coerceIn(1, days)
        val result = mutableListOf<LocalDate>()
        for (i in 0 until n) {
            val d = today.plusDays((((i + 1) * days) / n - 1).toLong())
            if (result.lastOrNull() != d) result.add(d)
        }
        return result
    }

    fun hasPlan(tasks: List<JSONObject>, examId: Long) = tasks.any { it.has("examId") && it.optLong("examId") == examId }

    /** Aufgaben im Flutter-Format (TodoItem.toJson); der letzte Schritt heißt „wiederholen“. */
    fun plan(exam: Exam, today: LocalDate, now: LocalDateTime, english: Boolean, newId: () -> String = { UUID.randomUUID().toString() }): List<JSONObject> {
        val days = studyDays(today, exam.date)
        val subject = exam.subject
        return days.mapIndexed { i, d ->
            val title = if (i == days.lastIndex && days.size > 1) (if (english) "$subject: final review" else "$subject: wiederholen")
            else (if (english) "$subject: study (${i + 1}/${days.size})" else "$subject: lernen (${i + 1}/${days.size})")
            JSONObject().put("id", newId()).put("title", title).put("subject", subject).put("due", "${d}T00:00:00.000")
                .apply { if (exam.text.isNotBlank()) put("note", exam.text) }
                .put("done", false).put("examId", exam.id).put("createdAt", now.toString())
        }
    }

    /** Klassenbucheinträge; JSON-RPC-Felder subjectname/reason wie in WebUntisClient.getClassRegEvents, neueste zuerst. */
    fun classbook(items: JSONArray?): List<ClassbookEntry> = rows(items).map { r ->
        val category = r.opt("category").let { if (it is JSONObject) it.optString("name").ifBlank { it.optString("label") } else (it as? String).orEmpty() }
            .ifBlank { r.optString("reason") }
        ClassbookEntry(r.optLong("id"), day(r.opt("date")?.toString().orEmpty()), name(r.opt("subject")).ifBlank { r.optString("subjectname") }, category, r.optString("text"))
    }.sortedByDescending { it.date ?: LocalDate.MIN }

    private fun clock(v: Int) = "%02d:%02d".format(v / 100, v % 100)

    /** Wie examShareText in share_service.dart: Fach · Name, Datum · Zeit · Raum, Text; [subject] ist der lange Fachname, falls bekannt. */
    fun shareText(exam: Exam, subject: String, english: Boolean): String {
        val label = exam.title.substringAfter(" · ", "")
        val date = exam.date.format(DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.FULL).withLocale(if (english) java.util.Locale.UK else java.util.Locale.GERMANY))
        return listOfNotNull(
            listOf(subject.ifBlank { exam.subject }, label).filter { it.isNotBlank() }.joinToString(" · "),
            listOfNotNull(date, if (exam.start > 0) "${clock(exam.start)}–${clock(exam.end)}" else null,
                exam.rooms.takeIf { it.isNotBlank() }?.let { (if (english) "Room " else "Raum ") + it }).joinToString(" · "),
            exam.text.takeIf { it.isNotBlank() },
        ).joinToString("\n")
    }

    /** Offene Frage zu einer Prüfung (Einschätzung oder Ergebnis) und ihre Note, wie _ExamTile in Flutter. */
    fun prompt(prompts: List<NativeGradeImport.Prompt>, examId: Long) = prompts.firstOrNull { it.entry.has("examId") && it.entry.optLong("examId") == examId }
}
