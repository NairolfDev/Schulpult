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
}
