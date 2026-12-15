package dev.nairolf.schulpult.nativepreview

import dev.nairolf.schulpult.nativepreview.platform.ChangeSummary
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class ChangeSummaryTest {
    private fun payload(vararg rows: Triple<String, String, String>, room: String = "R1") = JSONObject().put("days", JSONArray().put(JSONObject().put("lessons",
        JSONArray().apply { rows.forEach { (s, sub, st) -> put(JSONObject().put("s", s).put("sub", sub).put("st", st).put("room", room)) } })))

    @Test fun lessonsAreCountedByKindOfChange() {
        val old = payload(Triple("2026-12-14T08:00", "M", "normal"), Triple("2026-12-14T09:00", "D", "normal"), Triple("2026-12-14T10:00", "E", "cancelled"))
        val new = payload(Triple("2026-12-14T08:00", "M", "cancelled"), Triple("2026-12-14T09:00", "D", "changed"), Triple("2026-12-14T10:00", "E", "cancelled"), Triple("2026-12-14T11:00", "B", "extra"))
        val s = ChangeSummary.diff(old, new, null, null)
        assertEquals(ChangeSummary(cancelled = 1, changed = 1, extra = 1), s)
        assertEquals("1 Entfall, 1 Supplierung, 1 Zusatzstunde", s.text(true))
        assertEquals("1 cancellation, 1 substitution, 1 extra lesson", s.text(false))
    }

    @Test fun roomChangesAreSeparateAndSwitchedOffKindsDropOut() {
        val old = payload(Triple("2026-12-14T08:00", "M", "normal"), Triple("2026-12-14T09:00", "D", "normal"))
        val new = JSONObject().put("days", JSONArray().put(JSONObject().put("lessons", JSONArray()
            .put(JSONObject().put("s", "2026-12-14T08:00").put("sub", "M").put("st", "changed").put("room", "R2"))
            .put(JSONObject().put("s", "2026-12-14T09:00").put("sub", "D").put("st", "cancelled").put("room", "R1")))))
        val s = ChangeSummary.diff(old, new, null, null)
        assertEquals(ChangeSummary(cancelled = 1, rooms = 1), s)
        assertEquals("1 Entfall, 1 Raum\u00e4nderung", s.text(true))
        assertEquals(ChangeSummary(rooms = 1), s.only(cancellations = false, substitutions = true, roomChanges = true, newExams = true))
        assertTrue(s.only(false, false, false, false).isEmpty)
    }

    @Test fun newExamsAreCountedButUnknownOldDataIsNot() {
        val oldExams = JSONArray().put(JSONObject().put("id", 1))
        val newExams = JSONArray().put(JSONObject().put("id", 1)).put(JSONObject().put("id", 2)).put(JSONObject().put("id", 3))
        val s = ChangeSummary.diff(null, payload(), oldExams, newExams)
        assertEquals(ChangeSummary(exams = 2), s)
        assertEquals("2 neue Prüfungen", s.text(true))
        assertTrue(ChangeSummary.diff(payload(), payload(), null, null).isEmpty)
    }
}
