package dev.nairolf.schulpult.nativepreview

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.util.UUID

internal val gradeCategories = listOf("schoolwork", "test", "oral", "participation", "homework", "project", "other")
internal val gradeDefaults = listOf(50.0, 20.0, 10.0, 10.0, 5.0, 5.0, 5.0)
internal val gradeCutoffs = listOf(87.5, 75.0, 62.5, 50.0)

internal object NativeGradeMath {
    fun grade(percent: Double, cutoffs: List<Double>) = (cutoffs.indexOfFirst { percent >= it }.let { if (it < 0) 5 else it + 1 }).toDouble()
    fun average(entries: List<JSONObject>, subject: String, weights: List<Double>, cutoffs: List<Double>, extra: Pair<String, Double>? = null): Double? {
        val grouped = mutableMapOf<String, MutableList<Double>>()
        entries.filter { it.optString("subject") == subject && it.optString("status") != "skipped" }.forEach { e ->
            val value = number(e, "actualGrade") ?: number(e, "actualPercent")?.let { grade(it, cutoffs) }
            if (value != null) grouped.getOrPut(e.optString("category")) { mutableListOf() }.add(value)
        }
        extra?.let { grouped.getOrPut(it.first) { mutableListOf() }.add(it.second) }
        if (grouped.isEmpty()) return null
        val means = grouped.mapValues { it.value.average() }
        val total = means.keys.sumOf { weights.getOrElse(gradeCategories.indexOf(it)) { gradeDefaults.last() } }
        return if (total > 0) means.entries.sumOf { (category, mean) -> mean * weights.getOrElse(gradeCategories.indexOf(category)) { gradeDefaults.last() } } / total else means.values.average()
    }
    fun required(entries: List<JSONObject>, subject: String, weights: List<Double>, cutoffs: List<Double>, target: Int, category: String): Pair<Double?, Double?> {
        fun at(n: Double) = average(entries, subject, weights, cutoffs, category to n) ?: n
        val limit = target + 0.5 - 1e-9
        val a = at(1.0); val b = at(5.0)
        if (b < limit) return 5.0 to 0.0
        if (a >= limit) return null to null
        val result = (1 + (limit - a) / ((b - a) / 4)).coerceIn(1.0, 5.0)
        val whole = result.toInt().coerceIn(1, 5)
        return result to if (whole == 5) 0.0 else cutoffs[whole - 1]
    }
    fun number(obj: JSONObject, key: String): Double? = if (!obj.has(key) || obj.isNull(key)) null else obj.optString(key).replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() }
}

internal class NativeGradeBookStore(private val storage: Storage, credentials: Credentials) {
    interface Storage { fun read(key: String): String?; fun write(key: String, value: String) }
    constructor(context: Context, credentials: Credentials) : this(object : Storage {
        val prefs = context.applicationContext.getSharedPreferences("native_gradebook", Context.MODE_PRIVATE)
        override fun read(key: String) = prefs.getString(key, null)
        override fun write(key: String, value: String) {
            check(prefs.edit().putString(key, value).commit())
        }
    }, credentials)
    private val key = listOf(credentials.server.trim().lowercase().removeSuffix("/"), credentials.school.trim(), credentials.username.trim()).joinToString("") { "${it.length}:$it" }.let { input -> MessageDigest.getInstance("SHA-256").digest(input.toByteArray()).joinToString("") { "%02x".format(it) } }
    private var data = try { storage.read(key)?.let(::JSONObject) ?: JSONObject() } catch (_: Exception) { JSONObject() }
    fun snapshot() = JSONObject(data.toString())
    fun applySynced(next: JSONObject, persist: Boolean = true) {
        if (next.toString() != data.toString()) {
            if (persist) storage.write(key, next.toString())
            data = next
        }
    }
    private fun change(update: (JSONObject) -> Unit) {
        val next = JSONObject(data.toString())
        update(next)
        NativeProfileSync.stamp(data, next, isBook = true)
        applySynced(next)
    }
    /** Sicherungsimport: übernimmt die Felder und stempelt Unterschiede für den Abgleich. */
    fun importFrom(next: JSONObject) = change { book -> next.keys().forEach { if (it != "_nativeEditedAt") book.put(it, next.get(it)) } }
    fun entries(): List<JSONObject> = (data.optJSONArray("entries") ?: JSONArray()).let { a -> (0 until a.length()).mapNotNull { a.optJSONObject(it)?.let { row -> JSONObject(row.toString()) } } }
    fun upsert(entry: JSONObject) = change {
        val rows = entries().filterNot { it.optString("id") == entry.optString("id") } + entry
        it.put("entries", JSONArray(rows))
    }
    /** Mehrere Einträge in einer Änderung (Notenimport). */
    fun upsertAll(rows: List<JSONObject>) {
        if (rows.isEmpty()) return
        change { book ->
            val ids = rows.map { it.optString("id") }.toSet()
            book.put("entries", JSONArray(entries().filterNot { it.optString("id") in ids } + rows))
        }
    }
    /** Wie GradeEntry-Löschen in Flutter: eine aus einer Prüfung entstandene Zeile merkt sich die Prüfung, damit sie nicht wiederkommt. */
    fun delete(id: String) = change { book ->
        val removed = entries().firstOrNull { it.optString("id") == id }
        book.put("entries", JSONArray(entries().filterNot { it.optString("id") == id }))
        if (removed != null && removed.has("examId") && !removed.isNull("examId")) {
            val dismissed = book.optJSONArray("dismissedExamIds") ?: JSONArray()
            val ids = (0 until dismissed.length()).map { dismissed.optLong(it) }
            if (removed.optLong("examId") !in ids) book.put("dismissedExamIds", JSONArray(ids + removed.optLong("examId")))
        }
    }
    fun weights(subject: String? = null): List<Double> {
        val subjectWeights = subject?.let { data.optJSONObject("subjectWeights")?.optJSONObject(it) }
        val weights = subjectWeights ?: data.optJSONObject("defaultWeights") ?: JSONObject()
        return gradeCategories.mapIndexed { i, category -> NativeGradeMath.number(weights, category) ?: gradeDefaults[i] }
    }
    fun cutoffs(subject: String? = null): List<Double> {
        val subjectCutoffs = subject?.let { data.optJSONObject("subjectGradeKeys")?.optJSONArray(it) }
        val cutoffs = subjectCutoffs ?: data.optJSONArray("gradeKey")
        return if (cutoffs?.length() == 4) (0..3).map { cutoffs.optDouble(it, gradeCutoffs[it]) } else gradeCutoffs
    }
    fun configure(weights: List<Double>, cutoffs: List<Double>) = change { book ->
        val configured = JSONObject()
        gradeCategories.forEachIndexed { index, category -> configured.put(category, weights[index]) }
        book.put("defaultWeights", configured).put("gradeKey", JSONArray(cutoffs))
    }
    fun hasSubjectConfig(subject: String) = data.optJSONObject("subjectWeights")?.has(subject) == true || data.optJSONObject("subjectGradeKeys")?.has(subject) == true
    /** Fachbezogene Gewichte und Notenschlüssel wie GradeBook.subjectWeights/subjectGradeKeys. */
    fun configureSubject(subject: String, weights: List<Double>, cutoffs: List<Double>) = change { book ->
        val configured = JSONObject()
        gradeCategories.forEachIndexed { index, category -> configured.put(category, weights[index]) }
        book.put("subjectWeights", (book.optJSONObject("subjectWeights") ?: JSONObject()).put(subject, configured))
        book.put("subjectGradeKeys", (book.optJSONObject("subjectGradeKeys") ?: JSONObject()).put(subject, JSONArray(cutoffs)))
    }
    fun resetSubject(subject: String) = change { book ->
        book.optJSONObject("subjectWeights")?.remove(subject)
        book.optJSONObject("subjectGradeKeys")?.remove(subject)
    }
    fun target(subject: String) = data.optJSONObject("targetGrades")?.optInt(subject, 2) ?: 2
    fun setTarget(subject: String, value: Int) = change { book ->
        val targets = book.optJSONObject("targetGrades") ?: JSONObject()
        book.put("targetGrades", targets.put(subject, value))
    }
    companion object { fun newEntry() = JSONObject().put("id", UUID.randomUUID().toString()).put("date", java.time.LocalDate.now().toString()).put("category", "test").put("status", "done").put("source", "manual") }
}
