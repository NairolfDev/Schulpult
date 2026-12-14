package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File

class EduSocialActionTest {
    @Test fun forumWritesMatchTheSharedMoodleForms() {
        val write = fixture("eduvidual_write.json")
        val reply = write.getJSONObject("reply")
        val topic = write.getJSONObject("discussion")
        assertForm(EduSocialAction.REPLY, reply, 900, "Re: Test am Montag", "a < b")
        assertForm(EduSocialAction.TOPIC, topic, 8, " Frage ", "Wie?")
        assertFalse(EduSocialAction.REPLY.confirms(JSONObject("""{"postid":950,"warnings":[{"message":"not sent"}]}"""), 900))
        assertFalse(EduSocialAction.TOPIC.confirms(JSONObject("""{"postid":950}"""), 8))
        assertFalse(EduSocialAction.TOPIC.confirms(JSONObject("""{"discussionid":0,"warnings":[]}"""), 8))
    }

    @Test fun missingOrDeniedCapabilitiesKeepForumWritesDisabled() {
        val posts = fixture("eduvidual_details.json").getJSONObject("posts").getJSONObject("response")
        val rows = posts.getJSONArray("posts")
        rows.getJSONObject(2).put("capabilities", JSONObject().put("reply", true))
        rows.put(JSONObject("""{"id":901,"capabilities":{"reply":false}}"""))
        rows.put(JSONObject("""{"id":904}"""))
        assertEquals(setOf(900L, 902L), EduSocialAction.REPLY.available(posts))
        val forums = JSONArray("""[{"id":8,"cancreatediscussions":true},{"id":9,"cancreatediscussions":false},{"id":10}]""")
        assertEquals(setOf(8L), EduSocialAction.TOPIC.available(forums))
    }

    @Test fun onlyUnreadNotificationsCanBeMarkedAndConfirmationMustMatch() {
        val notifications = fixture("eduvidual_details.json").getJSONObject("notifications").getJSONObject("response")
        assertEquals(setOf(4L), EduSocialAction.READ.available(notifications))
        assertEquals(mapOf("notificationid" to "4"), EduSocialAction.READ.parameters(4, "", ""))
        assertTrue(EduSocialAction.READ.confirms(JSONObject("""{"notificationid":4}"""), 4))
        assertFalse(EduSocialAction.READ.confirms(JSONObject("""{"notificationid":3}"""), 4))
        assertFalse(EduSocialAction.READ.confirms(JSONObject("""{"notificationid":4,"warnings":[{}]}"""), 4))
    }

    private fun assertForm(action: EduSocialAction, fixture: JSONObject, id: Long, subject: String, text: String) {
        assertEquals(fixture.getString("function"), action.function)
        val expected = fixture.getJSONObject("formSubset")
        val fields = action.parameters(id, subject, text)
        for (key in expected.keys()) assertEquals(expected.getString(key), fields[key])
        assertEquals("1", fields["messageformat"])
        assertTrue(action.confirms(fixture.getJSONObject("response"), id))
    }

    private fun fixture(name: String): JSONObject {
        val roots = listOf(File("spec/fixtures"), File("../../spec/fixtures"), File("../../../spec/fixtures"))
        return JSONObject(roots.map { File(it, name) }.first { it.isFile }.readText())
    }
}
