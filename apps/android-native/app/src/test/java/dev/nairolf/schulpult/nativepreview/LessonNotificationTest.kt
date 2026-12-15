package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDateTime

class LessonNotificationTest {
    private fun lesson(id: Long, start: Int, end: Int, status: String = "") = Lesson(id, 20261207, start, end, "Math", "", "", "", status)
    @Test fun excludesCancelledAndInvalidPeriodsAndSorts() {
        val periods = LessonNotification.periods(listOf(lesson(2, 1000, 1050), lesson(3, 1100, 1050), lesson(4, 900, 950, "cancelled"), lesson(1, 800, 850)))
        assertEquals(listOf(1L, 2L), periods.map { it.lesson.id })
        assertEquals(LocalDateTime.of(2026, 12, 7, 8, 50), periods.first().end)
    }
}
