package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.net.URI

/** Name and size of a file on an Eduvidual submission. The download address never leaves the repository. */
internal data class EduFileInfo(val name: String, val size: Long)
internal class EduRemoteFile(val name: String, val size: Long, val url: String)
internal class EduFileAdd(val name: String, val bytes: ByteArray)
internal data class EduFileState(val files: List<EduFileInfo>, val maxFiles: Int, val maxBytes: Int, val editable: Boolean)

/** Pure rules for file submissions; mirrors the web gateway. Moodle replaces the whole file list on save. */
internal object EduFiles {
    const val MAX_FILE_BYTES = 5 * 1024 * 1024
    const val MAX_FILES = 20
    const val HOST = "https://www.eduvidual.at"
    enum class Problem { EMPTY, TOO_MANY, INVALID, TOO_LARGE }

    private fun JSONArray?.rows() = if (this == null) emptyList() else (0 until length()).mapNotNull { optJSONObject(it) }

    private fun fileConfig(assignment: JSONObject, name: String) =
        assignment.optJSONArray("configs").rows().firstOrNull { it.optString("subtype") == "assignsubmission" && it.optString("plugin") == "file" && it.optString("name") == name }?.opt("value")?.toString()

    fun enabled(assignment: JSONObject) = fileConfig(assignment, "enabled") == "1"

    /** Limits from the assignment's file plugin; never above the client maximum. */
    fun limits(assignment: JSONObject): Pair<Int, Int> {
        val count = fileConfig(assignment, "maxfilesubmissions")?.toLongOrNull() ?: 0
        val bytes = fileConfig(assignment, "maxsubmissionsizebytes")?.toLongOrNull() ?: 0
        return (if (count > 0) minOf(count, MAX_FILES.toLong()).toInt() else MAX_FILES) to
            (if (bytes > 0) minOf(bytes, MAX_FILE_BYTES.toLong()).toInt() else MAX_FILE_BYTES)
    }

    /** Files on the current submission; null when the status has no file area (so nothing may be edited). */
    fun remote(last: JSONObject): List<EduRemoteFile>? {
        val sub = last.optJSONObject("submission") ?: last.optJSONObject("teamsubmission")
        val plugin = sub?.optJSONArray("plugins").rows().firstOrNull { it.optString("type") == "file" }
        val area = plugin?.optJSONArray("fileareas").rows().firstOrNull { it.optString("area") == "submission_files" }
        val files = area?.optJSONArray("files") ?: return null
        return files.rows().map { EduRemoteFile(it.optString("filename"), it.optLong("filesize"), it.optString("fileurl")) }
    }

    /** Null when the assignment takes no files. Editing needs drafts (or [direct], where saving hands in), the plugin, edit rights and a file area. */
    fun parse(assignment: JSONObject, last: JSONObject, direct: Boolean = false): EduFileState? {
        if (!enabled(assignment)) return null
        val remote = remote(last)
        val (count, bytes) = limits(assignment)
        val editable = (direct || assignment.optInt("submissiondrafts") == 1) && last.optBoolean("canedit") && remote != null
        return EduFileState(remote.orEmpty().map { EduFileInfo(it.name, it.size) }, count, bytes, editable)
    }

    fun validName(name: String) = name.isNotEmpty() && name != "." && name != ".." &&
        name.toByteArray(Charsets.UTF_8).size <= 255 && name.none { it.code < 0x20 || it.code == 0x7f || it == '/' || it == '\\' }

    /** Existing files that stay: not removed and not overwritten by a new file of the same name. */
    fun kept(existing: List<String>, removed: Set<String>, added: List<String>) = existing.filter { it !in removed && it !in added }

    /** Why this resulting file set cannot be saved; null when it can. The last file cannot be removed. */
    fun problem(kept: List<String>, added: List<EduFileAdd>, maxFiles: Int, maxBytes: Int): Problem? {
        val names = kept + added.map { it.name }
        return when {
            names.isEmpty() -> Problem.EMPTY
            names.size > maxFiles -> Problem.TOO_MANY
            names.toSet().size != names.size || !names.all(::validName) || added.any { it.bytes.isEmpty() } -> Problem.INVALID
            added.any { it.bytes.size > maxBytes } -> Problem.TOO_LARGE
            else -> null
        }
    }

    /** The Moodle token may only travel to the Eduvidual host over HTTPS. Throws for any other address. */
    fun tokenFileUrl(input: String, token: String): String {
        val url = try { URI(input) } catch (_: Exception) { throw SecurityException("file address") }
        fun bare(host: String?) = host.orEmpty().lowercase().removePrefix("www.")
        val path = url.rawPath.orEmpty()
        if (url.scheme != "https" || bare(url.host) != "eduvidual.at" || url.userInfo != null || url.port != -1 || !path.contains("/pluginfile.php"))
            throw SecurityException("file address")
        val fixed = if (path.contains("/webservice/pluginfile.php")) path else path.replace("/pluginfile.php", "/webservice/pluginfile.php")
        val query = url.rawQuery.orEmpty().split('&').filter { it.isNotEmpty() && !it.startsWith("token=") } + "token=$token"
        return "https://${url.host}$fixed?${query.joinToString("&")}"
    }

    /** Unterlagen werden gestreamt; wie in Flutter ab 50 MB Obergrenze. */
    const val MATERIAL_MAX_BYTES = 50L * 1024 * 1024

    /** Ein Dateiname für das Speichern: ohne Pfadzeichen, nie leer. */
    fun saveName(raw: String) = cleanName(raw).ifBlank { "datei" }

    /** Ob eine Unterlage heruntergeladen werden darf: bekannte Adresse und Größe im Limit (unbekannte Größe 0 ist erlaubt, wird beim Lesen begrenzt). */
    fun canDownload(url: String, size: Long) = url.isNotBlank() && size in 0..MATERIAL_MAX_BYTES

    /** One upload response: every file in order, same positive item id, user draft area. */
    fun uploadItem(response: Any, names: List<String>): Long? {
        val items = (response as? JSONArray).rows()
        if (items.isEmpty() || items.size != names.size) return null
        val id = items[0].optLong("itemid")
        val ok = id > 0 && items.indices.all { i ->
            items[i].optLong("itemid") == id && items[i].optString("component") == "user" && items[i].optString("filearea") == "draft" && items[i].optString("filename") == names[i]
        }
        return if (ok) id else null
    }

    private fun key(files: List<EduFileInfo>) = files.map { "${it.name}\n${it.size}" }.sorted()
    fun sameFiles(a: List<EduFileInfo>?, b: List<EduFileInfo>?) = a != null && b != null && key(a) == key(b)
}

/** A picked file's display name made safe for Moodle: forbidden characters become "_", at most 255 UTF-8 bytes. */
internal fun EduFiles.cleanName(raw: String): String {
    var name = raw.map { if (it.code < 0x20 || it.code == 0x7f || it == '/' || it == '\\') '_' else it }.joinToString("").trim()
    while (name.toByteArray(Charsets.UTF_8).size > 255) name = name.dropLast(1)
    return name
}
