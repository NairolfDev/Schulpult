package dev.nairolf.schulpult.nativepreview

import android.content.Context
import android.util.Base64
import androidx.core.text.HtmlCompat
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.time.Instant
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Eduvidual-Daten als JSON-Text. Texte laufen durch [clean], damit nie eine Adresse mit Token gespeichert wird. */
internal object EduvidualCodec {
    private val urlOrToken = Regex("""(?i)(?:[a-z][a-z0-9+.-]*://|mailto:|www\.|/(?:pluginfile|token|draftfile)\.php/|//(?=\S)|(?:ws|private|access[_-]?)?token\s*[=:]\s*)[^\s<>"']+""")
    fun withoutAddresses(value: String) = value.replace(urlOrToken, "").trim()
    /** Dateiadresse ohne Abfrageteil: Dort stünde ein Token. */
    fun fileAddress(url: String) = url.substringBefore('?').substringBefore('#')

    private fun <T> JSONArray.decode(read: (JSONObject) -> T) = (0 until length()).map { read(getJSONObject(it)) }

    fun courses(value: String) = JSONArray(value).decode { SchoolEntry(it.getString("title"), it.getString("detail"), it.getLong("id")) }
    fun courses(courses: List<SchoolEntry>, clean: (String) -> String) = JSONArray(courses.map {
        JSONObject().put("id", it.id).put("title", clean(it.title)).put("detail", clean(it.detail))
    }).toString()

    /** Bis 5.0.1 stand hier nur die Liste, jetzt auch die erlaubten Aktionen (vor jedem Senden wird live geprüft). */
    fun page(value: String): EduActivityPage {
        val root = if (value.trimStart().startsWith("[")) JSONObject().put("items", JSONArray(value)) else JSONObject(value)
        val actions = root.optJSONArray("actions") ?: JSONArray()
        return EduActivityPage(root.getJSONArray("items").decode(::item), (0 until actions.length()).map(actions::getLong).toSet())
    }
    fun page(page: EduActivityPage, clean: (String) -> String): String =
        JSONObject().put("actions", JSONArray(page.actionIds.toList())).put("items", JSONArray(page.items.map { item(it, clean) })).toString()

    private fun item(it: JSONObject): EduvidualItem {
            val files = it.getJSONArray("files")
            return EduvidualItem(
                it.getLong("id"), it.getString("title"), it.getString("description"),
                it.optString("at").takeIf(String::isNotEmpty)?.let(Instant::parse),
                it.getString("author"), it.getString("state"), it.getString("grade"),
                (0 until files.length()).map(files::getString),
                it.optLong("module"), it.optString("url"), it.optLong("size"), it.optString("name"),
            )
    }
    private fun item(it: EduvidualItem, clean: (String) -> String): JSONObject =
        JSONObject().put("id", it.id).put("title", clean(it.title))
            .put("description", clean(it.description)).put("at", it.at?.toString())
            .put("author", clean(it.author)).put("state", clean(it.state)).put("grade", clean(it.grade))
            .put("files", JSONArray(it.files.map(clean).filter(String::isNotBlank))).put("module", it.module)
            .put("url", fileAddress(it.fileUrl)).put("size", it.size).put("name", clean(it.fileName))

    fun submission(value: String) = JSONObject(value).let { EduvidualSubmission(it.getString("state"), it.getString("grade"), it.getString("gradingState"),
        it.optString("comment"), it.optJSONArray("files")?.decode(::item).orEmpty(), it.optInt("attempt")) }
    fun submission(value: EduvidualSubmission, clean: (String) -> String) = JSONObject().put("state", clean(value.state))
        .put("grade", clean(value.grade)).put("gradingState", clean(value.gradingState))
        .put("comment", clean(value.comment)).put("files", JSONArray(value.files.map { item(it, clean) })).put("attempt", value.attempt).toString()

    fun deadlines(value: String) = JSONArray(value).decode {
        EduDeadline(it.getLong("instance"), it.getString("kind"), it.getLong("courseId"), it.getString("course"), it.getString("title"), Instant.parse(it.getString("at")))
    }
    fun deadlines(rows: List<EduDeadline>, clean: (String) -> String) = JSONArray(rows.map {
        JSONObject().put("instance", it.instance).put("kind", it.kind).put("courseId", it.courseId).put("course", clean(it.course)).put("title", clean(it.title)).put("at", it.at.toString())
    }).toString()
}

/**
 * Lesesicht auf Eduvidual im gemeinsamen [SchoolStore], verschlüsselt abgelegt. Beide Anmeldungen (WebUntis und Moodle)
 * stecken in Bereich und Schlüssel. Nicht gesendete Texte liegen getrennt, damit „Zwischenspeicher leeren“ sie behält.
 */
internal class EduvidualCache(context: Context, private val store: SchoolStore) {
    private val legacy = LegacyEduvidualCache(context)
    private val drafts = FileStorage(File(context.applicationContext.noBackupFilesDir, "edu_text_drafts"), keystoreDraftSealer())

    data class Snapshot<T>(val value: T, val at: Instant)

    /** [id] bindet auch die vorgemerkten Dateien ([EduFileDrafts]) und bleibt daher wie bis 5.0.1. */
    inner class Scope internal constructor(profile: Credentials, username: String, val persistent: Boolean) {
        private val user = sha256(username.trim())
        val id = "${profile.scopeId()}:$user"
        val scope = (if (persistent) "" else SchoolStore.VOLATILE) + sealed(profile)

        fun key(name: String) = "$user:$name"
        fun listKey(list: EduvidualList, id: Long) = key("$list:$id")
        fun submissionKey(id: Long) = key("submission:$id")
        /** Alles nicht Gesendete dieses Kontos außer den Abgabetexten (die behalten ihre Ablage aus 5.0.1). */
        val unsent = LocalDrafts(drafts, scope, persistent)
        fun draftKey(name: String) = key("unsent:$name")
        val functionsKey get() = key("functions")
        val coursesKey get() = key("courses")
        val deadlinesKey get() = key("deadlines")

        fun courses(): Snapshot<List<SchoolEntry>>? = read(coursesKey, "courses", EduvidualCodec::courses)
        fun page(list: EduvidualList, id: Long): Snapshot<EduActivityPage>? = read(listKey(list, id), "$list:$id", EduvidualCodec::page)
        fun activities(list: EduvidualList, id: Long): Snapshot<List<EduvidualItem>>? {
            val saved = page(list, id) ?: return null
            return Snapshot(saved.value.items, saved.at)
        }
        fun submission(id: Long): Snapshot<EduvidualSubmission>? = read(submissionKey(id), "submission:$id", EduvidualCodec::submission)
        fun deadlines(): Snapshot<List<EduDeadline>>? = read(deadlinesKey, null, EduvidualCodec::deadlines)

        /** Unsent online text typed on this device; never sent automatically. */
        fun localDraft(assignmentId: Long): Snapshot<String>? {
            if (!persistent) return null
            val key = key("localdraft:$assignmentId")
            val saved = drafts.read(scope, key) ?: legacy.take(id, "localdraft:$assignmentId") { drafts.write(scope, key, it) }
            return saved?.let { Snapshot(it.json, it.at) }
        }
        fun saveLocalDraft(assignmentId: Long, text: String) {
            if (persistent) runCatching { drafts.write(scope, key("localdraft:$assignmentId"), SchoolStore.Snapshot(text, Instant.now())) }
        }

        private fun <T> read(key: String, old: String?, decode: (String) -> T): Snapshot<T>? {
            if (persistent && old != null && store.peek(scope, key) == null) legacy.take(id, old) { store.adopt(scope, key, it.json, it.at) }
            return runCatching { store.peek(scope, key)?.let { Snapshot(decode(it.json), it.at) } }.getOrNull()
        }
    }

    fun scope(profile: Credentials, username: String, persistent: Boolean = true) = Scope(profile, username, persistent)

    /** Alles zu Eduvidual dieses Profils, auch nicht gesendete Texte. */
    fun clear(profile: Credentials) {
        store.clear(sealed(profile))
        store.clear(SchoolStore.VOLATILE + sealed(profile))
        drafts.clear(sealed(profile))
        legacy.clear(profile.scopeId())
    }
    /** „Zwischenspeicher leeren“: Nur noch nicht übernommene Entwürfe bleiben in der alten Ablage. */
    fun clearLoaded() = legacy.clearLoaded()

    companion object {
        private fun sealed(profile: Credentials) = FileStorage.SEALED + profile.scopeId()
        fun clean(value: String) = EduvidualCodec.withoutAddresses(HtmlCompat.fromHtml(value, HtmlCompat.FROM_HTML_MODE_COMPACT).toString())
    }
}

/**
 * Verschlüsselte Ablage bis 5.0.1. Die Namen sind Hashwerte, daher wird jeder Eintrag erst beim ersten Zugriff übernommen und
 * dann hier gelöscht.
 */
private class LegacyEduvidualCache(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("eduvidual_cache_v1", Context.MODE_PRIVATE)
    private val alias = "schulpult.eduvidual.cache.v1"

    private val key by lazy { KeyStore.getInstance("AndroidKeyStore").apply { load(null) }.getKey(alias, null) as SecretKey }

    /** Liest einen Eintrag, übergibt ihn an [adopt] und löscht ihn erst danach. */
    fun take(scope: String, name: String, adopt: (SchoolStore.Snapshot) -> Unit): SchoolStore.Snapshot? {
        val id = "$scope:${sha256(name)}"
        val value = prefs.getString(id, null) ?: return null
        return runCatching {
            val row = JSONObject(value)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
                init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, Base64.decode(row.getString("iv"), Base64.NO_WRAP)))
                updateAAD(id.toByteArray())
            }
            SchoolStore.Snapshot(String(cipher.doFinal(Base64.decode(row.getString("data"), Base64.NO_WRAP)), Charsets.UTF_8), Instant.parse(row.getString("at")))
        }.getOrNull()?.also { if (runCatching { adopt(it) }.isSuccess) prefs.edit().remove(id).apply() }
    }

    fun clear(profileId: String) = remove { key, _ -> key.startsWith("$profileId:") }
    fun clearLoaded() = remove { _, value -> !runCatching { JSONObject(value as String).optBoolean("keep") }.getOrDefault(false) }
    private fun remove(which: (String, Any?) -> Boolean) {
        val edit = prefs.edit()
        prefs.all.filter { which(it.key, it.value) }.keys.forEach(edit::remove)
        edit.apply()
    }
}
