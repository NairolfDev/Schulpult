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
