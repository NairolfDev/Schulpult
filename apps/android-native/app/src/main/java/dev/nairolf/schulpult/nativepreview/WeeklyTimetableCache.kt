package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.Instant

/** Stunden als JSON-Liste für den Zwischenspeicher. */
internal object LessonJson {
    fun encode(lessons: List<Lesson>): String = JSONArray().also { rows ->
        lessons.forEach { l -> rows.put(JSONObject().put("id", l.id).put("date", l.date).put("start", l.start)
            .put("end", l.end).put("subject", l.subject).put("room", l.room).put("teacher", l.teacher)
            .put("longName", l.longName).put("status", l.status)) }
    }.toString()
    fun decode(json: String): List<Lesson> = JSONArray(json).let { rows ->
        (0 until rows.length()).map { i ->
            val l = rows.getJSONObject(i)
            Lesson(l.getLong("id"), l.getInt("date"), l.getInt("start"), l.getInt("end"),
                l.getString("subject"), l.getString("room"), l.getString("teacher"), l.getString("longName"), l.getString("status"))
        }
    }
}

/** Kennung eines WebUntis-Profils für alle Speicherorte (Hash aus Server, Schule und Benutzername, ohne Passwort). */
internal fun Credentials.scopeId(): String =
    sha256(listOf(server.trim().lowercase().removeSuffix("/"), school.trim(), username.trim()).joinToString("") { "${it.length}:$it" })

/** Wochen-Ablage bis Version 5.0.1. Wird nur noch einmal gelesen und in den [SchoolStore] übernommen (siehe [LegacyCache]). */
internal class WeeklyTimetableCache(private val storage: Storage) {
    interface Storage {
        fun read(key: String): String?
        fun write(key: String, value: String)
        fun removePrefix(prefix: String)
    }
    data class Snapshot(val lessons: List<Lesson>, val fetchedAt: Instant)
    private fun prefix(c: Credentials) = c.scopeId() + ":"
    fun clear(c: Credentials) = storage.removePrefix(prefix(c))
    fun save(c: Credentials, week: LocalDate, lessons: List<Lesson>, at: Instant = Instant.now()) =
        storage.write(prefix(c) + week, JSONObject().put("version", 1).put("at", at.toString()).put("lessons", JSONArray(LessonJson.encode(lessons))).toString())
    fun load(c: Credentials, week: LocalDate): Snapshot? = decode(storage.read(prefix(c) + week))

    companion object {
        fun decode(value: String?): Snapshot? = try {
            val json = JSONObject(value ?: "")
            require(json.getInt("version") == 1)
            Snapshot(LessonJson.decode(json.getJSONArray("lessons").toString()), Instant.parse(json.getString("at")))
        } catch (_: Exception) { null }
    }
}
