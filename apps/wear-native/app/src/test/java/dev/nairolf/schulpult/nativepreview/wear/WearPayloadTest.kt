package dev.nairolf.schulpult.nativepreview.wear

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File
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
}
