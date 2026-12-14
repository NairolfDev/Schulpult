package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.security.MessageDigest
import java.util.Locale

/** Pure conversion and merge for Flutter's per-profile Firestore document. */
internal object NativeProfileSync {
    data class Entry(val timestamp: Long, val value: String?)
    fun profileId(server: String, school: String, user: String): String {
        fun norm(s: String) = s.trim().lowercase(Locale.ROOT)
        val host = norm(server).removePrefix("https://").removePrefix("http://").substringBefore('/')
        val input = "$host|${norm(school)}|${norm(user)}"
        return "p_" + MessageDigest.getInstance("SHA-1").digest(input.toByteArray(Charsets.UTF_8)).take(10).joinToString("") { "%02x".format(it.toInt() and 255) }
    }
    fun isField(key: String): Boolean {
        if (key == "gk:gradeKey" || key == "gk:defaultWeights") return true
        if (listOf("g:", "gw:", "gg:", "gt:", "t:", "n:").any { key.startsWith(it) && key.length > it.length }) return true
        return listOf("gd:", "h:").any { key.startsWith(it) && key.substring(it.length).let { s -> s.isNotEmpty() && s.all { c -> c in '0'..'9' } } }
    }
    class State private constructor(private var observed: Map<String, String>?, private var shadow: Map<String, Entry>, private var pending: Map<String, Entry>) {
        constructor() : this(null, emptyMap(), emptyMap())
        fun prepare(local: Map<String, String>, editedAt: Map<String, Long>): Map<String, Entry> {
            val changes = pending.toMutableMap()
            val previous = observed
            for (key in local.keys + previous?.keys.orEmpty() + editedAt.keys) {
                if (!isField(key)) continue
                val value = local[key]
                val edit = editedAt[key]
                if (previous != null && (previous[key] == value || edit == null)) continue
                if (previous == null && value == null && edit == null) continue
                val imported = key.startsWith("g:") && value != null &&
                    JSONObject(value).optString("source", "manual") != "manual"
                changes[key] = Entry(if (key !in shadow && imported) 0 else edit ?: 0, value)
            }
            pending = changes
            observed = local.toMap()
            return shadow + pending
        }
        fun finish(
            merged: Map<String, Entry>,
            current: Map<String, String>,
            sentStamps: Map<String, Long>,
            currentStamps: Map<String, Long>,
        ): Map<String, String> {
            shadow = merged.toMap()
            pending = currentStamps.filter { (key, stamp) -> stamp != sentStamps[key] }
                .mapValues { (key, stamp) -> Entry(stamp, current[key]) }
            return (shadow + pending).filter { isField(it.key) && it.value.value != null }
                .mapValues { it.value.value!! }.also { observed = it }
        }

        fun observe(values: Map<String, String>) { observed = values.toMap() }
        fun encode(): JSONObject = JSONObject().put("observed", observed?.let { JSONObject(it) } ?: JSONObject.NULL).put("shadow", entriesJson(shadow)).put("pending", entriesJson(pending))
        companion object {
            fun decode(json: JSONObject): State = State(json.optJSONObject("observed")?.let { obj -> obj.keys().asSequence().associateWith { obj.getString(it) } }, parseEntries(json.optJSONObject("shadow") ?: JSONObject()), parseEntries(json.optJSONObject("pending") ?: JSONObject()))
        }
    }
    private fun entriesJson(entries: Map<String, Entry>): JSONObject = JSONObject().also { out -> entries.forEach { (k, e) -> out.put(k, JSONObject().put("timestamp", e.timestamp).put("value", e.value ?: JSONObject.NULL)) } }
    private fun parseEntries(obj: JSONObject): Map<String, Entry> = obj.keys().asSequence().associateWith { key -> obj.getJSONObject(key).let { Entry(it.getLong("timestamp"), if (it.isNull("value")) null else it.getString("value")) } }
    fun merge(local: Map<String, Entry>, remote: Map<String, Entry>): Map<String, Entry> = remote.toMutableMap().also { out -> local.forEach { (k, v) -> if (remote[k]?.timestamp?.let { it >= v.timestamp } != true) out[k] = v } }
    fun stamps(data: JSONObject): Map<String, Long> =
        data.optJSONObject("_nativeEditedAt")?.let { times ->
            times.keys().asSequence().associateWith { times.getLong(it) }
        }.orEmpty()

    fun stamp(before: JSONObject, after: JSONObject, isBook: Boolean) {
        val empty = JSONObject()
        val beforeValues = if (isBook) values(before, empty) else values(empty, before)
        val afterValues = if (isBook) values(after, empty) else values(empty, after)
        val keys = (beforeValues.keys + afterValues.keys).filter { beforeValues[it] != afterValues[it] }
        if (keys.isEmpty()) return
        val times = after.optJSONObject("_nativeEditedAt") ?: JSONObject()
        val now = System.currentTimeMillis()
        keys.forEach { times.put(it, maxOf(now, times.optLong(it, 0) + 1)) }
        after.put("_nativeEditedAt", times)
    }

    fun read(document: JSONObject, accept: (String) -> Boolean = ::isField): Map<String, Entry> {
        val fields = document.optJSONObject("fields") ?: return emptyMap()
        return fields.keys().asSequence().filter(accept).mapNotNull { key ->
            val f = fields.optJSONObject(key)?.optJSONObject("mapValue")?.optJSONObject("fields") ?: return@mapNotNull null
            val raw = f.optJSONObject("t")?.opt("integerValue") as? String ?: return@mapNotNull null
            val time = raw.toLongOrNull()?.takeIf { it in -9007199254740991L..9007199254740991L } ?: return@mapNotNull null
            val v = f.optJSONObject("v") ?: return@mapNotNull null
            val value = when { v.opt("stringValue") is String -> v.getString("stringValue"); v.has("nullValue") && v.isNull("nullValue") -> null; else -> return@mapNotNull null }
            key to Entry(time, value)
        }.toMap()
    }
    fun commit(name: String, document: JSONObject, merged: Map<String, Entry>, remote: Map<String, Entry>, accept: (String) -> Boolean = ::isField): JSONObject? {
        val changed = merged.filter { accept(it.key) && remote[it.key] != it.value }.toSortedMap()
        if (changed.isEmpty()) return null
        val fields = JSONObject(); val paths = JSONArray()
        changed.forEach { (key, entry) ->
            val v = if (entry.value == null) JSONObject().put("nullValue", JSONObject.NULL) else JSONObject().put("stringValue", entry.value)
            fields.put(key, JSONObject().put("mapValue", JSONObject().put("fields", JSONObject().put("t", JSONObject().put("integerValue", entry.timestamp.toString())).put("v", v))))
            paths.put("`" + key.replace("\\", "\\\\").replace("`", "\\`") + "`")
        }
        val condition = if (document.opt("updateTime") is String) JSONObject().put("updateTime", document.getString("updateTime")) else JSONObject().put("exists", false)
        return JSONObject().put("writes", JSONArray().put(JSONObject().put("update", JSONObject().put("name", name).put("fields", fields)).put("updateMask", JSONObject().put("fieldPaths", paths)).put("currentDocument", condition)))
    }
    private fun json(v: Any): String = when (v) { is String -> JSONObject.quote(v); else -> v.toString() }
    fun values(book: JSONObject, planner: JSONObject): Map<String, String> {
        val out = mutableMapOf<String, String>()
        fun rows(obj: JSONObject, name: String, prefix: String) { val a = obj.optJSONArray(name) ?: return; for (i in 0 until a.length()) { val row = a.getJSONObject(i); val id = row.getString("id"); require(id.isNotEmpty()); out[prefix + id] = row.toString() } }
        fun map(obj: JSONObject, name: String, prefix: String) { val m = obj.optJSONObject(name) ?: return; m.keys().forEach { out[prefix + it] = json(m.get(it)) } }
        fun ids(obj: JSONObject, name: String, prefix: String) { val a = obj.optJSONArray(name) ?: return; for (i in 0 until a.length()) { val id = a.get(i).toString(); require(id.isNotEmpty() && id.all { it in '0'..'9' }); out[prefix + id] = "true" } }
        rows(book, "entries", "g:"); listOf("gradeKey", "defaultWeights").forEach { if (book.has(it)) out["gk:$it"] = json(book.get(it)) }
        map(book, "subjectWeights", "gw:"); map(book, "subjectGradeKeys", "gg:"); map(book, "targetGrades", "gt:"); ids(book, "dismissedExamIds", "gd:")
        rows(planner, "todos", "t:"); map(planner, "notes", "n:"); ids(planner, "homeworkDone", "h:")
        return out
    }
    /** Preserves unknown top-level properties and item properties, and rejects malformed known values. */
    fun apply(values: Map<String, String>, currentBook: JSONObject, currentPlanner: JSONObject): Pair<JSONObject, JSONObject> {
        val book = JSONObject(currentBook.toString()); val planner = JSONObject(currentPlanner.toString())
        val entries = JSONArray(); val todos = JSONArray(); val weights = JSONObject(); val keys = JSONObject(); val targets = JSONObject(); val dismissed = JSONArray(); val notes = JSONObject(); val done = JSONArray()
        values.toSortedMap().forEach { (key, raw) ->
            if (!isField(key)) return@forEach
            val v = JSONTokener(raw).nextValue()
            when {
                key.startsWith("g:") -> { require(v is JSONObject); entries.put(v.put("id", key.substring(2))) }
                key == "gk:gradeKey" -> { require(v is JSONArray); book.put("gradeKey", v) }
                key == "gk:defaultWeights" -> { require(v is JSONObject); book.put("defaultWeights", v) }
                key.startsWith("gw:") -> { require(v is JSONObject); weights.put(key.substring(3), v) }
                key.startsWith("gg:") -> { require(v is JSONArray); keys.put(key.substring(3), v) }
                key.startsWith("gt:") -> { require(v is Number && v.toDouble() == v.toLong().toDouble()); targets.put(key.substring(3), v) }
                key.startsWith("gd:") -> dismissed.put(key.substring(3).toLong())
                key.startsWith("t:") -> { require(v is JSONObject); todos.put(v.put("id", key.substring(2))) }
                key.startsWith("n:") -> { require(v is String); notes.put(key.substring(2), v) }
                key.startsWith("h:") -> done.put(key.substring(2).toLong())
            }
        }
        book.put("entries", entries).put("subjectWeights", weights).put("subjectGradeKeys", keys).put("targetGrades", targets).put("dismissedExamIds", dismissed)
        planner.put("todos", todos).put("notes", notes).put("homeworkDone", done)
        return book to planner
    }
}
