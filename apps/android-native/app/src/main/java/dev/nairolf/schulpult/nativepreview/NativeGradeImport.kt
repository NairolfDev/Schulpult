package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

/**
 * WebUntis-Notenimport und Prüfungsfragen wie GradeCalculator.syncExams/applyUntisGrades/pendingPrompts
 * und UntisGrade.collect in Flutter. Einträge bleiben im Flutter-Format (GradeEntry.toJson).
 */
internal object NativeGradeImport {
    data class Mark(val subject: String, val date: Int, val grade: Double, val text: String = "", val examType: String = "")
    data class Prompt(val entry: JSONObject, val isResult: Boolean)

    private val basic = DateTimeFormatter.BASIC_ISO_DATE
    private fun rows(a: JSONArray?) = (0 until (a?.length() ?: 0)).mapNotNull { a?.optJSONObject(it) }
    private fun dayNumber(date: LocalDate) = date.format(basic).toInt()
    private fun examDate(raw: String): LocalDate? = runCatching { if (raw.length == 8 && raw.all(Char::isDigit)) LocalDate.parse(raw, basic) else LocalDate.parse(raw.take(10)) }.getOrNull()
    private fun name(value: Any?): String = when (value) { is JSONObject -> value.optString("name").ifBlank { value.optString("longName") }; is String -> value; else -> "" }

    /** "2", "2,5", "2+" oder "3-" (1..5); + zählt 0,25 besser, - 0,25 schlechter. */
    fun parseMark(raw: String): Double? {
        val text = raw.trim()
        val number = text.replace(',', '.').filter { it.isDigit() || it == '.' }.toDoubleOrNull() ?: return null
        if (number < 1 || number > 5) return null
        return when {
            text.endsWith('+') -> (number - 0.25).coerceIn(1.0, 5.0)
            text.endsWith('-') || text.endsWith('–') -> (number + 0.25).coerceIn(1.0, 5.0)
            else -> number
        }
    }

    /** Wie GradeCategory.infer. */
    fun infer(text: String): String {
        val t = text.lowercase()
        return when {
            "schularbeit" in t || Regex("\\bsa\\b").containsMatchIn(t) || "klausur" in t -> "schoolwork"
            "mündlich" in t || "muendlich" in t || "wiederholung" in t || "oral" in t -> "oral"
            "projekt" in t || "project" in t -> "project"
            "hausübung" in t || "hü" in t || "homework" in t -> "homework"
            "mitarbeit" in t || "participation" in t -> "participation"
            else -> "test"
        }
    }

    private fun examMark(grade: Any?): String = when (grade) {
        is JSONObject -> (grade.optJSONObject("mark")?.optString("name") ?: grade.optString("name").ifBlank { grade.optString("markDisplayValue") }).trim()
        null, JSONObject.NULL -> ""
        else -> grade.toString().trim()
    }

    /** Note einer Prüfung (exams?withGrades=true) als WebUntis-Note; null ohne brauchbare Note. */
    fun fromExam(exam: JSONObject): Mark? {
        val value = parseMark(examMark(exam.opt("grade"))) ?: return null
        val subject = name(exam.opt("subject")).takeIf { it.isNotEmpty() } ?: return null
        val date = examDate(exam.opt("date")?.toString().orEmpty().ifBlank { exam.opt("examDate")?.toString().orEmpty() }) ?: return null
        return Mark(subject.uppercase(), dayNumber(date), value, exam.optString("name"), exam.optString("examType"))
    }

    /** Durchsucht beliebiges JSON nach Objekten mit mark + date; das Fach erbt von umgebenden lesson-Objekten. */
    fun collect(json: Any?): List<Mark> {
        val result = mutableListOf<Mark>()
        fun subjectOf(raw: Any?): String = when (raw) {
            is String -> raw.split(',').first().trim()
            is JSONObject -> (raw.opt("name") ?: raw.opt("shortName") ?: raw.opt("subjects") ?: "").toString().split(',').first().trim()
            is JSONArray -> if (raw.length() > 0) subjectOf(raw.opt(0)) else ""
            else -> ""
        }
        fun markValue(mark: Any?): Double? = when (mark) {
            is Number -> mark.toDouble()
            is String -> mark.replace(',', '.').filter { it.isDigit() || it == '.' }.toDoubleOrNull()
            is JSONObject -> {
                val display = mark.opt("markDisplayValue")
                val byName = mark.optString("name").replace(',', '.').toDoubleOrNull()
                when {
                    display is Number && display.toDouble() > 0 -> display.toDouble()
                    byName != null -> byName
                    else -> (mark.opt("markValue") as? Number)?.toDouble()?.takeIf { it > 0 }?.let { if (it > 10) it / 100 else it }
                }
            }
            else -> null
        }
        fun walk(node: Any?, inherited: String) {
            if (node is JSONArray) { for (i in 0 until node.length()) walk(node.opt(i), inherited); return }
            if (node !is JSONObject) return
            var subject = inherited
            (node.opt("lesson") as? JSONObject)?.let { lesson -> subjectOf(lesson.opt("subjects") ?: lesson.opt("subject")).takeIf { it.isNotEmpty() }?.let { subject = it } }
            subjectOf(node.opt("subject")).takeIf { it.isNotEmpty() }?.let { subject = it }
            if (node.has("mark") && !node.isNull("date")) {
                val value = markValue(node.opt("mark"))
                val rawDate = node.opt("date")
                val date = if (rawDate is Int) rawDate else rawDate.toString().replace("-", "").padEnd(8, '0').take(8).toIntOrNull() ?: 0
                if (value != null && value in 1.0..5.0 && subject.isNotEmpty()) {
                    val type = node.opt("examType")
                    result += Mark(subject.uppercase(), date, value, node.opt("text")?.takeIf { it != JSONObject.NULL }?.toString().orEmpty(),
                        if (type is JSONObject) type.optString("longname").ifBlank { type.optString("name") } else type?.takeIf { it != JSONObject.NULL }?.toString().orEmpty())
                }
            }
            node.keys().forEach { k -> node.opt(k).let { if (it is JSONObject || it is JSONArray) walk(it, subject) } }
        }
        walk(json, "")
        return result
    }

    private fun dayOf(entry: JSONObject) = examDate(entry.optString("date"))
    private fun hasResult(e: JSONObject) = NativeGradeMath.number(e, "actualGrade") != null || NativeGradeMath.number(e, "actualPercent") != null
    private fun entryFields(id: String, subject: String, longNames: Map<String, String>, category: String, title: String, date: String, status: String, source: String) =
        JSONObject().put("id", id).put("subject", subject).put("subjectLongName", longNames[subject].orEmpty()).put("category", category)
            .put("title", title).put("date", date).put("status", status).put("source", source).put("note", "")

    /** Abgeschlossene Prüfungen, die noch nicht im Notenbuch stehen: Eintrag „wartet auf Einschätzung“. */
    fun newExamEntries(entries: List<JSONObject>, dismissed: Set<Long>, exams: JSONArray?, now: LocalDateTime, longNames: Map<String, String> = emptyMap()): List<JSONObject> {
        val tracked = entries.filter { it.has("examId") && !it.isNull("examId") }.map { it.optLong("examId") }.toMutableSet()
        val created = mutableListOf<JSONObject>()
        for (exam in rows(exams)) {
            val id = exam.optLong("id")
            if (id == 0L || id in tracked || id in dismissed) continue
            val day = examDate(exam.opt("date")?.toString().orEmpty().ifBlank { exam.opt("examDate")?.toString().orEmpty() }) ?: continue
            val endTime = exam.optInt("endTime")
            val end = day.atTime((endTime / 100).coerceIn(0, 23), (endTime % 100).coerceIn(0, 59))
            if (end.isAfter(now)) continue
            val subject = name(exam.opt("subject")).trim().uppercase().takeIf { it.isNotEmpty() } ?: continue
            val title = exam.optString("name").ifBlank { exam.optString("examType") }
            created += entryFields("exam-$id", subject, longNames, infer("${exam.optString("examType")} ${exam.optString("name")}"), title, end.toString(), "awaitingEstimate", "exam")
                .put("examId", id)
            tracked += id
        }
        return created
    }

    /** Trägt freigegebene Noten ein: gleiches Fach am gleichen Tag füllt einen Eintrag ohne Ergebnis, sonst ein neuer Eintrag. Liefert nur Geändertes. */
    fun applyMarks(entries: List<JSONObject>, marks: List<Mark>, longNames: Map<String, String> = emptyMap()): List<JSONObject> {
        val working = entries.map { JSONObject(it.toString()) }.toMutableList()
        val changed = linkedMapOf<String, JSONObject>()
        for (mark in marks) {
            val subject = mark.subject.trim().uppercase()
            if (subject.isEmpty() || mark.date == 0 || mark.grade <= 0) continue
            val id = "wu-$subject-${mark.date}-${mark.text.hashCode()}"
            val match = working.firstOrNull { e ->
                e.optString("id") == id || (e.optString("subject") == subject && dayOf(e)?.let(::dayNumber) == mark.date && e.optString("status") != "skipped")
            }
            if (match != null) {
                if (hasResult(match)) continue
                match.put("actualGrade", mark.grade).put("status", "done")
                changed[match.optString("id")] = match
                continue
            }
            val date = examDate(mark.date.toString()) ?: continue
            val created = entryFields(id, subject, longNames, infer("${mark.examType} ${mark.text}"), mark.text.ifBlank { mark.examType }, date.atStartOfDay().toString(), "done", "webuntis")
                .put("actualGrade", mark.grade)
            working += created
            changed[id] = created
        }
        return changed.values.toList()
    }

    /** Alles zusammen: neue Prüfungen, dann Noten aus Prüfungen und gradeList. Liefert die zu speichernden Einträge. */
    fun changes(book: NativeGradeBookStore, exams: JSONArray?, grades: JSONArray?, now: LocalDateTime, longNames: Map<String, String>): List<JSONObject> {
        val dismissed = (book.snapshot().optJSONArray("dismissedExamIds") ?: JSONArray()).let { a -> (0 until a.length()).map { a.optLong(it) }.toSet() }
        val current = book.entries()
        val created = newExamEntries(current, dismissed, exams, now, longNames)
        val marks = rows(exams).mapNotNull(::fromExam) + collect(grades)
        val merged = applyMarks(current + created, marks, longNames)
        val byId = linkedMapOf<String, JSONObject>()
        created.forEach { byId[it.optString("id")] = it }
        merged.forEach { byId[it.optString("id")] = it }
        return byId.values.toList()
    }

    /** Fragen für den Notenbuch-Bildschirm: Einschätzung nach der Prüfung, Ergebnis erst nach einer weiteren Stunde des Fachs. */
    fun pending(entries: List<JSONObject>, lessons: List<Lesson>, now: LocalDateTime): List<Prompt> {
        val today = dayNumber(now.toLocalDate()); val clock = now.hour * 100 + now.minute
        val prompts = mutableListOf<Prompt>()
        for (e in entries) {
            val date = e.optString("date").let { runCatching { LocalDateTime.parse(it) }.getOrNull() ?: examDate(it)?.atStartOfDay() } ?: continue
            when (e.optString("status")) {
                "awaitingEstimate" -> if (!date.isAfter(now)) prompts += Prompt(e, false)
                "awaitingResult" -> {
                    val asked = if (e.has("lastResultPromptDate") && !e.isNull("lastResultPromptDate")) e.optInt("lastResultPromptDate") else null
                    val after = lessons.any { l ->
                        if (l.status == "cancelled" || l.subject.uppercase() != e.optString("subject")) return@any false
                        val day = examDate(l.date.toString()) ?: return@any false
                        val start = day.atTime(l.start / 100, l.start % 100)
                        start.isAfter(date) && !(l.date > today || l.date == today && l.start > clock) && (asked == null || l.date > asked)
                    }
                    if (after) prompts += Prompt(e, true)
                }
            }
        }
        return prompts.sortedBy { it.entry.optString("date") }
    }

    /** Antwort auf eine Frage; Einschätzung → wartet auf Ergebnis (oder fertig), Ergebnis → fertig. */
    fun answer(entry: JSONObject, isResult: Boolean, grade: Double?, percent: Double?): JSONObject {
        val copy = JSONObject(entry.toString())
        val (gradeKey, percentKey) = if (isResult) "actualGrade" to "actualPercent" else "estimateGrade" to "estimatePercent"
        grade?.let { copy.put(gradeKey, it) }; percent?.let { copy.put(percentKey, it) }
        copy.put("status", if (isResult || hasResult(copy)) "done" else "awaitingResult")
        return copy
    }

    fun notReturned(entry: JSONObject, now: LocalDate) = JSONObject(entry.toString()).put("lastResultPromptDate", dayNumber(now))
    fun skip(entry: JSONObject) = JSONObject(entry.toString()).put("status", "skipped")
}
