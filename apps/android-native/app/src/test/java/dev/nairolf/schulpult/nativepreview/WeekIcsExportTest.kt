package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test
import java.time.Instant

class WeekIcsExportTest {
    private val lesson = Lesson(42, 20261207, 800, 850, "M", "Raum, 1", "A; B", "Mathe", "normal")
    private val stamp = Instant.parse("2026-01-01T00:00:00Z")
    @Test fun exportsViennaTimesAndSkipsCancelled() {
        val ics = WeekIcsExport.build(listOf(lesson, lesson.copy(id = 43, status = "cancelled")), stamp)
        assertTrue(ics.contains("UID:lesson-42-20261207-800@units\r\n"))
        assertTrue(ics.contains("DTSTART:20261207T070000Z\r\nDTEND:20261207T075000Z"))
        assertTrue(ics.contains("LOCATION:Raum\\, 1\r\nDESCRIPTION:A\\; B"))
        assertFalse(ics.contains("lesson-43"))
        assertTrue(ics.endsWith("END:VCALENDAR\r\n"))
        assertFalse(ics.replace("\r\n", "").contains('\n'))
        assertTrue(WeekIcsExport.build(listOf(lesson.copy(date = 20260601)), stamp).contains("DTSTART:20260601T060000Z"))
    }
    @Test fun escapesAndFoldsUtf8WithoutBreakingCharacters() {
        val ics = WeekIcsExport.build(listOf(lesson.copy(longName = "ä".repeat(60) + "\\,;\r\nNEXT:bad")), stamp)
        assertTrue(ics.contains("\\\\\\,\\;\\nNEXT:bad"))
        assertTrue(ics.split("\r\n").all { it.toByteArray(Charsets.UTF_8).size <= 75 })
        assertEquals("ä".repeat(60), ics.replace("\r\n ", "").substringAfter("SUMMARY:").substringBefore("\\\\"))
    }
    @Test(expected = Exception::class) fun rejectsInvalidTimes() {
        WeekIcsExport.build(listOf(lesson.copy(end = 700)), stamp)
    }
}
