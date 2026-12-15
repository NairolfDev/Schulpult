package dev.nairolf.schulpult.nativepreview

import dev.nairolf.schulpult.nativepreview.platform.AbsenceWidgetModel
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class AbsenceWidgetModelTest {
    private fun row(date: Int, from: Int, to: Int, excused: Boolean) =
        JSONObject().put("startDate", date).put("endDate", date).put("startTime", from).put("endTime", to).put("isExcused", excused)

    @Test fun countsClassPeriodsPerStatusLikeTheScreen() {
        // Mon 2026-12-07 and Tue 2026-12-08, no time grid: 50-minute estimate between 08:00 and 17:00.
        val ledger = JSONArray().put(row(20261207, 800, 950, false)).put(row(20261208, 800, 850, true))
        val summary = AbsenceWidgetModel.summary(ledger, null, 32, LocalDate.of(2026, 12, 10))!!
        assertEquals(2, summary.open)
        assertEquals(1, summary.excused)
        assertEquals(0, summary.unknown)
        assertEquals(32, summary.limit)
        assertEquals(listOf(LocalDate.of(2026, 12, 7)), summary.openRows.map { it.start })
    }

    @Test fun usesTheTimeGridWhenPresent() {
        val grid = JSONArray().put(JSONObject().put("timeUnits", JSONArray()
            .put(JSONObject().put("name", "1").put("startTime", 800).put("endTime", 850))
            .put(JSONObject().put("name", "2").put("startTime", 855).put("endTime", 945))))
        val basis = JSONObject().put("grid", grid)
        val ledger = JSONArray().put(row(20261207, 800, 945, false))
        assertEquals(2, AbsenceWidgetModel.summary(ledger, basis, 10, LocalDate.of(2026, 12, 10))!!.open)
    }

    @Test fun missingLedgerGivesNoSummary() {
        assertNull(AbsenceWidgetModel.summary(null, null, 32, LocalDate.of(2026, 12, 10)))
    }
}
