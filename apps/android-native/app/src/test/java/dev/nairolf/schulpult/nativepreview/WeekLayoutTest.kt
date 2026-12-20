package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test

class WeekLayoutTest {
    private fun l(start: Int, end: Int, subject: String = "D") = Lesson(1, 20261214, start, end, subject, "R", "T", subject, "normal")
    private val week = listOf(l(800, 850), l(850, 940), l(955, 1045), l(800, 940, "AM"))
    private val rows = WeekLayout.rows(week)

    @Test fun rowsFollowLessonStarts() {
        assertEquals(listOf(480, 530, 595), rows.map { it.start })
        assertEquals(listOf(530, 580, 645), rows.map { it.end })
    }
    @Test fun doubleLessonSpansTwoRows() {
        assertEquals(0..1, WeekLayout.span(rows, week[3]))
        assertEquals(0..0, WeekLayout.span(rows, week[0]))
    }
    @Test fun breakAddsGapOnlyWhereTimeIsMissing() {
        assertEquals(60f, WeekLayout.top(rows, 1, 60f, 10f), 0.01f)
        assertEquals(130f, WeekLayout.top(rows, 2, 60f, 10f), 0.01f)
        assertEquals(120f, WeekLayout.height(rows, 0..1, 60f, 10f), 0.01f)
    }
    @Test fun nowLineSitsInsideRowOrNullOutside() {
        assertEquals(30f, WeekLayout.nowY(rows, 505, 60f, 10f)!!, 0.01f)
        assertNull(WeekLayout.nowY(rows, 400, 60f, 10f))
        assertNull(WeekLayout.nowY(rows, 700, 60f, 10f))
        assertTrue(WeekLayout.nowY(rows, 590, 60f, 10f)!! > 120f)
    }
    @Test fun emptyWeekHasNoRows() { assertTrue(WeekLayout.rows(emptyList()).isEmpty()) }
    @Test fun subjectColorIsStableAndCool() {
        assertEquals(subjectHueIndex("GGP"), subjectHueIndex(" ggp "))
        assertEquals(7, subjectHueIndex(""))
        assertEquals(subjectTint("AM", false).stripe, subjectTint("am", false).stripe)
        // Kein Lila/Violett: Blauanteil darf nie deutlich über Grün liegen UND Rot hoch sein.
        for (s in listOf("A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L")) for (dark in listOf(false, true)) {
            val c = subjectTint(s, dark).stripe
            assertFalse("violett: $s", c.blue > c.green && c.red > c.green)
        }
    }
    @Test fun concurrentLessonsSplitColumns() {
        val a = l(800, 940, "AM")
        val b = l(800, 850, "D")
        val c = l(850, 940, "E")
        val d = l(955, 1045, "GGP")
        val placements = WeekLayout.layoutDay(listOf(a, b, c, d), rows)
        val bySubject = placements.associateBy { it.lesson.subject }
        assertEquals(2, bySubject.getValue("AM").columns)
        assertEquals(2, bySubject.getValue("D").columns)
        assertEquals(2, bySubject.getValue("E").columns)
        assertEquals(0, bySubject.getValue("AM").column)
        assertEquals(1, bySubject.getValue("D").column)
        assertEquals(1, bySubject.getValue("E").column)
        assertEquals(1, bySubject.getValue("GGP").columns)
        assertEquals(0, bySubject.getValue("GGP").column)
    }
}
