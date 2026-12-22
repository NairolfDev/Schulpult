package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject

internal data class EduWriteState(val drafts: Boolean, val statement: Boolean, val statementText: String,
                                  val textEnabled: Boolean, val canEdit: Boolean, val canSubmit: Boolean,
                                  val state: String, val html: String, val files: EduFileState? = null) {
    /** Aufgabe ohne Entwürfe: Speichern ist schon die Abgabe. Eine verlangte Erklärung lässt sich dabei nicht mitschicken, das geht nur im Browser. */
    val direct get() = !drafts && !statement
    val writable get() = canEdit && (drafts || direct)
    /** Zustand, der nach dem Speichern am Server stehen muss. */
    val savedState get() = if (drafts) "draft" else "submitted"
    fun authorizesSubmission(accepted: String?) = drafts && canSubmit && (!statement || statementText.isNotBlank() && statementText == accepted)
}
internal class EduWriteUncertain : IllegalStateException()

internal object EduWrite {
    fun parse(assignments: JSONObject, status: JSONObject, courseId: Long, assignmentId: Long): EduWriteState {
        val courses = assignments.getJSONArray("courses")
        val course = (0 until courses.length()).mapNotNull { courses.optJSONObject(it) }.firstOrNull { it.optLong("id") == courseId } ?: throw EduvidualUnavailable()
        val rows = course.getJSONArray("assignments")
        val assignment = (0 until rows.length()).mapNotNull { rows.optJSONObject(it) }.firstOrNull { it.optLong("id") == assignmentId } ?: throw EduvidualUnavailable()
        // Missing settings are unknown, not permission to hand in work.
        check(assignment.has("submissiondrafts") && assignment.has("requiresubmissionstatement"))
        val configs = assignment.getJSONArray("configs")
        val textEnabled = (0 until configs.length()).mapNotNull { configs.optJSONObject(it) }.any {
            it.optString("subtype") == "assignsubmission" && it.optString("plugin") == "onlinetext" && it.optString("name") == "enabled" && it.optString("value") == "1"
        }
        val last = status.getJSONObject("lastattempt")
        val sub = last.optJSONObject("submission") ?: last.optJSONObject("teamsubmission")
        val plugins = sub?.optJSONArray("plugins")
        var html = ""
        for (i in 0 until (plugins?.length() ?: 0)) {
            val plugin = plugins?.optJSONObject(i) ?: continue
            if (plugin.optString("type") != "onlinetext") continue
            val fields = plugin.optJSONArray("editorfields") ?: continue
            for (j in 0 until fields.length()) {
                val field = fields.optJSONObject(j) ?: continue
                if (field.optString("name") == "onlinetext") html = field.optString("text")
            }
        }
        return EduWriteState(assignment.optInt("submissiondrafts") == 1, assignment.optInt("requiresubmissionstatement") == 1,
            assignment.opt("submissionstatement") as? String ?: "", textEnabled, last.optBoolean("canedit"),
            last.optBoolean("cansubmit"), sub?.optString("status").orEmpty(), html, EduFiles.parse(assignment, last, direct = assignment.optInt("submissiondrafts") == 0 && assignment.optInt("requiresubmissionstatement") == 0))
    }
    /** Start text of the editor: unsent local text wins over the server copy so offline work is never overwritten. */
    fun initialDraft(local: String?, server: String) = if (local.isNullOrBlank()) server else local
    fun html(text: String) = text.trim().replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace(Regex("\\r?\\n"), "<br>")
    fun checkResponse(value: Any) {
        val confirmed = when {
            value is JSONArray -> value.length() == 0
            value is JSONObject -> value.optJSONArray("warnings")?.length() == 0
            else -> value === JSONObject.NULL
        }
        check(confirmed)
    }
}
