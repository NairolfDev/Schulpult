package dev.nairolf.schulpult.nativepreview

import dev.nairolf.schulpult.nativepreview.platform.nowAndNext
import java.time.LocalDateTime
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class NowNextWidgetTest {
    @Test
    fun usesCachedCurrentAndNextWithoutCancelledPeriods() {
        val payload = JSONObject("""{"days":[{"lessons":[
          {"s":"2026-12-07T09:00","e":"2026-12-07T09:50","sub":"Entfall","st":"cancelled"},
          {"s":"2026-12-07T10:00","e":"2026-12-07T10:50","sub":"Englisch"},
          {"s":"2026-12-07T08:00","e":"2026-12-07T08:50","name":"Mathematik","room":"12"}
        ]}]}""")
        val firstPeriod = LocalDateTime.parse("2026-12-07T08:15")
        val (current, next) = nowAndNext(payload, firstPeriod)
        assertEquals("Mathematik", current?.subject)
        assertEquals("12", current?.room)
        assertEquals("Englisch", next?.subject)
        assertNull(nowAndNext(payload, LocalDateTime.parse("2026-12-07T08:50")).first)
        assertEquals(null to null, nowAndNext(null, firstPeriod))
    }
}
