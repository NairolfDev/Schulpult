package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime

class NativeGradeImportTest {
    private val now = LocalDateTime.of(2026, 12, 15, 12, 0)

    @Test fun marksParseLikeFlutter() {
        assertEquals(2.0, NativeGradeImport.parseMark("2")!!, 0.0)
        assertEquals(2.5, NativeGradeImport.parseMark("2,5")!!, 0.0)
        assertEquals(1.75, NativeGradeImport.parseMark("2+")!!, 0.0)
        assertEquals(3.25, NativeGradeImport.parseMark("3-")!!, 0.0)
        assertNull(NativeGradeImport.parseMark("7")); assertNull(NativeGradeImport.parseMark("x"))
    }

    @Test fun categoriesAreInferred() {
        assertEquals("schoolwork", NativeGradeImport.infer("2. SA Mathe"))
        assertEquals("oral", NativeGradeImport.infer("Wiederholung"))
        assertEquals("test", NativeGradeImport.infer("Überprüfung"))
    }

    @Test fun collectWalksNestedGradeList() {
        val json = JSONObject("""{"data":{"lessons":[{"lesson":{"subjects":"M, E"},"grades":[
            {"date":"2026-12-01","mark":{"name":"2","markDisplayValue":0},"text":"SA","examType":{"longname":"Schularbeit"}},
            {"date":20261202,"mark":{"markValue":300},"subject":{"name":"d"}},
            {"date":20261203,"mark":9}]}]}}""")
        val marks = NativeGradeImport.collect(JSONArray().put(json))
        assertEquals(listOf("M", "D"), marks.map { it.subject })
        assertEquals(20261201, marks[0].date); assertEquals("Schularbeit", marks[0].examType)
        assertEquals(3.0, marks[1].grade, 0.0)
    }

    @Test fun finishedExamsBecomeEntriesOnceAndDismissedStayAway() {
        val exams = JSONArray("""[
          {"id":1,"date":20261210,"endTime":950,"subject":{"name":"m"},"name":"SA"},
          {"id":2,"examDate":20261220,"endTime":950,"subject":"E"},
          {"id":3,"date":20261211,"endTime":950,"subject":"D"},
          {"id":0,"date":20261211,"endTime":950,"subject":"D"}]""")
        val made = NativeGradeImport.newExamEntries(emptyList(), setOf(3), exams, now, mapOf("M" to "Mathematik"))
        assertEquals(listOf("exam-1"), made.map { it.getString("id") })
        assertEquals("awaitingEstimate", made[0].getString("status")); assertEquals("schoolwork", made[0].getString("category"))
        assertEquals("2026-12-10T09:50", made[0].getString("date")); assertEquals("Mathematik", made[0].getString("subjectLongName"))
        assertTrue(NativeGradeImport.newExamEntries(made, emptySet(), exams, now).none { it.getLong("examId") == 1L })
    }

    @Test fun marksFillMatchingEntryOrCreateNewOne() {
        val entries = listOf(
            JSONObject("""{"id":"exam-1","subject":"M","date":"2026-12-10T09:50","status":"awaitingResult","examId":1}"""),
            JSONObject("""{"id":"x","subject":"E","date":"2026-12-05","status":"done","actualGrade":1}"""))
        val changed = NativeGradeImport.applyMarks(entries, listOf(
            NativeGradeImport.Mark("M", 20261210, 2.0, "SA"),
            NativeGradeImport.Mark("E", 20261205, 4.0),
            NativeGradeImport.Mark("D", 20261201, 3.0, "Test")))
        assertEquals(2, changed.size)
        assertEquals("done", changed[0].getString("status")); assertEquals(2.0, changed[0].getDouble("actualGrade"), 0.0)
        assertEquals("webuntis", changed[1].getString("source")); assertEquals("D", changed[1].getString("subject"))
        // zweiter Lauf ändert nichts
        assertTrue(NativeGradeImport.applyMarks(changed + entries[1], listOf(NativeGradeImport.Mark("D", 20261201, 3.0, "Test"))).isEmpty())
    }

    @Test fun examGradeBecomesMark() {
        val mark = NativeGradeImport.fromExam(JSONObject("""{"date":20261210,"subject":{"name":"m"},"name":"SA","grade":{"mark":{"name":"2+"}}}"""))!!
        assertEquals("M", mark.subject); assertEquals(1.75, mark.grade, 0.0)
        assertNull(NativeGradeImport.fromExam(JSONObject("""{"date":20261210,"subject":"M"}""")))
    }

    @Test fun promptsFollowFlutterRules() {
        val estimate = JSONObject("""{"id":"a","subject":"M","date":"2026-12-10T09:50","status":"awaitingEstimate"}""")
        val result = JSONObject("""{"id":"b","subject":"M","date":"2026-12-10T09:50","status":"awaitingResult"}""")
        val future = JSONObject("""{"id":"c","subject":"M","date":"2026-12-20T09:50","status":"awaitingEstimate"}""")
        val none = NativeGradeImport.pending(listOf(estimate, result, future), emptyList(), now)
        assertEquals(listOf("a"), none.map { it.entry.getString("id") })
        val lesson = Lesson(1, 20261211, 800, 850, "M", "", "", "", "regular")
        val withLesson = NativeGradeImport.pending(listOf(estimate, result), listOf(lesson), now)
        assertEquals(listOf(false, true), withLesson.map { it.isResult })
        val asked = JSONObject(result.toString()).put("lastResultPromptDate", 20261211)
        assertTrue(NativeGradeImport.pending(listOf(asked), listOf(lesson), now).isEmpty())
        assertTrue(NativeGradeImport.pending(listOf(result), listOf(lesson.copy(status = "cancelled")), now).isEmpty())
        assertTrue(NativeGradeImport.pending(listOf(result), listOf(lesson.copy(date = 20261216)), now).isEmpty())
    }

    @Test fun answersMoveStatusAndStoreDismissedExam() {
        val estimate = JSONObject("""{"id":"exam-1","subject":"M","date":"2026-12-10T09:50","status":"awaitingEstimate","examId":1}""")
        val rated = NativeGradeImport.answer(estimate, false, 2.0, null)
        assertEquals("awaitingResult", rated.getString("status")); assertEquals(2.0, rated.getDouble("estimateGrade"), 0.0)
        val done = NativeGradeImport.answer(rated, true, null, 80.0)
        assertEquals("done", done.getString("status")); assertEquals(80.0, done.getDouble("actualPercent"), 0.0)
        assertEquals(20261215, NativeGradeImport.notReturned(rated, LocalDate.of(2026, 12, 15)).getInt("lastResultPromptDate"))
        assertEquals("skipped", NativeGradeImport.skip(estimate).getString("status"))
        val store = NativeGradeBookStore(object : NativeGradeBookStore.Storage {
            val m = mutableMapOf<String, String>(); override fun read(key: String) = m[key]; override fun write(key: String, value: String) { m[key] = value }
        }, Credentials("s.example", "school", "u", "p"))
        store.upsertAll(listOf(estimate))
        store.delete("exam-1")
        assertTrue(store.entries().isEmpty())
        assertEquals(listOf(1L), store.snapshot().getJSONArray("dismissedExamIds").let { a -> (0 until a.length()).map { a.getLong(it) } })
        assertTrue(NativeGradeImport.newExamEntries(store.entries(), setOf(1L), JSONArray("""[{"id":1,"date":20261210,"endTime":950,"subject":"M"}]"""), now).isEmpty())
    }
}
