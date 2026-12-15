package dev.nairolf.schulpult.nativepreview

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.core.text.HtmlCompat
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import java.security.MessageDigest
import java.time.Instant
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Encrypted read snapshots. Both the WebUntis and Moodle identities bind every entry. */
internal class EduvidualCache(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("eduvidual_cache_v1", Context.MODE_PRIVATE)
    private val alias = "schulpult.eduvidual.cache.v1"
    private val maxEntries = 100
    private val maxBytes = 2 * 1024 * 1024
    private val maxEntryBytes = 256 * 1024
    private val coursesKey = hash("courses")

    data class Snapshot<T>(val value: T, val at: Instant)

    inner class Scope internal constructor(val id: String) {
        private var active = true

        fun invalidate() { active = false }

        fun courses() = read("courses") { value ->
            JSONArray(value).decode { SchoolEntry(it.getString("title"), it.getString("detail"), it.getLong("id")) }
        }

        fun saveCourses(courses: List<SchoolEntry>) = write("courses") {
            JSONArray(courses.map {
                JSONObject().put("id", it.id).put("title", clean(it.title)).put("detail", clean(it.detail))
            }).toString()
        }

        fun activities(list: EduvidualList, id: Long) = read("$list:$id") { value ->
            JSONArray(value).decode {
                val files = it.getJSONArray("files")
                EduvidualItem(
                    it.getLong("id"), it.getString("title"), it.getString("description"),
                    it.optString("at").takeIf(String::isNotEmpty)?.let(Instant::parse),
                    it.getString("author"), it.getString("state"), it.getString("grade"),
                    (0 until files.length()).map(files::getString),
                    it.optLong("module"),
                )
            }
        }

        fun saveActivities(list: EduvidualList, id: Long, items: List<EduvidualItem>) = write("$list:$id") {
            JSONArray(items.map {
                JSONObject().put("id", it.id).put("title", clean(it.title))
                    .put("description", clean(it.description)).put("at", it.at?.toString())
                    .put("author", clean(it.author)).put("state", clean(it.state)).put("grade", clean(it.grade))
                    .put("files", JSONArray(it.files.map(::clean).filter(String::isNotBlank))).put("module", it.module)
            }).toString()
        }

        fun submission(id: Long) = read("submission:$id") {
            val value = JSONObject(it)
            EduvidualSubmission(value.getString("state"), value.getString("grade"), value.getString("gradingState"))
        }

        fun saveSubmission(id: Long, submission: EduvidualSubmission) = write("submission:$id") {
            JSONObject().put("state", clean(submission.state)).put("grade", clean(submission.grade))
                .put("gradingState", clean(submission.gradingState)).toString()
        }

        /** Unsent online text typed on this device. Kept longest when the cache is full; never sent automatically. */
        fun localDraft(assignmentId: Long) = read("localdraft:$assignmentId") { it }
        fun saveLocalDraft(assignmentId: Long, text: String) = write("localdraft:$assignmentId", keep = true) { text }

        private fun <T> read(name: String, decode: (String) -> T): Snapshot<T>? =
            if (!active) null else runCatching {
                load(id, name)?.let { Snapshot(decode(it.value), it.at) }
            }.getOrNull()

        private fun write(name: String, keep: Boolean = false, encode: () -> String) {
            if (active) runCatching { save(id, name, encode(), keep) }
        }
    }

    private val urlOrToken = Regex("""(?i)(?:[a-z][a-z0-9+.-]*://|mailto:|www\.|/(?:pluginfile|token|draftfile)\.php/|//(?=\S)|(?:ws|private|access[_-]?)?token\s*[=:]\s*)[^\s<>"']+""")

    private fun clean(value: String) =
        HtmlCompat.fromHtml(value, HtmlCompat.FROM_HTML_MODE_COMPACT).toString().replace(urlOrToken, "").trim()

    private fun <T> JSONArray.decode(read: (JSONObject) -> T) = (0 until length()).map { read(getJSONObject(it)) }

    private fun hash(value: String) = MessageDigest.getInstance("SHA-256").digest(value.toByteArray(Charsets.UTF_8))
        .joinToString("") { "%02x".format(it) }

    private fun profileId(profile: Credentials): String {
        val fields = listOf(profile.server.trim().lowercase().removeSuffix("/"), profile.school.trim(), profile.username.trim())
        return hash(fields.joinToString("") { "${it.length}:$it" })
    }

    fun profileKey(profile: Credentials) = profileId(profile)
    fun scope(profile: Credentials, username: String) = Scope("${profileId(profile)}:${hash(username.trim())}")

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    private fun entry(scope: String, name: String) = "$scope:${hash(name)}"

    @Synchronized private fun save(scope: String, name: String, value: String, keep: Boolean = false) {
        val payload = value.toByteArray(Charsets.UTF_8)
        if (payload.size > maxEntryBytes) return
        val id = entry(scope, name)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()); updateAAD(id.toByteArray()) }
        val data = cipher.doFinal(payload)
        val row = JSONObject().put("at", Instant.now().toString()).put("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
            .put("data", Base64.encodeToString(data, Base64.NO_WRAP)).put("keep", keep).toString()
        val rows = prefs.all.mapNotNull { (k, v) -> (v as? String)?.let { k to it } }.toMap().toMutableMap()
        rows[id] = row
        val evictionOrder = rows.entries.sortedWith(
            compareBy(
                { it.key.substringAfterLast(':') == coursesKey || runCatching { JSONObject(it.value).optBoolean("keep") }.getOrDefault(false) },
                { runCatching { Instant.parse(JSONObject(it.value).getString("at")) }.getOrDefault(Instant.MIN) },
            ),
        )
        var bytes = rows.values.sumOf { it.length }
        for ((key, entry) in evictionOrder) {
            if (rows.size <= maxEntries && bytes <= maxBytes) break
            rows.remove(key)
            bytes -= entry.length
        }
        val edit = prefs.edit().clear()
        rows.forEach { (key, entry) -> edit.putString(key, entry) }
        edit.apply()
    }

    @Synchronized private fun load(scope: String, name: String): Snapshot<String>? {
        val id = entry(scope, name)
        val value = prefs.getString(id, null) ?: return null
        val row = JSONObject(value)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, Base64.decode(row.getString("iv"), Base64.NO_WRAP)))
            updateAAD(id.toByteArray())
        }
        val payload = cipher.doFinal(Base64.decode(row.getString("data"), Base64.NO_WRAP))
        return Snapshot(String(payload, Charsets.UTF_8), Instant.parse(row.getString("at")))
    }

    @Synchronized fun clear(profile: Credentials) {
        val prefix = "${profileId(profile)}:"
        val edit = prefs.edit()
        prefs.all.keys.filter { it.startsWith(prefix) }.forEach { edit.remove(it) }
        edit.apply()
    }
}
