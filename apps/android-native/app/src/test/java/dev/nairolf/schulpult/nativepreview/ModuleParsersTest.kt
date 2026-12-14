package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class ModuleParsersTest {
    @Test fun recognizesNestedRecordsAndRejectsUnknownShapes() {
        assertEquals(1, ModuleParsers.records("""{"data":{"exams":[{"id":1}]}}""", listOf("exams"))?.length())
        assertEquals(0, ModuleParsers.records("[]", listOf("exams"))?.length())
        assertNull(ModuleParsers.records("{}", listOf("exams")))
    }
    @Test fun homeworkUsesLessonSubjectWithoutOverwritingExplicitSubject() {
        val result = ModuleParsers.homework("""{"data":{"lessons":[{"id":12,"subject":"Math"}],"homeworks":[{"lessonId":12},{"lessonId":12,"subject":"Physics"}]}}""")!!
        assertEquals("Math", result.getJSONObject(0).getString("subject"))
        assertEquals("Physics", result.getJSONObject(1).getString("subject"))
    }

    @Test fun watchReceivesNearestUpcomingExamWithoutGradesOrStudentData() {
        val rows = JSONArray("""[
            {"date":20261213,"name":"Past"},
            {"date":20261215,"name":"Later day"},
            {"date":20261214,"startTime":1000,"name":"Later time"},
            {"examDate":20261214,"startTime":840,"name":"Networks","subject":{"name":"NVS"},"grade":"1","studentId":42}
        ]""")
        val today = LocalDate.of(2026, 12, 14)
        val payload = PlatformHooks.buildWearPayload(emptyList(), rows, "en", today)
        val exam = payload.getJSONObject("exam")
        assertEquals("en", payload.getString("lang"))
        assertEquals("2026-12-14", exam.getString("date"))
        assertEquals("NVS", exam.getString("sub"))
        assertEquals("Networks", exam.getString("title"))
        assertFalse(exam.has("grade"))
        assertFalse(exam.has("studentId"))
        assertNull(PlatformHooks.upcomingWearExam(rows, LocalDate.of(2026, 12, 16)))
    }
}
