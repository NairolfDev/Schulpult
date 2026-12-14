package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject

internal data class EduActivityPage(val items: List<EduvidualItem>, val actionIds: Set<Long>)

internal enum class EduSocialAction(
    val function: String,
    val idField: String,
    val responseId: String,
    val source: EduvidualList,
) {
    TOPIC("mod_forum_add_discussion", "forumid", "discussionid", EduvidualList.FORUMS),
    REPLY("mod_forum_add_discussion_post", "postid", "postid", EduvidualList.POSTS),
    READ("core_message_mark_notification_read", "notificationid", "notificationid", EduvidualList.NOTIFICATIONS);

    fun available(response: Any): Set<Long> {
        val rows = when (this) {
            TOPIC -> response as? JSONArray
            REPLY -> (response as? JSONObject)?.optJSONArray("posts")
            READ -> (response as? JSONObject)?.optJSONArray("notifications")
        } ?: return emptySet()
        return (0 until rows.length()).mapNotNull { i ->
            val row = rows.optJSONObject(i) ?: return@mapNotNull null
            val allowed = when (this) {
                TOPIC -> row.opt("cancreatediscussions") == true
                REPLY -> row.opt("isdeleted") != true && row.optJSONObject("capabilities")?.opt("reply") == true
                READ -> row.opt("read") == false
            }
            row.optLong("id").takeIf { allowed && it > 0 }
        }.toSet()
    }

    fun parameters(id: Long, subject: String, text: String): Map<String, String> {
        require(id > 0)
        if (this == READ) return mapOf(idField to id.toString())
        require(subject.isNotBlank() && subject.trim().length <= 255 && text.isNotBlank() && text.length <= 12000)
        return mapOf(idField to id.toString(), "subject" to subject.trim(), "message" to EduWrite.html(text), "messageformat" to "1")
    }

    fun confirms(value: Any, requestedId: Long): Boolean {
        val response = value as? JSONObject ?: return false
        if (response.has("warnings") && response.optJSONArray("warnings")?.length() != 0) return false
        val id = response.opt(responseId)?.toString()?.toLongOrNull() ?: return false
        return id > 0 && (this != READ || id == requestedId)
    }
}
