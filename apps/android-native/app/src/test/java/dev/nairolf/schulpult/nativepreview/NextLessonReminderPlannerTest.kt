package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.assertEquals
import org.junit.Test
import java.time.ZonedDateTime

class NextLessonReminderPlannerTest {
    private val now = ZonedDateTime.parse("2026-12-07T08:00:00+01:00[Europe/Vienna]")

    @Test
    fun keepsOnlyFutureTriggersOnTodayAndTomorrow() {
        val lessons = listOf(
            lesson(1, start = 805),
            lesson(2, start = 810, status = "cancelled"),
            lesson(3, start = 825),
            lesson(4, day = 20261208, start = 805),
            lesson(5, day = 20261209, start = 805),
            lesson(6, start = 899),
        )
        val reminders = NextLessonReminderPlanner.plan(lessons, now, english = true)

        assertEquals(listOf(3L, 4L), reminders.map { it.lessonId })
        assertEquals(now.plusMinutes(20).toInstant(), reminders.first().at)
        assertEquals("Mathematics in 5 min", reminders.first().title)
        assertEquals("Room 210 · Miller", reminders.first().body)
    }

    @Test
    fun mergesConsecutiveMatchingPeriodsAndKeepsChangedRoomsSeparate() {
        val lessons = listOf(
            lesson(1, start = 900).copy(end = 940),
            lesson(2, start = 950).copy(end = 1030),
            lesson(3, start = 1040).copy(end = 1110, room = "211"),
            lesson(4, start = 1120, status = "changed").copy(room = "211"),
            lesson(5, day = 20261208, start = 900),
        ).reversed()
        val reminders = NextLessonReminderPlanner.plan(lessons, now, english = false, leadMinutes = 10)

        assertEquals(listOf(1L, 3L, 4L, 5L), reminders.map { it.lessonId })
        assertEquals(now.plusMinutes(50).toInstant(), reminders.first().at)
        assertEquals("Mathematics in 10 Min.", reminders.first().title)
        assertEquals("Raum 211 · Miller", reminders[1].body)
    }

    @Test
    fun rejectsInvalidPeriodsAndClampsLeadMinutes() {
        val lessons = listOf(
            lesson(1, start = 900).copy(end = 850),
            lesson(2, start = 900, day = 20261301),
            lesson(3, start = 900),
        )
        assertEquals(
            now.plusMinutes(30).toInstant(),
            NextLessonReminderPlanner.plan(lessons, now, english = true, leadMinutes = 90).single().at,
        )
        assertEquals(
            now.plusMinutes(59).toInstant(),
            NextLessonReminderPlanner.plan(lessons, now, english = true, leadMinutes = 0).single().at,
        )
    }

    private fun lesson(id: Long, day: Int = 20261207, start: Int, status: String = "normal") =
        Lesson(id, day, start, 1200, "Math", "210", "Miller", "Mathematics", status)
}
