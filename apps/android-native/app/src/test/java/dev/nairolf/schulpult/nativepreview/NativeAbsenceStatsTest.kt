package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class NativeAbsenceStatsTest {
    @Test fun halfPeriodWeekendsAndHolidays() {
        val today = LocalDate.of(2026, 12, 14)
        val grid = JSONArray("""[{"timeUnits":[{"name":"1","startTime":800,"endTime":850},{"name":"1","startTime":800,"endTime":850},{"name":"2","startTime":900,"endTime":950}]}]""")
        val holidays = JSONArray("""[{"startDate":20261214,"endDate":20261214}]""")
        val year = JSONObject("""{"dateRange":{"start":"2026-09-07","end":"2027-07-08"}}""")
        val calendar = NativeAbsenceStats.calendar(today, year, grid, holidays)
        val rows = JSONArray("""[{"startDate":20261211,"endDate":20261214,"startTime":825,"endTime":0,"isExcused":false}]""")
        val entry = NativeAbsenceStats.entries(rows).single()
        assertEquals(2, calendar.slots.size)
        assertFalse(calendar.yearFallback)
        assertEquals(LocalDate.of(2026, 9, 7), calendar.start)
        assertEquals(NativeAbsenceStats.Status.OPEN, entry.status)
        assertEquals(2, NativeAbsenceStats.units(entry, calendar))
        assertEquals(1, NativeAbsenceStats.units(entry.copy(from = 506), calendar))
    }

    @Test fun fallbackAndUnknownStatusStayExplicit() {
        val today = LocalDate.of(2026, 12, 14)
        val calendar = NativeAbsenceStats.calendar(today, null, null, null)
        val entry = NativeAbsenceStats.entries(JSONArray("""[{"startDate":20261214,"startTime":800,"endTime":940}]""")).single()
        assertTrue(calendar.yearFallback && calendar.holidaysMissing && calendar.slots.isEmpty())
        assertEquals(NativeAbsenceStats.Status.UNKNOWN, entry.status)
        assertEquals(2, NativeAbsenceStats.units(entry, calendar))
    }
}

class NativeAbsenceSeverityTest {
    @Test fun levelsFollowFlutterThresholds() {
        assertEquals(listOf(0, 1, 1, 2, 2, 3, 3, 4, 4), listOf(0, 1, 12, 13, 23, 24, 31, 32, 40).map { NativeAbsenceStats.severity(it, 32) })
        assertEquals(1, NativeAbsenceStats.severity(5, 0))
    }
    @Test fun colorsAreGreenAtZeroDeepRedAtLimitAndBlendBetween() {
        assertEquals(0xFF16A34AL, NativeAbsenceStats.severityColor(0, 32))
        assertEquals(0xFFB91C1CL, NativeAbsenceStats.severityColor(32, 32))
        assertEquals(0xFFEAB308L, NativeAbsenceStats.severityColor(12, 30))
        assertNotEquals(0xFF16A34AL, NativeAbsenceStats.severityColor(5, 32))
    }
    @Test fun daysLeftIsNegativeWhenPast() {
        val today = LocalDate.of(2026, 12, 15)
        assertEquals(-1, NativeAbsenceStats.daysLeft(today.minusDays(1), today))
        assertEquals(0, NativeAbsenceStats.daysLeft(today, today))
        assertEquals(3, NativeAbsenceStats.daysLeft(today.plusDays(3), today))
    }
    @Test fun groupsByStartDayNewestFirst() {
        val cal = NativeAbsenceStats.calendar(LocalDate.of(2026, 12, 15), null, null, null)
        fun e(day: Int, from: Int, until: Int, status: NativeAbsenceStats.Status, reason: String) =
            NativeAbsenceStats.Entry(LocalDate.of(2026, 12, day), LocalDate.of(2026, 12, day), from, until, status, reason, "", null)
        val days = NativeAbsenceStats.groupByDay(listOf(
            e(10, 600, 650, NativeAbsenceStats.Status.EXCUSED, "Arzt"), e(9, 480, 530, NativeAbsenceStats.Status.OPEN, "Arzt"),
            e(10, 480, 530, NativeAbsenceStats.Status.EXCUSED, "Arzt")), cal)
        assertEquals(listOf(LocalDate.of(2026, 12, 10), LocalDate.of(2026, 12, 9)), days.map { it.date })
        assertEquals(listOf(480, 600), days[0].items.map { it.from })
        assertEquals("Arzt", days[0].reason); assertTrue(days[0].allExcused); assertFalse(days[0].anyOpen); assertTrue(days[1].anyOpen)
        assertEquals(2, days[0].units)
    }
}
