package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class NativeAbsenceReportTest {
    private val date = LocalDate.of(2026, 12, 14)
    private val valid = NativeAbsenceReport.Data(date, date, 0, 2359, "Krankheit", "Notiz")
    @Test fun validatesDatesTimesReasonAndNote() {
        assertTrue(valid.valid())
        assertNull(NativeAbsenceReport.parseDate("2026-02-30"))
        assertNull(NativeAbsenceReport.parseTime("24:00"))
        assertNull(NativeAbsenceReport.parseTime("8:00"))
        assertFalse(valid.copy(from = 1260).valid())
        assertFalse(valid.copy(from = 2359).valid())
        assertFalse(valid.copy(end = date.minusDays(1)).valid())
        assertFalse(valid.copy(reason = "other").valid())
        assertFalse(valid.copy(note = "x".repeat(1001)).valid())
    }
    @Test fun payloadAndResponses() {
        val json = valid.json(42)
        assertEquals(42, json.getInt("studentId"))
        assertEquals(20261214, json.getInt("startDate"))
        assertEquals(2359, json.getInt("endTime"))
        assertEquals("Notiz", json.getString("text"))
        assertEquals(NativeAbsenceReport.Result.SENT, NativeAbsenceReport.classify(204, ""))
        assertEquals(NativeAbsenceReport.Result.PERMISSION, NativeAbsenceReport.classify(403, ""))
        assertEquals(NativeAbsenceReport.Result.AUTH, NativeAbsenceReport.classify(401, ""))
        assertEquals(NativeAbsenceReport.Result.UNCERTAIN, NativeAbsenceReport.classify(500, ""))
        assertEquals(NativeAbsenceReport.Result.UNCERTAIN, NativeAbsenceReport.classify(200, "{\"error\":{}}"))
        assertEquals(NativeAbsenceReport.Result.UNCERTAIN, NativeAbsenceReport.classify(200, "<html>login</html>"))
    }
}
