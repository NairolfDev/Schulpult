package dev.nairolf.schulpult.nativepreview

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.time.LocalDate
import java.time.Instant

/** Weekly snapshots contain school data only; sign-in secrets remain in CredentialVault. */
internal class WeeklyTimetableCache(private val storage: Storage) {
    interface Storage {
        fun read(key: String): String?
        fun write(key: String, value: String)
        fun removePrefix(prefix: String)
    }
    constructor(context: Context) : this(object : Storage {
        private val prefs = context.applicationContext.getSharedPreferences("weekly_timetable", Context.MODE_PRIVATE)
        override fun read(key: String) = prefs.getString(key, null)
        override fun write(key: String, value: String) { prefs.edit().putString(key, value).apply() }
        override fun removePrefix(prefix: String) {
            val edit = prefs.edit()
            prefs.all.keys.filter { it.startsWith(prefix) }.forEach { edit.remove(it) }
            edit.apply()
        }
    })
    data class Snapshot(val lessons: List<Lesson>, val fetchedAt: Instant)
    private fun prefix(c: Credentials): String {
        val identity = listOf(c.server.trim().lowercase().removeSuffix("/"), c.school.trim(), c.username.trim())
            .joinToString("") { "${it.length}:$it" }
        return MessageDigest.getInstance("SHA-256").digest(identity.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) } + ":"
    }
    fun clear(c: Credentials) = storage.removePrefix(prefix(c))
    fun save(c: Credentials, week: LocalDate, lessons: List<Lesson>, at: Instant = Instant.now()) {
        val rows = JSONArray()
        lessons.forEach { l -> rows.put(JSONObject().put("id", l.id).put("date", l.date).put("start", l.start)
            .put("end", l.end).put("subject", l.subject).put("room", l.room).put("teacher", l.teacher)
            .put("longName", l.longName).put("status", l.status)) }
        storage.write(prefix(c) + week, JSONObject().put("version", 1).put("at", at.toString()).put("lessons", rows).toString())
    }
    fun load(c: Credentials, week: LocalDate): Snapshot? {
        return try {
        val json = JSONObject(storage.read(prefix(c) + week) ?: return null)
        require(json.getInt("version") == 1)
        val rows = json.getJSONArray("lessons")
        val lessons = (0 until rows.length()).map { i ->
            val l = rows.getJSONObject(i)
            Lesson(l.getLong("id"), l.getInt("date"), l.getInt("start"), l.getInt("end"),
                l.getString("subject"), l.getString("room"), l.getString("teacher"), l.getString("longName"), l.getString("status"))
        }
        Snapshot(lessons, Instant.parse(json.getString("at")))
        } catch (_: Exception) { null }
    }
}
