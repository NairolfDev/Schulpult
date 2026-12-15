package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.json.JSONArray
import org.junit.Assert.*
import org.junit.Test

class EduWriteTest {
    private val assignments = JSONObject("""{"courses":[{"id":7,"assignments":[{"id":41,"submissiondrafts":1,"requiresubmissionstatement":1,"configs":[{"subtype":"assignsubmission","plugin":"onlinetext","name":"enabled","value":"1"}]}]}]}""")
    private val status = JSONObject("""{"lastattempt":{"canedit":true,"cansubmit":true,"submission":{"status":"draft","plugins":[{"type":"onlinetext","editorfields":[{"name":"onlinetext","text":"Hello"}]}]}}}""")
    @Test fun parsesFreshPermissionsAndText() {
        val state = EduWrite.parse(assignments, status, 7, 41)
        assertTrue(state.drafts && state.statement && state.textEnabled && state.canEdit && state.canSubmit)
        assertEquals("Hello", state.html)
        assertFalse(state.authorizesSubmission("Generic confirmation"))
        val reviewed = state.copy(statementText = "School statement")
        assertFalse(reviewed.authorizesSubmission("Previous statement"))
        assertTrue(reviewed.authorizesSubmission("School statement"))
    }
    @Test fun escapesTextAndRejectsWarnings() {
        assertEquals("Meine &lt;Lösung&gt;<br>Zeile 2", EduWrite.html("Meine <Lösung>\nZeile 2"))
        assertThrows(IllegalStateException::class.java) { EduWrite.checkResponse(JSONObject("""{"warnings":[{}]}""")) }
        assertThrows(IllegalStateException::class.java) { EduWrite.checkResponse(JSONArray("[{}]")) }
        assertThrows(IllegalStateException::class.java) { EduWrite.checkResponse(JSONObject("{}")) }
        EduWrite.checkResponse(JSONArray("[]"))
    }
    @Test fun missingSettingsFailClosed() {
        val missing = JSONObject("""{"courses":[{"id":7,"assignments":[{"id":41}]}]}""")
        assertThrows(IllegalStateException::class.java) { EduWrite.parse(missing, status, 7, 41) }
    }
    @Test fun localOfflineTextBeatsServerCopyOnlyWhenPresent() {
        assertEquals("offline", EduWrite.initialDraft("offline", "server"))
        assertEquals("server", EduWrite.initialDraft("  ", "server"))
        assertEquals("server", EduWrite.initialDraft(null, "server"))
    }
}
