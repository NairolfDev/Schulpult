package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test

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
}
