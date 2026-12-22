package dev.nairolf.schulpult.nativepreview

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDateTime

class NowStateTest {
    private val tuesday = 20261215
    private var ids = 0L
    private fun l(start: Int, end: Int, subject: String, date: Int = tuesday, status: String = "normal", room: String = "112") =
        Lesson(++ids, date, start, end, subject, room, "MAY", "", status)
    private fun at(hour: Int, minute: Int, second: Int = 0, day: Int = 15) = LocalDateTime.of(2026, 12, day, hour, minute, second)
    private val de = Copy(false)
    private val en = Copy(true)
    private val day = listOf(l(955, 1045, "GGP"), l(1045, 1135, "AM"), l(1345, 1525, "SYP"), l(800, 940, "DBI"))

    @Test fun runningLessonCountsDownAndNamesTheNextOne() {
        val s = nowState(day, at(10, 20))
        assertEquals("GGP", s.running?.subject); assertEquals("AM", s.upcoming?.subject)
        assertEquals(25, s.minutes); assertEquals(50, s.length); assertEquals(25, s.passed); assertEquals(0.5f, s.elapsed, 0.001f)
        assertEquals("25" to "Minuten", nowNumber(s, de)); assertEquals("25" to "minutes", nowNumber(s, en))
        assertEquals("bis AM in Raum 112", nowTarget(s, de)); assertEquals("until AM in room 112", nowTarget(s, en))
    }

    @Test fun secondsRoundUpSoTheLastMinuteIsNeverZero() {
        assertEquals(1, nowState(day, at(10, 44, 59)).minutes)
        assertEquals("1" to "Minute", nowNumber(nowState(day, at(10, 44, 1)), de))
        assertEquals("AM", nowState(day, at(10, 45)).running?.subject)
        assertEquals(50, nowState(day, at(10, 45)).minutes)
    }

    @Test fun breaksAndTheLastLessonSayWhatTheyCountTo() {
        val beforeLunch = nowState(day, at(11, 30))
        assertEquals("bis zur Pause, danach SYP in Raum 112", nowTarget(beforeLunch, de))
        val lunch = nowState(day, at(12, 0))
        assertNull(lunch.running); assertEquals("SYP", lunch.upcoming?.subject); assertEquals(105, lunch.minutes); assertEquals(0f, lunch.elapsed, 0f)
        assertEquals("bis Schulschluss", nowTarget(nowState(day, at(15, 0)), de))
    }

    @Test fun beforeSchoolCountsToTheFirstLesson() {
        val s = nowState(day, at(7, 35))
        assertEquals("DBI", s.upcoming?.subject); assertEquals(25, s.minutes); assertFalse(s.free)
        assertEquals("7:59" to "Stunden", nowNumber(nowState(day, at(0, 1)), de))
    }

    @Test fun afterSchoolIsFreeWithTheNextSchoolDay() {
        val friday = 20261218; val monday = 20261221
        val s = nowState(day + l(800, 850, "D", friday, "cancelled") + l(900, 950, "E", friday) + l(800, 850, "M", monday), at(15, 25))
        assertTrue(s.free); assertEquals(0, s.minutes); assertEquals("E", s.nextDay?.subject)
        assertEquals("Frei", nowNumber(s, de).first); assertEquals("", nowNumber(s, de).second)
        assertEquals("Freitag, 09:00: E in Raum 112", nowTarget(s, de)); assertEquals("Friday, 09:00: E in room 112", nowTarget(s, en))
        assertEquals("Morgen, 08:00: M", nowTarget(nowState(listOf(l(800, 850, "M", 20261216, room = "")), at(16, 0)), de))
    }

    @Test fun holidaysAndEmptyPlansNeverShowNumbers() {
        for (lessons in listOf(emptyList(), day.map { it.copy(status = "cancelled") }, listOf(l(800, 850, "M", 20261201)))) {
            val s = nowState(lessons, at(10, 20))
            assertTrue(s.free); assertNull(s.nextDay); assertEquals(0, s.minutes); assertEquals(0f, s.elapsed, 0f)
            assertEquals("Frei" to "", nowNumber(s, de)); assertEquals("", nowTarget(s, de))
        }
        // Mehr als eine Woche entfernt: mit Datum statt nur Wochentag.
        assertEquals("Donnerstag, 7. Januar, 08:00: M in Raum 112", nowTarget(nowState(listOf(l(800, 850, "M", 20270107)), at(10, 0)), de))
    }

    @Test fun simultaneousLessonsTakeTheOneThatTakesPlace() {
        val a = l(955, 1045, "GGP", status = "cancelled"); val b = l(955, 1045, "E", status = "changed")
        assertEquals("E", nowState(listOf(a, b), at(10, 0)).running?.subject)
        assertEquals("E", nowState(listOf(b, a), at(10, 0)).running?.subject)
        // Im Raster stehen trotzdem beide nebeneinander.
        val placed = WeekLayout.layoutDay(listOf(a, b), WeekLayout.rows(listOf(a, b)))
        assertEquals(listOf(2, 2), placed.map { it.columns }); assertEquals(setOf(0, 1), placed.map { it.column }.toSet())
        // Eine entfallene Stunde ist auch nie „als Nächstes“.
        assertEquals("AM", nowState(listOf(l(955, 1045, "GGP"), l(1045, 1135, "D", status = "cancelled"), l(1140, 1230, "AM")), at(10, 0)).upcoming?.subject)
    }

    @Test fun brokenTimesDoNotCrash() {
        val s = nowState(listOf(l(1000, 1000, "X"), l(1100, 1000, "Y")), at(10, 0))
        assertNull(s.running); assertEquals(0f, s.elapsed, 0f); assertTrue(s.minutes >= 0)
    }

    @Test fun elapsedShadeKeepsTextReadableOnEverySubjectColor() {
        fun contrast(a: Color, b: Color): Float { val x = a.luminance(); val y = b.luminance(); return (maxOf(x, y) + 0.05f) / (minOf(x, y) + 0.05f) }
        val fills = (0 until 60).map { subjectPair(Look.BLOCK, true, "S$it", null) } + listOf(0xFFFFFF, 0x000000, 0x767676, 0x777777, 0xFFEE00).map { subjectPair(Look.BLOCK, true, "", it) }
        fills.forEach { (fill, on) -> assertTrue("$fill", contrast(elapsedShade(fill, on), on) >= 4.5f) }
    }

    @Test fun narrowWeeksFallBackToTheDayView() {
        assertTrue(weekFits(Look.LINIE, 5, 1, 390f, 1f))
        assertTrue(weekFits(Look.HEFT, 5, 2, 390f, 1f)); assertFalse(weekFits(Look.HEFT, 5, 3, 390f, 1f))
        assertFalse(weekFits(Look.BLOCK, 7, 2, 390f, 1f)); assertFalse(weekFits(Look.LINIE, 5, 2, 390f, 2f))
        assertTrue(weekFits(Look.LINIE, 5, 3, 1000f, 1f))
    }
}
