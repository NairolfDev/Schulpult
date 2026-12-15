package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.ZoneId

class CalendarSyncTest {
    private val zone = ZoneId.of("Europe/Vienna")
    private val now = Instant.parse("2026-12-10T06:00:00Z")
    private fun lesson(date: Int, start: Int, end: Int, status: String, subject: String = "M") = Lesson(1, date, start, end, subject, "R1", "Mei", "Mathematik", status)
    private fun desired(lessons: List<Lesson> = emptyList(), exams: JSONArray? = null, hw: JSONArray? = null, edu: List<WearExtras.Due> = emptyList()) =
        CalendarSync.desired(now, true, lessons, exams, hw, edu, zone)

    @Test fun cancelledChangedAndLateStartBecomeEntries() {
        val entries = desired(listOf(
            lesson(20261214, 800, 850, "normal"), lesson(20261215, 800, 850, "normal"),
            lesson(20261214, 900, 950, "cancelled"), lesson(20261215, 855, 945, "changed"),
            lesson(20261216, 905, 955, "normal"), lesson(20261216, 1000, 1050, "normal"),
        ))
        assertEquals(listOf("untis-cancel-20261214-900-M", "untis-late-20261216", "untis-subst-20261215-855-M"), entries.map { it.key }.sorted())
        assertEquals("Entfall: Mathematik", entries.first { it.key.startsWith("untis-cancel") }.title)
        assertEquals(60, entries.first { it.key.startsWith("untis-late") }.alarmMinutes)
    }

    @Test fun doublePeriodsBecomeOneEntry() {
        val entries = desired(listOf(
            lesson(20261214, 800, 850, "normal"),
            lesson(20261215, 900, 950, "cancelled"), lesson(20261215, 955, 1045, "cancelled"),  // double period, 5 min break
            lesson(20261216, 900, 950, "cancelled"), lesson(20261216, 1100, 1150, "cancelled"), // gap too large: two entries
            lesson(20261217, 900, 950, "cancelled"), lesson(20261217, 950, 1040, "cancelled", subject = "E"), // other subject
        )).filter { it.key.startsWith("untis-cancel") }
        val double = entries.single { it.key == "untis-cancel-20261215-900-M" }
        assertEquals(CalendarSync.mergeConsecutive(listOf(lesson(20261215, 900, 950, "x"), lesson(20261215, 955, 1045, "x"))).single().end, 1045)
        assertTrue(double.endMs - double.startMs == 105 * 60_000L)
        assertEquals(2, entries.count { it.key.startsWith("untis-cancel-20261216") })
        assertEquals(2, entries.count { it.key.startsWith("untis-cancel-20261217") })
    }

    @Test fun examsHomeworkAndEduAreDatedAndPastOnesDropped() {
        val exams = JSONArray().put(JSONObject().put("id", 5).put("date", 20261220).put("name", "Test").put("examType", "Schularbeit"))
            .put(JSONObject().put("id", 6).put("date", 20261201).put("name", "Alt"))
        val hw = JSONArray().put(JSONObject().put("id", 9).put("dueDate", 20261218).put("subject", "D").put("text", "Aufsatz\nzweite Zeile"))
        val edu = listOf(WearExtras.Due("Kurs", "Bericht", Instant.parse("2026-12-19T10:00:00Z"), 42), WearExtras.Due("Kurs", "Alt", Instant.parse("2026-12-01T10:00:00Z"), 43))
        val out = desired(exams = exams, hw = hw, edu = edu).associateBy { it.key }
        assertEquals(setOf("untis-exam-5-20261220", "untis-hw-9", "edu-42"), out.keys)
        assertTrue(out.getValue("untis-exam-5-20261220").allDay)
        assertEquals("Schularbeit: Test", out.getValue("untis-exam-5-20261220").title)
        assertEquals("Abgabe: D – Aufsatz", out.getValue("untis-hw-9").title)
        assertEquals(60_000, out.getValue("edu-42").endMs - out.getValue("edu-42").startMs)
    }

    @Test fun syncCreatesUpdatesSkipsUnchangedAndKeepsUserDeletions() {
        val a = CalendarEntry("untis-exam-1-20261220", "A", 1_800_000_000_000, 1_800_003_600_000)
        val b = CalendarEntry("untis-hw-2", "B", 1_800_000_000_000, 1_800_003_600_000)
        val calls = mutableListOf<String?>()
        var n = 0
        val first = CalendarSync.sync(listOf(a, b), emptyMap(), now, true, emptySet()) { _, id -> calls += id; "e${++n}" }
        assertEquals(listOf(null, null), calls)
        calls.clear()
        val second = CalendarSync.sync(listOf(a, b.copy(title = "B2")), first, now, true, emptySet()) { _, id -> calls += id; id }
        assertEquals(listOf("e2"), calls)
        assertEquals("B2", second.getValue("untis-hw-2").entry.title)
        // the user deleted b: update reports null -> stays deleted afterwards
        val gone = CalendarSync.sync(listOf(a, b.copy(title = "B3")), second, now, true, emptySet()) { _, _ -> null }
        assertNull(gone.getValue("untis-hw-2").id)
        calls.clear()
        CalendarSync.sync(listOf(a, b.copy(title = "B4")), gone, now, true, emptySet()) { _, id -> calls += id; id }
        assertTrue(calls.isEmpty())
    }

    @Test fun withdrawnEntriesBecomeCancelledOnlyWhenTheSourceDelivered() {
        val exam = CalendarEntry("untis-exam-1-20261220", "A", 1_800_000_000_000, 1_800_003_600_000)
        val hw = CalendarEntry("untis-hw-2", "B", 1_800_000_000_000, 1_800_003_600_000)
        val edu = CalendarEntry("edu-5", "E", 1_800_000_000_000, 1_800_003_600_000)
        val tracked = CalendarSync.sync(listOf(exam, hw, edu), emptyMap(), now, true, emptySet()) { _, _ -> "x" }
        val titles = mutableListOf<String>()
        // WebUntis delivered (another exam) so its missing entries are withdrawn; Eduvidual delivered nothing -> "not loaded", kept as is
        val other = CalendarEntry("untis-exam-3-20261221", "C", 1_800_000_000_000, 1_800_003_600_000)
        val next = CalendarSync.sync(listOf(other), tracked, now, true, emptySet()) { e, _ -> titles += e.title; "x" }
        assertEquals(listOf("C", "Abgesagt: A", "Abgesagt: B"), titles)
        assertTrue(next.getValue("untis-exam-1-20261220").cancelled)
        assertTrue(next.getValue("untis-hw-2").cancelled)
        assertFalse(next.getValue("edu-5").cancelled)
        // ended entries: stop tracking, never written again
        val later = CalendarSync.sync(emptyList(), tracked, Instant.ofEpochMilli(1_900_000_000_000), true, emptySet()) { _, _ -> error("no write") }
        assertTrue(later.isEmpty()) // tracking stops, the calendar keeps them
    }

    @Test fun trackingStateSurvivesEncoding() {
        val state = mapOf("k" to TrackedEntry("7", "h", CalendarEntry("k", "T", 1, 2, "d", "l", true, 60)), "u" to TrackedEntry(null, "h", CalendarEntry("u", "U", 3, 4)))
        assertEquals(state, CalendarSync.decode(CalendarSync.encode(state)))
        assertTrue(CalendarSync.decode("garbage").isEmpty())
    }
}
