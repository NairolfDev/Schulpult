package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant

data class EduvidualItem(
    val id: Long,
    val title: String,
    val description: String = "",
    val at: Instant? = null,
    val author: String = "",
    val state: String = "",
    val grade: String = "",
    val files: List<String> = emptyList(),
    /** Course module id (Moodle "coursemodule"); used to link quizzes to the browser start page. */
    val module: Long = 0,
    /** Unterlagen: Moodle-Dateiadresse (nie mit Token) und Größe. */
    val fileUrl: String = "",
    val size: Long = 0,
    val fileName: String = "",
)

data class EduvidualSubmission(
    val state: String, val grade: String, val gradingState: String,
    /** Rückmeldung der Lehrkraft und ihre Dateien. */
    val comment: String = "", val files: List<EduvidualItem> = emptyList(),
    /** Zählt ab 0. */
    val attempt: Int = 0,
)

enum class EduvidualList(val function: String) {
    ASSIGNMENTS("mod_assign_get_assignments"),
    FORUMS("mod_forum_get_forums_by_courses"),
    DISCUSSIONS("mod_forum_get_forum_discussions"),
    POSTS("mod_forum_get_discussion_posts"),
    QUIZZES("mod_quiz_get_quizzes_by_courses"),
    ATTEMPTS("mod_quiz_get_user_attempts"),
    GRADES("gradereport_user_get_grade_items"),
    NOTIFICATIONS("message_popup_get_popup_notifications"),
    /** Kursinhalte (Dateien, Ordner, Links) für „Unterlagen“. */
    MATERIALS("core_course_get_contents");

    fun parameters(id: Long, userId: Long): Map<String, String> = when (this) {
        ASSIGNMENTS, FORUMS, QUIZZES -> mapOf("courseids[0]" to id.toString())
        DISCUSSIONS -> mapOf("forumid" to id.toString(), "sortorder" to "-1", "page" to "0", "perpage" to "50")
        POSTS -> mapOf("discussionid" to id.toString())
        ATTEMPTS -> mapOf("quizid" to id.toString(), "status" to "all")
        GRADES -> mapOf("courseid" to id.toString(), "userid" to userId.toString())
        MATERIALS -> mapOf("courseid" to id.toString())
        NOTIFICATIONS -> mapOf("useridto" to userId.toString(), "limit" to "50", "offset" to "0", "newestfirst" to "1")
    }
}

/** Eine Frist aus dem Moodle-Kalender. [instance] ist je nach Moodle-Version die Aktivitäts- oder die Kursmodul-ID. */
internal data class EduDeadline(val instance: Long, val kind: String, val courseId: Long, val course: String, val title: String, val at: Instant)

internal class EduvidualUnavailable : SchoolForbidden()

/** Moodle hat den Aufruf bearbeitet und abgelehnt: Ein Schreibaufruf mit diesem Fehler ist sicher nicht ausgeführt. */
internal class MoodleError(val code: String, val detail: String) : IllegalStateException("Eduvidual request failed")

internal object EduvidualActivities {
    fun parse(list: EduvidualList, response: Any, id: Long): List<EduvidualItem> {
        if (list == EduvidualList.MATERIALS) return materials(response as? JSONArray ?: error("Invalid course contents"))
        val rows = when (list) {
            EduvidualList.FORUMS -> response as? JSONArray ?: error("Invalid forum response")
            EduvidualList.ASSIGNMENTS -> {
                val objectResponse = response as JSONObject
                val course = objectResponse.getJSONArray("courses").rows().firstOrNull { it.optLong("id") == id }
                if (course == null && (objectResponse.optJSONArray("warnings")?.length() ?: 0) > 0) throw EduvidualUnavailable()
                course?.getJSONArray("assignments") ?: JSONArray()
            }
            EduvidualList.DISCUSSIONS -> (response as JSONObject).getJSONArray("discussions")
            EduvidualList.POSTS -> (response as JSONObject).getJSONArray("posts")
            EduvidualList.QUIZZES -> (response as JSONObject).getJSONArray("quizzes")
            EduvidualList.ATTEMPTS -> (response as JSONObject).getJSONArray("attempts")
            EduvidualList.GRADES -> (response as JSONObject).getJSONArray("usergrades").optJSONObject(0)
                ?.getJSONArray("gradeitems") ?: JSONArray()
            EduvidualList.NOTIFICATIONS -> (response as JSONObject).getJSONArray("notifications")
            EduvidualList.MATERIALS -> JSONArray()
        }
        val items = rows.rows().mapIndexedNotNull { index, row ->
            val idKey = if (list == EduvidualList.DISCUSSIONS) "discussion" else "id"
            val rowId = row.optLong(idKey).takeIf { it > 0 }
                ?: if (list == EduvidualList.GRADES) -index.toLong() - 1 else return@mapIndexedNotNull null
            when (list) {
                EduvidualList.ASSIGNMENTS -> EduvidualItem(
                    rowId, row.text("name"), row.text("intro"), row.instant("duedate"),
                    files = (row.fileNames("introattachments") + row.fileNames("introfiles")).distinct(), module = row.optLong("cmid"),
                )
                EduvidualList.FORUMS -> EduvidualItem(rowId, row.text("name"), row.text("intro"))
                EduvidualList.DISCUSSIONS -> EduvidualItem(
                    rowId, row.text("subject").ifBlank { row.text("name") }, row.text("message"),
                    row.instant("timemodified") ?: row.instant("modified") ?: row.instant("created"),
                    row.text("userfullname"),
                )
                EduvidualList.POSTS -> if (row.optBoolean("isdeleted")) null else EduvidualItem(
                    rowId, row.text("subject"), row.text("message"), row.instant("timecreated"),
                    row.optJSONObject("author")?.text("fullname").orEmpty(), files = row.fileNames("attachments"),
                )
                EduvidualList.QUIZZES -> EduvidualItem(rowId, row.text("name"), row.text("intro"), row.instant("timeclose"), module = row.optLong("coursemodule"))
                EduvidualList.ATTEMPTS -> EduvidualItem(
                    rowId, row.text("attempt"), at = row.instant("timefinish") ?: row.instant("timestart"),
                    state = row.text("state"), grade = row.text("sumgrades"),
                )
                EduvidualList.GRADES -> EduvidualItem(
                    rowId, row.text("itemname"), row.text("feedback"),
                    grade = listOf(row.text("gradeformatted"), row.text("rangeformatted"), row.text("percentageformatted"))
                        .filter(String::isNotBlank).joinToString(" · "),
                )
                EduvidualList.NOTIFICATIONS -> EduvidualItem(
                    rowId, row.text("subject"), row.text("smallmessage").ifBlank { row.text("fullmessage") },
                    row.instant("timecreated"), state = if (row.optBoolean("read")) "read" else "unread",
                )
                EduvidualList.MATERIALS -> null
            }
        }.distinctBy { it.id }
        return if (list == EduvidualList.POSTS) items.sortedWith(compareBy({ it.at }, { it.id })) else items
    }

    /** Module, die als Unterlage zählen (wie materialsOf in Flutter): Datei, Ordner, Link. */
    private val materialModules = setOf("resource", "folder", "url")

    /**
     * Unterlagen eines Kurses wie materialsOf in Flutter, neueste Datei zuerst, Links zuletzt.
     * [EduvidualItem.state] trägt den Modultyp, [EduvidualItem.module] die Modul-ID für den Browserlink.
     */
    fun materials(sections: JSONArray): List<EduvidualItem> {
        val out = mutableListOf<EduvidualItem>()
        for (section in sections.rows()) {
            val sectionName = section.text("name")
            for (module in (section.optJSONArray("modules") ?: JSONArray()).rows()) {
                val kind = module.text("modname")
                val cmid = module.optLong("id")
                if (kind !in materialModules || cmid <= 0) continue
                val files = module.optJSONArray("contents").rows().filter { it.text("type") == "file" && it.text("filename").isNotBlank() }
                fun file(row: JSONObject, title: String, where: List<String>, index: Int) =
                    fileItem(row, title, where.filter(String::isNotBlank).joinToString(" › "), kind, cmid, index)
                when (kind) {
                    "resource" -> files.firstOrNull()?.let { out += file(it, module.text("name").ifBlank { it.text("filename") }, listOf(sectionName), 0) }
                    "folder" -> files.forEachIndexed { i, f ->
                        val path = f.text("filepath").split('/').filter(String::isNotBlank)
                        out += file(f, f.text("filename"), listOf(sectionName, module.text("name")) + path, i)
                    }
                    else -> out += EduvidualItem(cmid * 1000, module.text("name"), sectionName, null, state = kind, module = cmid)
                }
            }
        }
        return out.sortedWith(compareByDescending<EduvidualItem> { it.at ?: Instant.EPOCH }.thenBy { it.title.lowercase() })
    }

    /** Eine Datei aus den Inhalten eines Moduls; dieselbe Kennung in „Unterlagen“ und im Kurs, damit sie nur einmal geladen wird. */
    fun fileItem(row: JSONObject, title: String, where: String, kind: String, module: Long, index: Int) =
        EduvidualItem(module * 1000 + index, title, where, row.instant("timemodified"), state = kind, module = module, fileUrl = row.text("fileurl"), size = row.optLong("filesize"), fileName = row.text("filename"))

    /** Seite des Moduls auf Eduvidual für den Browser; nie mit Token. Null bei unbekanntem Typ. */
    fun moduleUrl(kind: String, module: Long): String? = if (module > 0 && kind in materialModules) "${EduFiles.HOST}/mod/$kind/view.php?id=$module" else null

    /** Quizzes cannot be taken in the app; this is the browser start page. Null without a known module. */
    fun quizUrl(module: Long): String? = if (module > 0) "https://www.eduvidual.at/mod/quiz/view.php?id=$module" else null

    /** Antwort von core_calendar_get_action_events_by_timesort; ohne Zeit oder Kennung entfällt ein Eintrag. */
    fun deadlines(response: JSONObject): List<EduDeadline> = response.getJSONArray("events").rows().mapNotNull { row ->
        if (row.optLong("id") <= 0) return@mapNotNull null
        val at = row.instant("timesort") ?: row.instant("timestart") ?: return@mapNotNull null
        val course = row.optJSONObject("course")
        EduDeadline(row.optLong("instance"), row.text("modulename"), course?.optLong("id") ?: 0, course?.text("fullname").orEmpty(),
            row.text("activityname").ifBlank { row.text("name") }, at)
    }.sortedBy { it.at }

    fun submission(response: JSONObject): EduvidualSubmission {
        val attempt = response.optJSONObject("lastattempt")
        val submission = attempt?.optJSONObject("submission") ?: attempt?.optJSONObject("teamsubmission")
        val feedback = response.optJSONObject("feedback")
        val plugins = feedback?.optJSONArray("plugins").rows()
        fun parts(type: String, key: String) = plugins.filter { it.text("type") == type }.flatMap { it.optJSONArray(key).rows() }
        return EduvidualSubmission(
            submission?.text("status").orEmpty(),
            feedback?.text("gradefordisplay").orEmpty(),
            attempt?.text("gradingstatus").orEmpty(),
            parts("comments", "editorfields").map { it.text("text") }.filter(String::isNotBlank).joinToString("<br>"),
            parts("file", "fileareas").flatMap { it.optJSONArray("files").rows() }.filter { it.text("filename").isNotBlank() }
                .mapIndexed { i, file -> fileItem(file, file.text("filename"), "", "assignfeedback", 0, i) },
            submission?.optInt("attemptnumber") ?: 0,
        )
    }

    private fun JSONArray?.rows() = if (this == null) emptyList() else (0 until length()).mapNotNull(::optJSONObject)
    private fun JSONObject.text(key: String) = if (isNull(key)) "" else optString(key).trim()
    private fun JSONObject.instant(key: String) = optLong(key).takeIf { it > 0 }?.let(Instant::ofEpochSecond)
    private fun JSONObject.fileNames(key: String) = optJSONArray(key)?.rows().orEmpty().map { it.text("filename") }.filter(String::isNotBlank)
}
