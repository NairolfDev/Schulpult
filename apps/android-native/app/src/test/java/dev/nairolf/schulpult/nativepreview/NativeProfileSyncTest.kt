package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NativeProfileSyncTest {
    @Test fun profileDocumentAndRestShapeMatchFlutter() {
        val scope = NativeProfileSync.profileId(" HTTPS://School.Example/WebUntis/ ", "  Gym ", "Alice ")
        assertEquals("p_8901b10213c7a6bd3947", scope)
        val note = "n:a" + '`' + "b\\c"
        val changes = mapOf(note to NativeProfileSync.Entry(101L, "\"Notes\""), "t:removed" to NativeProfileSync.Entry(99L, null))
        val name = "projects/example/databases/(default)/documents/users/test/schulpult/$scope"
        val request = NativeProfileSync.commit(name, JSONObject().put("updateTime", "2026-01-02T03:04:05Z"), changes, emptyMap())!!
        val write = request.getJSONArray("writes").getJSONObject(0)
        val update = write.getJSONObject("update")
        assertEquals(name, update.getString("name"))
        assertEquals(changes, NativeProfileSync.read(update))
        assertEquals("`n:a\\`b\\\\c`", write.getJSONObject("updateMask").getJSONArray("fieldPaths").getString(0))
        assertEquals("2026-01-02T03:04:05Z", write.getJSONObject("currentDocument").getString("updateTime"))
        assertNull(NativeProfileSync.commit(name, update, changes, changes))
    }

    @Test fun legacyAndOfflineEditsKeepTheirTimesAcrossRetry() {
        val state = NativeProfileSync.State()
        val legacy = mapOf("t:old" to """{"id":"old"}""")
        val edited = legacy + ("n:math" to "\"New\"")
        val edits = mapOf("n:math" to 123L, "t:removed" to 124L)
        val stamped = state.prepare(edited, edits)
        assertEquals(0L, stamped.getValue("t:old").timestamp)
        assertEquals(123L, stamped.getValue("n:math").timestamp)
        assertEquals(NativeProfileSync.Entry(124L, null), stamped["t:removed"])
        val restarted = NativeProfileSync.State.decode(state.encode())
        assertEquals(stamped, restarted.prepare(edited, edits))
        val remote = mapOf("n:math" to NativeProfileSync.Entry(123L, "\"Remote\""))
        assertEquals(remote["n:math"], NativeProfileSync.merge(stamped, remote)["n:math"])
    }

    @Test fun editsAndDeletesDuringPullRemainVisibleAndPending() {
        val state = NativeProfileSync.State()
        val atStart = mapOf("n:math" to "\"Initial\"", "t:one" to """{"id":"one"}""")
        val sent = mapOf("n:math" to 123L)
        val mine = state.prepare(atStart, sent)
        val remote = mapOf("n:math" to NativeProfileSync.Entry(150L, "\"From remote\""), "n:science" to NativeProfileSync.Entry(50L, "\"Lab\""))
        val merged = NativeProfileSync.merge(mine, remote)
        val current = mapOf("n:math" to "\"Saved during sync\"")
        val currentStamps = mapOf("n:math" to 160L, "t:one" to 161L)
        val applied = state.finish(merged, current, sent, currentStamps)
        assertEquals(current + ("n:science" to "\"Lab\""), applied)
        val resumed = NativeProfileSync.State.decode(state.encode()).prepare(applied, currentStamps)
        assertEquals(NativeProfileSync.Entry(160L, "\"Saved during sync\""), resumed["n:math"])
        assertEquals(NativeProfileSync.Entry(161L, null), resumed["t:one"])
        assertEquals(remote["n:science"], resumed["n:science"])
    }

    @Test fun flutterProfileFieldsRoundTripWithUnknownProperties() {
        val book = JSONObject("""{"entries":[{"id":"grade","subject":"M","source":"manual","points":10}],"gradeKey":[90,80,70,60],"defaultWeights":{"test":1},"subjectWeights":{"M":{"test":0.5}},"subjectGradeKeys":{"M":[92,81,71,61]},"targetGrades":{"M":2},"dismissedExamIds":[23],"future":true}""")
        val planner = JSONObject("""{"todos":[{"id":"plan","title":"Study","future":42}],"notes":{"S:M":"Exam"},"homeworkDone":[4],"future":"value"}""")
        val fields = NativeProfileSync.values(book, planner)
        assertEquals(setOf("g:grade", "gk:gradeKey", "gk:defaultWeights", "gw:M", "gg:M", "gt:M", "gd:23", "t:plan", "n:S:M", "h:4"), fields.keys)
        val (resultBook, resultPlanner) = NativeProfileSync.apply(fields - "gd:23", book, planner)
        assertEquals(fields - "gd:23", NativeProfileSync.values(resultBook, resultPlanner))
        assertTrue(resultBook.getBoolean("future"))
        assertEquals("value", resultPlanner.getString("future"))
        assertEquals(42, resultPlanner.getJSONArray("todos").getJSONObject(0).getInt("future"))
    }
}
