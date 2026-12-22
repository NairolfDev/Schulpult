package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test

class NativeSettingsSyncTest {
    private fun e(t: Long, v: String) = NativeProfileSync.Entry(t, v)

    @Test fun localValuesUseFlutterDefaultsAndJsonText() {
        val local = NativeSettingsSync.local(mapOf("remindBriefingMinutes" to 420, "plannerReminder_exams" to true, "absenceThresholdHours:p1" to 20), "p1")
        assertEquals("420", local["remindBriefingMinutes"])
        assertEquals("true", local["remindExams"])
        assertEquals("false", local["remindHomework"])
        assertEquals("true", local["notifyCancellations"])
        assertEquals("20", local["absenceThresholdHours"])
        assertEquals("7", local["excuseDeadlineDays"])
        assertFalse(NativeSettingsSync.local(emptyMap<String, Any>(), null).containsKey("absenceThresholdHours"))
        assertFalse(local.containsKey("calendarSync"))
    }

    @Test fun firstSightingLosesAndLaterEditsWin() {
        val local = NativeSettingsSync.local(emptyMap<String, Any>(), null)
        val first = NativeSettingsSync.prepare(local, emptyMap(), 1000)
        assertEquals(0L, first.getValue("remindExamDays").timestamp)
        val edited = NativeSettingsSync.prepare(local + ("remindExamDays" to "3"), first, 2000)
        assertEquals(e(2000, "3"), edited["remindExamDays"])
        assertEquals(first["remindBriefingMinutes"], edited["remindBriefingMinutes"])
    }

    @Test fun remoteWinnersAreWrittenWithValidationAndPermission() {
        val local = NativeSettingsSync.local(emptyMap<String, Any>(), "p1")
        val sent = NativeSettingsSync.prepare(local, emptyMap(), 1000)
        val merged = sent + mapOf(
            "remindBriefingMinutes" to e(5000, "480"),
            "remindExamDays" to e(5000, "99"),          // out of range: ignored
            "remindExams" to e(5000, "true"),           // needs notification permission
            "notifyRoomChanges" to e(5000, "false"),
            "absenceThresholdHours" to e(5000, "24"),
            "calendarSync" to e(5000, "true"),          // device-only: never applied
        )
        val denied = NativeSettingsSync.apply(merged, sent, local, "p1", canNotify = false)
        assertEquals(mapOf("remindBriefingMinutes" to 480, "notifyRoomChanges" to false, "absenceThresholdHours:p1" to 24), denied.writes)
        val granted = NativeSettingsSync.apply(merged, sent, local, "p1", canNotify = true)
        assertEquals(true, granted.writes["plannerReminder_exams"])
        // what we sent unchanged is never written back
        assertTrue(NativeSettingsSync.apply(sent, sent, local, "p1", true).writes.isEmpty())
    }


    @Test fun nextLessonAndLiveLessonNeedPermissionAndReportBlocked() {
        val local = NativeSettingsSync.local(mapOf("remindNextLesson" to true), "p1")
        assertEquals("true", local["remindNextLesson"])
        assertEquals("false", local["liveLesson"])
        val sent = NativeSettingsSync.prepare(local, emptyMap(), 1000)
        val merged = sent + mapOf("liveLesson" to e(5000, "true"), "remindNextLesson" to e(5000, "false"))
        val denied = NativeSettingsSync.apply(merged, sent, local, "p1", canNotify = false)
        assertTrue(denied.blocked)
        assertEquals(mapOf("remindNextLesson" to false), denied.writes) // switching off needs no permission
        val granted = NativeSettingsSync.apply(merged, sent, local, "p1", canNotify = true)
        assertFalse(granted.blocked)
        assertEquals(mapOf("remindNextLesson" to false, "liveLesson" to true), granted.writes)
        assertTrue(NativeSettingsSync.LOCAL_SWITCHES.containsAll(granted.writes.keys))
    }
    @Test fun lookTravelsAsQuotedJsonTextAndUnknownValuesLeaveTheLocalOne() {
        val local = NativeSettingsSync.local(mapOf("look" to "heft"), "p1")
        assertEquals("\"heft\"", local["look"])
        val sent = NativeSettingsSync.prepare(local, NativeSettingsSync.prepare(local, emptyMap(), 500), 1000)
        assertEquals(500L, sent.getValue("look").timestamp)
        for (bad in listOf("\"purple\"", "purple", "", "null", "3", "{}")) {
            val result = NativeSettingsSync.apply(sent + ("look" to e(5000, bad)), sent, local, "p1", true)
            assertTrue(bad, result.writes.isEmpty())
            assertEquals(sent["look"], result.entries["look"])
        }
        assertEquals(mapOf("look" to "block"), NativeSettingsSync.apply(sent + ("look" to e(5000, "\"block\"")), sent, local, "p1", true).writes)
        assertTrue(NativeSettingsSync.accepts("look"))
        assertFalse(NativeSettingsSync.accepts("accentColor")) // bleibt unberührt im gemeinsamen Dokument
    }

    @Test fun lookIsOnlySentOnceChosenAndThenCountsAsAnEdit() {
        val untouched = NativeSettingsSync.local(emptyMap<String, Any>(), "p1")
        assertFalse(untouched.containsKey("look"))
        val sent = NativeSettingsSync.prepare(untouched, emptyMap(), 1000)
        // Ohne eigene Wahl gewinnt, was ein anderes Gerät gewählt hat.
        assertEquals("block", NativeSettingsSync.apply(sent + ("look" to e(10, "\"block\"")), sent, untouched, "p1", true).writes["look"])
        // Eine erste Wahl nach dem Update zählt ab jetzt und nicht als Zeitpunkt 0.
        val chosen = NativeSettingsSync.prepare(NativeSettingsSync.local(mapOf("look" to "linie"), "p1"), sent, 2000)
        assertEquals(e(2000, "\"linie\""), chosen["look"])
    }

    @Test fun uploadingTheLookLeavesTheAccentColorOfOtherDevicesAlone() {
        fun field(t: Long, v: String) = org.json.JSONObject().put("mapValue", org.json.JSONObject().put("fields", org.json.JSONObject()
            .put("t", org.json.JSONObject().put("integerValue", t.toString())).put("v", org.json.JSONObject().put("stringValue", v))))
        val doc = org.json.JSONObject().put("fields", org.json.JSONObject().put("accentColor", field(9, "\"teal\"")).put("look", field(9, "\"linie\"")))
        val remote = NativeProfileSync.read(doc, NativeSettingsSync::accepts)
        assertEquals(setOf("look"), remote.keys)
        val merged = NativeProfileSync.merge(mapOf("look" to e(10, "\"heft\"")), remote)
        val write = NativeProfileSync.commit("users/u/schulpult/settings", doc, merged, remote, NativeSettingsSync::accepts)!!.getJSONArray("writes").getJSONObject(0)
        // Nur dieses Feld wird geschrieben, der Rest des Dokuments bleibt, wie er ist.
        assertEquals("[\"`look`\"]", write.getJSONObject("updateMask").getJSONArray("fieldPaths").toString())
    }

    @Test fun entriesSurviveEncoding() {
        val entries = mapOf("remindExamDays" to e(5, "2"), "unknown" to e(1, "x"))
        assertEquals(mapOf("remindExamDays" to e(5, "2")), NativeSettingsSync.decode(NativeSettingsSync.encode(entries)))
        assertTrue(NativeSettingsSync.decode("nope").isEmpty())
    }
}
