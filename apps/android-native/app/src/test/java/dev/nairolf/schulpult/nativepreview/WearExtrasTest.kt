package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

class WearExtrasTest {
    private val now = Instant.parse("2026-12-14T10:00:00Z")
    private val courses = listOf(SchoolEntry("Mathe", id = 1), SchoolEntry("Deutsch", id = 2))
    private val rows = mapOf(
        1L to listOf(EduvidualItem(10, "Blatt 1", at = Instant.parse("2026-12-20T10:00:00Z")),
            EduvidualItem(11, "Alt", at = Instant.parse("2026-12-01T10:00:00Z"))),
        2L to listOf(EduvidualItem(20, "Aufsatz", at = Instant.parse("2026-12-16T10:00:00Z")),
            EduvidualItem(21, "Ohne Termin")),
    )

    @Test fun picksEarliestOpenDeadlineAndSkipsHandedInAndPast() {
        val first = WearExtras.nextDeadline(courses, now, rows::get) { null }!!
        assertEquals("Aufsatz", first.title)
        val skipped = WearExtras.nextDeadline(courses, now, rows::get) { if (it == 20L) EduvidualSubmission("submitted", "", "") else null }!!
        assertEquals("Blatt 1", skipped.title)
        assertNull(WearExtras.nextDeadline(courses, now, { null }) { null })
        val json = WearExtras.dueJson(first, ZoneId.of("UTC"))
        assertEquals("2026-12-16", json.getString("date"))
        assertEquals("Deutsch", json.getString("sub"))
    }

    @Test fun countsOnlyUnexcusedPeriodsInSchoolYear() {
        val ledger = JSONArray("""[
            {"startDate":20261201,"endDate":20261201,"startTime":800,"endTime":850,"isExcused":false},
            {"startDate":20261202,"endDate":20261202,"startTime":800,"endTime":850,"isExcused":true},
            {"startDate":20250101,"endDate":20250101,"startTime":800,"endTime":850,"isExcused":false}
        ]""")
        val json = WearExtras.absenceJson(ledger, null, 32, LocalDate.of(2026, 12, 14))!!
        assertEquals(1, json.getInt("h"))
        assertEquals(32, json.getInt("max"))
        assertNull(WearExtras.absenceJson(null, null, 32, LocalDate.of(2026, 12, 14)))
    }

    @Test fun backgroundAbsenceModulesGiveTheSameSumAsTheAbsenceScreen() {
        val ledger = JSONArray("""[{"startDate":20261201,"endDate":20261201,"startTime":800,"endTime":850,"isExcused":false}]""")
        val modules = mapOf<String, JSONArray?>("absence_ledger" to ledger, "absence_calendar" to JSONArray().put(JSONObject()))
        val today = LocalDate.of(2026, 12, 14)
        assertEquals(WearExtras.absenceJson(ledger, JSONObject(), 32, today)?.toString(), WearExtras.absenceFrom(modules, 32, today)?.toString())
        assertEquals(1, WearExtras.absenceFrom(modules, 32, today)!!.getInt("h"))
        assertNull(WearExtras.absenceFrom(mapOf("absence_ledger" to null), 32, today))
    }

    @Test fun transferOffPayloadIsEmptyAndMarked() {
        val at = java.time.LocalDateTime.of(2026, 12, 14, 8, 0)
        val off = PlatformHooks.emptyWearPayload("en", at, off = true)
        assertEquals(1, off.getInt("off")); assertEquals(0, off.getJSONArray("days").length()); assertEquals("2026-12-14T08:00", off.getString("at"))
        assertFalse(PlatformHooks.emptyWearPayload("de", at, off = false).has("off"))
    }

    @Test fun signOutPayloadCarriesOwnMarker() {
        val at = java.time.LocalDateTime.of(2026, 12, 14, 8, 0)
        val out = PlatformHooks.emptyWearPayload("de", at, off = false, signedOut = true)
        assertEquals(1, out.getInt("out")); assertFalse(out.has("off")); assertEquals(0, out.getJSONArray("days").length())
        assertFalse(PlatformHooks.emptyWearPayload("de", at, off = false).has("out"))
    }

    @Test fun newSnapshotKeepsExtrasButDropsExpiredDeadline() {
        val previous = JSONObject().put("abs", JSONObject().put("h", 3).put("max", 32))
            .put("due", JSONObject().put("date", "2026-12-20").put("title", "x"))
        val fresh = JSONObject()
        WearExtras.carryOver(previous, fresh, LocalDate.of(2026, 12, 14))
        assertEquals(3, fresh.getJSONObject("abs").getInt("h"))
        assertTrue(fresh.has("due"))
        val expired = JSONObject()
        WearExtras.carryOver(previous, expired, LocalDate.of(2026, 12, 21))
        assertFalse(expired.has("due"))
        val own = JSONObject().put("abs", JSONObject().put("h", 9))
        WearExtras.carryOver(previous, own, LocalDate.of(2026, 12, 14))
        assertEquals(9, own.getJSONObject("abs").getInt("h"))
    }

    @Test fun everyWatchMessageCarriesTheLookAndLeavesTheStoredCopyAlone() {
        val stored = PlatformHooks.emptyWearPayload("de", java.time.LocalDateTime.of(2026, 12, 22, 8, 0), off = false)
        for (look in Look.entries) {
            val sent = PlatformHooks.withLook(stored, look)
            assertEquals(look.key, sent.getString("look"))
            // Alles Bisherige bleibt, eine ältere Uhr liest die Nachricht wie zuvor.
            sent.remove("look")
            assertEquals(stored.toString(), sent.toString())
        }
        assertFalse(stored.has("look"))
    }
}
