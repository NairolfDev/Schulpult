package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test
import java.time.*

class PlannerRemindersTest {
    private val now = ZonedDateTime.parse("2026-03-27T08:00:00+01:00[Europe/Vienna]")
    @Test fun tapOnReminderOpensItsOwnArea() {
        assertEquals(PlannerReminderScheduler.OPEN_EDUVIDUAL, PlannerReminderScheduler.openAction(PlannerReminders.Kind.EDU.name))
        assertEquals(PlannerReminderScheduler.OPEN_ABSENCES, PlannerReminderScheduler.openAction("excuse"))
        assertEquals(PlannerReminderScheduler.OPEN_PLANNER, PlannerReminderScheduler.openAction(PlannerReminders.Kind.EXAM.name))
        assertEquals(PlannerReminderScheduler.OPEN_PLANNER, PlannerReminderScheduler.openAction(""))
    }
    @Test fun plansFutureGroupedRemindersAcrossDst() {
        val due = LocalDate.of(2026, 3, 30)
        val input = PlannerReminders.Input(now, true, PlannerReminders.Settings(exams = true, homework = true, todos = true), exams = listOf(PlannerReminders.Exam("1", due, "Math")), homework = listOf(PlannerReminders.Homework("a", due, "Math", "Page 1"), PlannerReminders.Homework("b", due, "English"), PlannerReminders.Homework("c", due, "Math", done = true)), todos = listOf(PlannerReminders.Todo("t", "Read", now.plusDays(1)), PlannerReminders.Todo("done", "Done", now.plusDays(1), done = true)))
        val result = PlannerReminders.plan(input)
        assertEquals(3, result.size)
        val hw = result.single { it.kind == PlannerReminders.Kind.HOMEWORK }
        assertEquals(ZonedDateTime.parse("2026-03-29T18:00:00+02:00[Europe/Vienna]").toInstant(), hw.at)
        assertEquals("Homework: Math, English", hw.title)
        assertEquals(result, PlannerReminders.plan(input))
    }
    @Test fun mapsSnapshotsAndFiltersLocallyCompletedHomework() {
        val exams = org.json.JSONArray("""[{"id":9,"date":20260330,"subject":{"name":"Math"}}]""")
        val homework = org.json.JSONArray("""[{"id":3,"dueDate":20260330,"subject":"Math","text":"page 1"},{"id":4,"dueDate":20260330,"subject":"Art"}]""")
        val planner = org.json.JSONObject("""{"homeworkDone":[3],"todos":[{"id":"t","title":"Study","remindAt":"2026-03-28T10:00","checklist":[{"done":true},{"done":false}]}]}""")
        val input = PlannerReminderInput.build(now, true, PlannerReminders.Settings(exams = true, homework = true, todos = true), emptyList(), exams, homework, planner)
        val result = PlannerReminders.plan(input)
        assertEquals(3, result.size)
        assertEquals("Homework: Art", result.single { it.kind == PlannerReminders.Kind.HOMEWORK }.title)
        assertEquals("1/2", result.single { it.kind == PlannerReminders.Kind.TODO }.body)
    }
    @Test fun limitsPlanAndKeepsThirtyTodos() {
        val todos = (1..40).map { PlannerReminders.Todo("$it", "Task $it", now.plusMinutes(it.toLong())) }
        val exams = (1..50).map { PlannerReminders.Exam("$it", now.toLocalDate().plusDays(2), "Exam $it") }
        val result = PlannerReminders.plan(PlannerReminders.Input(now, false, PlannerReminders.Settings(todos = true, exams = true), exams = exams, todos = todos))
        assertEquals(60, result.size)
        assertEquals(30, result.count { it.kind == PlannerReminders.Kind.TODO })
    }

    @Test fun groupsOpenExcusesOnTheConfiguredEveningAndReadsSyncedUniversalTimes() {
        val absences = org.json.JSONArray("""[
            {"startDate":20260325,"endDate":20260325,"deadline":"2026-03-30","isExcused":false},
            {"startDate":20260326,"endDate":20260326,"deadline":"2026-03-30","isExcused":false},
            {"startDate":20260324,"deadline":"2026-03-31","isExcused":true},
            {"startDate":20260322,"deadline":"2026-04-01"}
        ]""")
        val planner = org.json.JSONObject("""{"todos":[{"id":"t","title":"Study","remindAt":"2026-03-28T15:00:00Z"}]}""")
        val settings = PlannerReminders.Settings(todos = true, excuse = true, eveningTime = LocalTime.of(19, 30))
        val input = PlannerReminderInput.build(now, false, settings, emptyList(), null, null, planner, absences)
        val result = PlannerReminders.plan(input)
        val excuse = result.single { it.kind == PlannerReminders.Kind.EXCUSE }
        assertEquals(Instant.parse("2026-03-29T17:30:00Z"), excuse.at)
        assertEquals("units://absences", excuse.destination)
        assertEquals(Instant.parse("2026-03-28T15:00:00Z"), result.single { it.kind == PlannerReminders.Kind.TODO }.at)
    }
    @Test fun remindsEveningBeforeOpenEduvidualDeadlineOnly() {
        val due = PlannerReminders.EduDue(7, "Mathe", "Blatt 1", ZonedDateTime.parse("2026-03-30T09:00:00+02:00[Europe/Vienna]").toInstant())
        val past = PlannerReminders.EduDue(8, "Mathe", "Alt", now.minusDays(1).toInstant())
        val on = PlannerReminders.plan(PlannerReminders.Input(now, false, PlannerReminders.Settings(edu = true), eduDue = listOf(due, past)))
        val reminder = on.single()
        assertEquals(PlannerReminders.Kind.EDU, reminder.kind)
        assertEquals(ZonedDateTime.parse("2026-03-29T18:00:00+02:00[Europe/Vienna]").toInstant(), reminder.at)
        assertTrue(reminder.body.startsWith("Mathe · Blatt 1"))
        assertTrue(PlannerReminders.plan(PlannerReminders.Input(now, false, PlannerReminders.Settings(), eduDue = listOf(due))).isEmpty())
        // Due within the same evening: the evening before has passed, so no late reminder appears.
        val soon = due.copy(id = 9, at = now.plusHours(2).toInstant())
        assertTrue(PlannerReminders.plan(PlannerReminders.Input(now, false, PlannerReminders.Settings(edu = true), eduDue = listOf(soon))).isEmpty())
    }
    @Test fun eduvidualReminderPointsAtItsAssignment() {
        val due = PlannerReminders.EduDue(7, "Mathe", "Blatt 1", ZonedDateTime.parse("2026-03-30T09:00:00+02:00[Europe/Vienna]").toInstant(), courseId = 42)
        val reminder = PlannerReminders.plan(PlannerReminders.Input(now, false, PlannerReminders.Settings(edu = true), eduDue = listOf(due))).single()
        assertEquals(7L, reminder.assignment)
        assertEquals(42L, reminder.course)
    }
}
