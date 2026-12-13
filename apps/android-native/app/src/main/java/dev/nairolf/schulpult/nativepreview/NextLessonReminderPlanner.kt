package dev.nairolf.schulpult.nativepreview

import java.time.Instant
import java.time.ZonedDateTime
import java.time.temporal.ChronoUnit

internal object NextLessonReminderPlanner {
    const val DEFAULT_LEAD_MINUTES = 5

    data class Reminder(
        val lessonId: Long,
        val at: Instant,
        val startsAt: Instant,
        val title: String,
        val body: String,
    )

    fun plan(
        lessons: List<Lesson>,
        now: ZonedDateTime,
        english: Boolean,
        leadMinutes: Int = DEFAULT_LEAD_MINUTES,
    ): List<Reminder> {
        val today = now.toLocalDate()
        val tomorrow = today.plusDays(1)
        val lead = leadMinutes.coerceIn(1, 30)
        val blocks = mutableListOf<LessonNotification.Period>()
        val periods = LessonNotification.periods(lessons)
            .filter { it.start.toLocalDate() in today..tomorrow }
            .sortedWith(compareBy({ it.start }, { it.end }, { it.lesson.id }))

        for (period in periods) {
            val index = blocks.indexOfLast { previous ->
                previous.start.toLocalDate() == period.start.toLocalDate() &&
                    !period.start.isBefore(previous.end) &&
                    !period.start.isAfter(previous.end.plusMinutes(15)) &&
                    sameLesson(previous.lesson, period.lesson)
            }
            if (index >= 0) {
                blocks[index] = blocks[index].copy(end = period.end)
            } else {
                blocks.add(period)
            }
        }

        return blocks.mapNotNull { period ->
            val startsAt = period.start.atZone(now.zone).toInstant()
            val at = startsAt.minus(lead.toLong(), ChronoUnit.MINUTES)
            if (!at.isAfter(now.toInstant())) return@mapNotNull null
            val lesson = period.lesson
            val subject = lesson.longName.ifBlank { lesson.subject.ifBlank { "–" } }
            val room = lesson.room.takeUnless(String::isBlank)?.let { if (english) "Room $it" else "Raum $it" }
            Reminder(
                lesson.id,
                at,
                startsAt,
                if (english) "$subject in $lead min" else "$subject in $lead Min.",
                listOfNotNull(room, lesson.teacher.takeUnless(String::isBlank)).joinToString(" · "),
            )
        }.distinct().sortedBy { it.at }
    }

    private fun sameLesson(first: Lesson, second: Lesson): Boolean =
        first.subject == second.subject &&
            first.longName == second.longName &&
            first.room == second.room &&
            first.teacher == second.teacher &&
            first.status == second.status
}
