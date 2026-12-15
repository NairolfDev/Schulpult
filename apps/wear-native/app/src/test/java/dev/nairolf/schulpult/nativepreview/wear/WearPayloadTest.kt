package dev.nairolf.schulpult.nativepreview.wear

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

class WearPayloadTest {
    private val zone = ZoneId.of("Europe/Vienna")
    private fun fixture(): JSONObject = JSONObject(generateSequence(File(requireNotNull(System.getProperty("user.dir"))).absoluteFile) { it.parentFile }.map { File(it, "spec/fixtures/watch_payload.json") }.first { it.isFile }.readText())

    @Test fun sharedFixtureCoversBoundaryAndCancellation() {
        val data = fixture()
        val payload = WearPayload.parse(data.getJSONObject("payload").toString(), zone)!!
        val cases = data.getJSONArray("cases")
        for (i in 0 until cases.length()) {
            val row = cases.getJSONObject(i)
            val at = LocalDateTime.parse(row.getString("at")).atZone(zone).toInstant().toEpochMilli()
            val state = payload.at(at)
            val current = if (row.isNull("current")) null else row.getString("current")
            val next = if (row.isNull("next")) null else row.getString("next")
            assertEquals(current, state.current?.subject)
            assertEquals(next, state.next?.subject)
        }
        assertEquals(3, payload.lessons.size)
    }

    @Test fun rejectsUnknownVersionAndMalformedData() {
        assertNull(WearPayload.parse("""{"v":2,"at":"2026-11-25T07:45","days":[]}""", zone))
        assertNull(WearPayload.parse("""{"v":1,"at":"broken","days":[]}""", zone))
        assertNull(WearPayload.parse("""{"v":1,"at":"2026-11-25T07:45"}""", zone))
        assertNull(WearPayload.parse("""{"v":1,"at":"2026-11-25T07:45","days":[{"date":"2026-11-25","lessons":[{"s":"2026-11-25T09:00","e":"2026-11-25T08:00"}]}]}""", zone))
    }

    @Test fun statusIsTheSameForEverySurface() {
        val fresh = WearPayload.parse("""{"v":1,"at":"2026-11-25T08:00","lang":"de","days":[]}""", zone)!!
        val at = LocalDateTime.parse("2026-11-25T09:00").atZone(zone).toInstant().toEpochMilli()
        assertEquals(WearStatus.CURRENT, fresh.status(at))
        assertEquals(WearStatus.STALE, fresh.status(at + 37 * 3_600_000L))
        val off = WearPayload.parse("""{"v":1,"at":"2026-11-25T08:00","lang":"en","days":[],"off":1}""", zone)!!
        assertTrue(off.transferOff)
        assertEquals(WearStatus.TRANSFER_OFF, off.status(at))
        assertNull(off.texts.note(WearStatus.CURRENT))
        assertEquals("Transfer is turned off on the phone.", off.texts.note(WearStatus.TRANSFER_OFF))
        assertEquals("Übertragung am Handy ausgeschaltet.", fresh.texts.note(WearStatus.TRANSFER_OFF))
        assertEquals(fresh.texts.stale, fresh.texts.note(WearStatus.STALE))
    }

    @Test fun olderDataReplacesOnlyTheTransferOffMarker() {
        fun payload(at: String, extra: String = "") = WearPayload.parse("""{"v":1,"at":"$at","days":[]$extra}""", zone)!!
        val current = payload("2026-11-25T08:00")
        assertFalse(WearPayload.accepts(current, payload("2026-11-25T07:00")))
        assertTrue(WearPayload.accepts(current, payload("2026-11-25T08:00")))
        assertTrue(WearPayload.accepts(null, current))
        val off = payload("2026-11-25T10:00", ""","off":1""")
        assertTrue(WearPayload.accepts(off, payload("2026-11-25T07:00")))
    }

    @Test fun emptyPayloadCanClearTheWatch() {
        val payload = WearPayload.parse("""{"v":1,"at":"2026-11-25T08:00","lang":"en","days":[]}""", zone)!!
        assertTrue(payload.lessons.isEmpty())
        assertEquals("en", payload.language)
    }

    @Test fun displaysDatedSchoolItemsAndLessonProgressFromTheV1Payload() {
        val data = fixture().getJSONObject("payload")
            .put("exam", JSONObject().put("date", "2026-11-26").put("sub", "DBI").put("title", "Test"))
            .put("due", JSONObject().put("date", "2026-11-27").put("sub", "DBI"))
            .put("abs", JSONObject().put("h", 12).put("max", 32))
        val payload = WearPayload.parse(data.toString(), zone)!!
        assertEquals(WearExam(LocalDate.of(2026, 11, 26), "DBI", "Test"), payload.exam)
        assertEquals(LocalDate.of(2026, 11, 27), payload.deadline?.day)
        assertEquals(WearAbsence(12, 32), payload.absence)
        val first = payload.lessons.first()
        assertEquals(0.5f, first.progressAt(first.start + (first.end - first.start) / 2), 0.001f)
        assertEquals(1f, first.progressAt(first.end + 1), 0.001f)
        data.put("abs", JSONObject().put("h", -1))
        assertNull(WearPayload.parse(data.toString(), zone)?.absence)
        assertEquals(first.start, WearPayload.parse(data.toString(), zone)?.lessons?.first()?.start)
    }

    private val noon = LocalDateTime.parse("2026-11-25T12:00").atZone(zone).toInstant().toEpochMilli()
    private val hour = 3_600_000L
    private fun snap(extra: String = "", lessons: String = "", at: String = "2026-11-25T08:00") =
        WearPayload.parse("""{"v":1,"at":"$at","lang":"de","days":[{"date":"2026-11-25","lessons":[$lessons]}]$extra}""", zone)!!
    private val lesson = """{"s":"2026-11-25T13:00","e":"2026-11-25T13:50","sub":"M","name":"Mathe"}"""

    @Test fun statusCoversCurrentEmptyStaleAndOfflineData() {
        val full = snap(lessons = lesson)
        assertEquals(WearStatus.CURRENT, full.status(noon))
        assertEquals(WearStatus.CURRENT, full.status(noon, true))
        assertEquals(WearStatus.CURRENT, full.status(noon, null))
        assertEquals(WearStatus.PHONE_OFFLINE, full.status(noon, false))
        assertEquals(WearStatus.STALE, full.status(noon + 40 * hour, true))
        assertEquals(WearStatus.PHONE_OFFLINE, full.status(noon + 40 * hour, false))
        assertTrue(snap().isCleared)
        assertFalse(snap(lessons = lesson).isCleared)
        assertEquals(WearStatus.TRANSFER_OFF, snap(""","off":1""").status(noon, false))
        assertFalse(snap(""","exam":{"date":"2026-11-30","sub":"M"}""").isCleared)
    }

    @Test fun notesAndBadgesFollowTheStatusInBothLanguages() {
        val de = WearTexts("de")
        val en = WearTexts("en")
        for (status in WearStatus.values()) {
            assertEquals(status == WearStatus.CURRENT, de.note(status) == null)
            assertEquals(status == WearStatus.CURRENT, de.badge(status) == null)
        }
        assertEquals("Handy nicht verbunden. Gespeicherter Stand.", de.note(WearStatus.PHONE_OFFLINE))
        assertEquals("Phone not connected. Saved snapshot.", en.note(WearStatus.PHONE_OFFLINE))
        assertEquals("Phone offline", en.badge(WearStatus.PHONE_OFFLINE))
    }

    @Test fun lessonStateIsTheSameForCurrentAndStaleData() {
        val full = snap(lessons = lesson)
        val at = LocalDateTime.parse("2026-11-25T13:10").atZone(zone).toInstant().toEpochMilli()
        assertEquals("M", full.at(at).current?.subject)
        assertNull(snap().at(at).current)
        assertNull(snap().at(at).next)
    }

    @Test fun signOutMarkerReplacesOldDataButOlderMarkerDoesNot() {
        val old = snap(lessons = lesson, at = "2026-11-25T08:00")
        val marker = snap(at = "2026-11-25T09:00")
        assertTrue(WearPayload.accepts(old, marker))
        assertTrue(marker.isCleared)
        assertFalse(WearPayload.accepts(marker, snap(lessons = lesson, at = "2026-11-25T07:00")))
        assertTrue(WearPayload.accepts(marker, snap(lessons = lesson, at = "2026-11-25T10:00")))
    }

    @Test fun signOutMarkerIsRecognisedAndOldPayloadsStayValid() {
        val out = snap(""","out":1""")
        assertTrue(out.signedOut); assertTrue(out.isCleared)
        // a marker beats leftover data, an old payload without the field is not signed out
        assertTrue(snap(lessons = lesson, extra = ""","out":1""").isCleared)
        assertFalse(snap(lessons = lesson).signedOut)
        assertFalse(snap(lessons = lesson).isCleared)
        assertTrue(snap().isCleared && !snap().signedOut)
    }
}
