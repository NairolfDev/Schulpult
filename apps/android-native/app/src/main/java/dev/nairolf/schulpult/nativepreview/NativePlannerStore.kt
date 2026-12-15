package dev.nairolf.schulpult.nativepreview

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.time.LocalDateTime
import java.util.UUID

/** Flutter-compatible planner JSON, scoped to a school account; credentials never enter storage. */
internal class NativePlannerStore(private val storage: Storage, credentials: Credentials) {
    interface Storage { fun read(key: String): String?; fun write(key: String, value: String) }
    constructor(context: Context, credentials: Credentials) : this(object : Storage {
        private val prefs = context.applicationContext.getSharedPreferences("native_planner", Context.MODE_PRIVATE)
        override fun read(key: String) = prefs.getString(key, null)
        override fun write(key: String, value: String) { prefs.edit().putString(key, value).apply() }
    }, credentials)
    private val key: String = listOf(credentials.server.trim().lowercase().removeSuffix("/"), credentials.school.trim(), credentials.username.trim())
        .joinToString("") { "${it.length}:$it" }.let { input ->
            MessageDigest.getInstance("SHA-256").digest(input.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }
        }
    private var data = try { storage.read(key)?.let(::JSONObject) ?: empty() } catch (_: Exception) { empty() }
    private fun empty() = JSONObject().put("todos", JSONArray()).put("notes", JSONObject()).put("homeworkDone", JSONArray())
    fun snapshot(): JSONObject = JSONObject(data.toString())
    fun applySynced(next: JSONObject, persist: Boolean = true) {
        if (next.toString() != data.toString()) {
            if (persist) storage.write(key, next.toString())
            data = next
        }
    }
    private fun change(update: (JSONObject) -> Unit) {
        val next = snapshot()
        update(next)
        NativeProfileSync.stamp(data, next, isBook = false)
        applySynced(next)
    }
    /** Sicherungsimport: übernimmt die Felder und stempelt Unterschiede für den Abgleich. */
    fun importFrom(next: JSONObject) = change { planner -> next.keys().forEach { if (it != "_nativeEditedAt") planner.put(it, next.get(it)) } }
    fun tasks(): List<JSONObject> {
        val rows = data.optJSONArray("todos") ?: return emptyList()
        return (0 until rows.length()).mapNotNull { rows.optJSONObject(it)?.let { obj -> JSONObject(obj.toString()) } }
    }
    fun upsert(task: JSONObject) {
        require(task.optString("id").isNotBlank() && task.optString("title").isNotBlank())
        val rows = tasks().toMutableList()
        val index = rows.indexOfFirst { it.optString("id") == task.optString("id") }
        if (index < 0) rows.add(task) else rows[index] = task
        change { it.put("todos", JSONArray(rows)) }
    }
    /** Lernplan: alle Schritte auf einmal, ein Abgleich-Zeitstempel. */
    fun addTasks(added: List<JSONObject>) {
        if (added.isEmpty()) return
        change { it.put("todos", JSONArray(tasks() + added)) }
    }
    fun deleteStudyPlan(examId: Long) = change { it.put("todos", JSONArray(tasks().filterNot { t -> t.has("examId") && t.optLong("examId") == examId })) }
    fun delete(id: String): JSONObject? {
        val rows = tasks(); val removed = rows.firstOrNull { it.optString("id") == id } ?: return null
        change { it.put("todos", JSONArray(rows.filterNot { row -> row.optString("id") == id })) }; return removed
    }
    fun toggle(id: String) {
        val task = tasks().firstOrNull { it.optString("id") == id } ?: return
        val done = !task.optBoolean("done")
        task.put("done", done)
        if (done) task.put("doneAt", LocalDateTime.now().toString()) else task.remove("doneAt")
        upsert(task)
    }
    fun toggleChecklist(id: String, index: Int) {
        val task = tasks().firstOrNull { it.optString("id") == id } ?: return
        val list = task.optJSONArray("checklist") ?: return
        val item = list.optJSONObject(index) ?: return
        item.put("done", !item.optBoolean("done"))
        val all = list.length() > 0 && (0 until list.length()).all { list.optJSONObject(it)?.optBoolean("done") == true }
        task.put("done", all)
        if (all) task.put("doneAt", task.optString("doneAt").ifBlank { LocalDateTime.now().toString() }) else task.remove("doneAt")
        upsert(task)
    }
    fun note(subject: String): String = data.optJSONObject("notes")?.optString("S:${subject.trim().uppercase()}").orEmpty()
    fun setNote(subject: String, text: String) {
        val subjectKey = subject.trim().uppercase(); require(subjectKey.isNotEmpty())
        setNoteKey("S:$subjectKey", text)
    }
    /** Wie PlannerStore.setHomeworkDone: Menge von WebUntis-IDs, als Zahlen gespeichert wie in Flutter. */
    fun setHomeworkDone(id: Long, done: Boolean) = change { planner ->
        val ids = NativeHomework.doneIds(planner).let { if (done) it + id else it - id }.sorted()
        planner.put("homeworkDone", JSONArray(ids))
    }
    fun homeworkDone(): Set<Long> = NativeHomework.doneIds(data)
    /** Alle privaten Notizen (Schlüssel wie NativeNotes), nach Schlüssel sortiert. */
    fun notes(): Map<String, String> = data.optJSONObject("notes")?.let { n -> n.keys().asSequence().associateWith { n.optString(it) } }.orEmpty().toSortedMap()
    fun noteFor(key: String): String = data.optJSONObject("notes")?.optString(key).orEmpty()
    /** Wie PlannerStore.setNote in Flutter: getrimmt, leer löscht. */
    fun setNoteKey(key: String, text: String) {
        require(NativeNotes.isNote(key))
        change { planner ->
            val notes = planner.optJSONObject("notes") ?: JSONObject()
            if (text.isBlank()) notes.remove(key) else notes.put(key, text.trim())
            planner.put("notes", notes)
        }
    }
    companion object {
        /** Wie PlannerLogic.sortTodos: offene zuerst (nach Fälligkeit, ohne Datum zuletzt, dann Anlage), erledigte zuletzt nach Erledigung absteigend. */
        fun sortTasks(tasks: List<JSONObject>): List<JSONObject> = tasks.sortedWith { a, b ->
            val ad = a.optString("due").ifBlank { null }; val bd = b.optString("due").ifBlank { null }
            when {
                a.optBoolean("done") != b.optBoolean("done") -> if (a.optBoolean("done")) 1 else -1
                a.optBoolean("done") -> b.optString("doneAt").ifBlank { b.optString("createdAt") }.compareTo(a.optString("doneAt").ifBlank { a.optString("createdAt") })
                ad != null && bd != null && ad != bd -> ad.compareTo(bd)
                ad != null && bd == null -> -1
                ad == null && bd != null -> 1
                else -> a.optString("createdAt").compareTo(b.optString("createdAt"))
            }
        }
        fun newTask(): JSONObject = JSONObject().put("id", UUID.randomUUID().toString()).put("createdAt", LocalDateTime.now().toString()).put("done", false)
    }
}
