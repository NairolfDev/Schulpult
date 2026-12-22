package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.net.URI
import java.time.LocalDate
import java.time.format.DateTimeFormatter

/** Leser für Nachrichten, Sprechstunden, Dienste und Stundendetails von WebUntis. Unbekannte Zeilen werden übersprungen. */
internal object UntisExtras {
    /** Liste unter einem der Namen, auch in `data`. Weder Liste noch Objekt: keine Antwort dieser Schnittstelle. */
    private fun rows(value: Any?, vararg keys: String): List<JSONObject> {
        val data = (value as? JSONObject)?.opt("data")?.takeIf { it is JSONObject || it is JSONArray } ?: value
        if (data is JSONArray) return data.objects()
        check(data is JSONObject) { "Invalid response" }
        return keys.firstNotNullOfOrNull { data.optJSONArray(it) }.objects()
    }
    private fun unwrap(value: Any?): JSONObject = (value as? JSONObject ?: error("Invalid response")).let { it.optJSONObject("data") ?: it }
    private fun name(row: JSONObject, vararg keys: String): String = keys.firstNotNullOfOrNull { key ->
        (row.optJSONObject(key)?.str("displayName", "name", "longName") ?: row.str(key)).ifEmpty { null }
    }.orEmpty()

    // ---- Nachrichten
    /** [maxFileSize] in Byte; ohne Größe oder Anzahl keine Anhänge. */
    data class Permissions(val canWrite: Boolean, val showSent: Boolean, val showDrafts: Boolean, val maxFileSize: Long, val maxFileCount: Int) {
        val canAttach get() = maxFileSize > 0 && maxFileCount > 0
    }
    fun permissions(value: Any?): Permissions = unwrap(value).let {
        Permissions((it.optJSONArray("recipientOptions")?.length() ?: 0) > 0, it.opt("showSentTab") == true, it.opt("showDraftsTab") == true,
            it.num("maxFileSize").coerceAtLeast(0), it.num("maxFileCount").coerceIn(0, 20).toInt())
    }
    data class Recipient(val type: String, val userId: Long, val name: String, val detail: String)
    fun recipients(value: Any?): List<Recipient> = rows(value, "recipients", "persons").flatMap { group ->
        group.opt("persons").objects().mapNotNull { p ->
            Recipient(group.str("type"), p.num("userId"), p.str("displayName", "name"), (listOf(p.str("className")) + p.strings("tags")).filter(String::isNotBlank).joinToString(", "))
                .takeIf { it.userId > 0 && it.name.isNotEmpty() }
        }
    }
    const val SEND_PATH = "rest/view/v2/messages/users"
    fun replyPath(id: Long) = "rest/view/v2/messages/$id/reply"
    fun confirmPath(id: Long) = "rest/view/v1/messages/$id/read-confirmation"
    fun sendBody(subject: String, content: String, recipients: List<Long>): JSONObject = JSONObject().put("subject", subject).put("content", content)
        .put("requestConfirmation", false).put("recipientUserIds", JSONArray(recipients)).put("oneDriveAttachments", JSONArray()).put("forbidReply", false)
    fun replyBody(subject: String, content: String): JSONObject = JSONObject().put("subject", if (subject.startsWith("re:", true)) subject else "Re: $subject")
        .put("content", content).put("oneDriveAttachments", JSONArray())
    /** Gesendete Nachrichten in der Form des Posteingangs; „sender“ nennt die Empfänger. */
    fun sent(value: Any?): JSONArray = JSONArray(rows(value, "sentMessages", "messages", "items").map { row ->
        val to = listOf("recipientPersons", "recipientGroups", "recipients").flatMap { key -> row.optJSONArray(key)?.let { a -> (0 until a.length()).map { i -> a.optJSONObject(i)?.str("displayName", "name") ?: a.optString(i) } }.orEmpty() }
        JSONObject(row.toString()).put("sender", JSONObject().put("displayName", to.filter(String::isNotBlank).distinct().joinToString(", "))).put("isMessageRead", true)
    })
    fun unread(value: Any?): Int = unwrap(value).num("unreadMessagesCount").coerceIn(0, 9999).toInt()
    val attachmentId = Regex("[\\w-]{1,80}")
    data class Target(val url: String, val headers: Map<String, String>)
    /** Ziel eines Anhangs: nur https. Kopfzeilen, die zur Sitzung gehören könnten, gehen nie an einen fremden Rechner. */
    fun attachmentTarget(value: Any?): Target? {
        val answer = unwrap(value)
        val url = runCatching { URI(answer.str("downloadUrl")) }.getOrNull() ?: return null
        if (url.scheme != "https" || url.host.isNullOrEmpty() || url.userInfo != null) return null
        val list = answer.opt("additionalHeaders")
        val pairs = if (list is JSONObject) list.keys().asSequence().map { it to list.str(it) }.toList() else list.objects().map { it.str("key", "name") to it.str("value") }
        return Target(url.toString(), pairs.filter { (key, header) -> Regex("[\\w-]+").matches(key) && header.none { it == '\r' || it == '\n' } && !Regex("cookie|^host$|untis", RegexOption.IGNORE_CASE).containsMatchIn(key) }.toMap())
    }

    // ---- Sprechstunden
    data class OfficeClass(val id: Long, val name: String)
    fun officeClasses(value: Any?): List<OfficeClass> = rows(value, "classes", "klassen").map { OfficeClass(it.num("id"), it.str("label", "name", "displayName")) }.filter { it.id > 0 && it.name.isNotEmpty() }
    data class OfficeHour(val teacher: String, val whenText: String, val start: String, val end: String, val room: String, val email: String)
    /** `955` und `2026-12-16T09:55` werden `09:55`. */
    private fun clock(value: String): String = Regex("T(\\d{2}:\\d{2})").find(value)?.groupValues?.get(1)
        ?: value.toIntOrNull()?.takeIf { it in 1..2359 && it % 100 < 60 }?.let { "%02d:%02d".format(it / 100, it % 100) }.orEmpty()
    fun officeHours(value: Any?): List<OfficeHour> = rows(value, "hours", "officeHours", "rows").mapNotNull { row ->
        val from = row.str("startDateTime", "startTime")
        OfficeHour(name(row, "teacherName", "displayNameTeacher"), row.str("dayName").ifEmpty { Regex("^\\d{4}-\\d{2}-\\d{2}").find(from)?.value.orEmpty() },
            clock(from), clock(row.str("endDateTime", "endTime")), name(row, "room", "displayNameRooms"), row.str("email")).takeIf { it.teacher.isNotEmpty() && it.start.isNotEmpty() }
    }

    // ---- Dienste, Befreiungen
    data class DateRow(val title: String, val from: LocalDate, val to: LocalDate?, val text: String)
    private fun day(row: JSONObject, vararg keys: String): LocalDate? = row.str(*keys).take(10).replace("-", "").let { runCatching { LocalDate.parse(it, DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull() }
    /** Das Format ist unbestätigt, deshalb zählt nur, was sicher erkannt wird. */
    fun dateRows(value: Any?): List<DateRow> = rows(value, "classServices", "services", "exemptions", "rows", "items").mapNotNull { row ->
        val from = day(row, "startDate", "dateFrom", "date") ?: return@mapNotNull null
        val title = NativeMessages.text(name(row, "name", "serviceName", "studentName", "student"))
        val more = NativeMessages.text(name(row, "text", "note").ifEmpty { name(row, "reason", "reasonName") })
        if (title.isEmpty() && more.isEmpty()) null else DateRow(title.ifEmpty { more }, from, day(row, "endDate", "dateTo").takeIf { it != from }, more.takeIf { title.isNotEmpty() }.orEmpty())
    }

    // ---- Stundendetails
    data class LessonInfo(val topic: String, val homework: List<String>, val notes: String, val files: List<String>) {
        val empty get() = topic.isEmpty() && homework.isEmpty() && notes.isEmpty() && files.isEmpty()
    }
    fun lessonInfo(value: Any?): LessonInfo {
        val entries = rows(value, "calendarEntries", "entries", "items")
        fun plain(text: String) = NativeMessages.text(text)
        fun files(row: JSONObject) = row.opt("attachments").objects().map { it.str("name", "fileName", "displayName") }
        val homework = entries.flatMap { it.opt("homeworks").objects() }
        return LessonInfo(
            entries.map { e -> plain(e.str("teachingContent").ifEmpty { name(e, "lessonTopic", "topic").ifEmpty { e.optJSONObject("topic").str("text") } }) }.filter(String::isNotEmpty).distinct().joinToString("\n"),
            homework.map { h -> listOf(plain(h.str("text")), plain(h.str("remark"))).filter(String::isNotEmpty).joinToString(" – ") }.filter(String::isNotEmpty).distinct(),
            entries.map { plain(it.str("notesAll", "lessonInfo")) }.filter(String::isNotEmpty).distinct().joinToString("\n"),
            (entries + homework).flatMap(::files).filter(String::isNotEmpty).distinct(),
        )
    }
}
