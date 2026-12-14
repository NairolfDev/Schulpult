package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.time.LocalDateTime

/** Sicherung im Format von BackupCodec in Flutter (units-backup, Version 2): Notenbuch, Planer und Notizen als eine JSON-Datei. */
internal object NativeBackup {
    const val FORMAT = "units-backup"
    const val VERSION = 2
    class Contents(val gradeBook: JSONObject?, val planner: JSONObject?) {
        val itemCount: Int get() = (gradeBook?.optJSONArray("entries")?.length() ?: 0) + (planner?.optJSONArray("todos")?.length() ?: 0) + (planner?.optJSONObject("notes")?.length() ?: 0)
    }

    private fun array(a: JSONArray?) = (0 until (a?.length() ?: 0)).map { a!!.get(it) }
    private fun objects(a: JSONArray?) = array(a).filterIsInstance<JSONObject>()
    private fun copy(o: JSONObject) = JSONObject(o.toString())

    /** Dieselben Felder wie GradeBook.toJson / PlannerData.toJson; interne Zeitstempel des Geräteabgleichs bleiben draußen. */
    fun encode(book: NativeGradeBookStore, planner: NativePlannerStore, now: LocalDateTime? = null): String {
        val snapshot = book.snapshot()
        val weights = JSONObject().also { w -> gradeCategories.forEachIndexed { i, c -> w.put(c, book.weights()[i]) } }
        fun subjectMap(name: String) = snapshot.optJSONObject(name) ?: JSONObject()
        val gradeBook = JSONObject().put("entries", JSONArray(book.entries()))
            .put("gradeKey", JSONArray(book.cutoffs())).put("defaultWeights", weights)
            .put("subjectWeights", subjectMap("subjectWeights")).put("subjectGradeKeys", subjectMap("subjectGradeKeys"))
            .put("dismissedExamIds", snapshot.optJSONArray("dismissedExamIds") ?: JSONArray()).put("targetGrades", subjectMap("targetGrades"))
        val plannerSnapshot = planner.snapshot()
        val plannerOut = JSONObject().put("todos", JSONArray(planner.tasks())).put("notes", plannerSnapshot.optJSONObject("notes") ?: JSONObject())
            .put("homeworkDone", plannerSnapshot.optJSONArray("homeworkDone") ?: JSONArray())
        val root = JSONObject().put("format", FORMAT).put("version", VERSION)
        if (now != null) root.put("exportedAt", now.toString())
        return root.put("gradeBook", gradeBook).put("planner", plannerOut).toString(2)
    }

    /** Wirft IllegalArgumentException bei allem, was keine Schulpult-Sicherung ist; liest auch den reinen Notenexport früherer Versionen. */
    fun decode(raw: String): Contents {
        val decoded = try { JSONTokener(raw.trim().removePrefix("﻿")).nextValue() } catch (e: Exception) { throw IllegalArgumentException("invalid JSON", e) }
        require(decoded is JSONObject) { "not an object" }
        val rawBook = decoded.optJSONObject("gradeBook") ?: decoded.takeIf { it.opt("entries") is JSONArray }
        val book = rawBook?.also { require(it.opt("entries") is JSONArray) { "no entries" } }?.let(::copy)
        val planner = decoded.optJSONObject("planner")?.let(::copy)
        require(book != null || planner != null) { "empty" }
        return Contents(book, planner)
    }

    /** Importierte Einträge gewinnen; Schlüssel und Gewichte des Imports ersetzen die aktuellen, fachbezogene Werte werden vereint. */
    fun mergeGrades(current: JSONObject, imported: JSONObject): JSONObject {
        val result = copy(current)
        val byId = linkedMapOf<String, JSONObject>()
        objects(current.optJSONArray("entries")).forEach { byId[it.optString("id")] = it }
        objects(imported.optJSONArray("entries")).filter { it.optString("id").isNotEmpty() }.forEach { byId[it.optString("id")] = copy(it) }
        result.put("entries", JSONArray(byId.values.toList()))
        listOf("gradeKey", "defaultWeights").forEach { if (imported.has(it)) result.put(it, imported.get(it)) }
        for (name in listOf("subjectWeights", "subjectGradeKeys", "targetGrades")) {
            val merged = copy(current.optJSONObject(name) ?: JSONObject())
            imported.optJSONObject(name)?.let { o -> o.keys().forEach { merged.put(it, o.get(it)) } }
            result.put(name, merged)
        }
        val dismissed = (array(current.optJSONArray("dismissedExamIds")) + array(imported.optJSONArray("dismissedExamIds"))).mapNotNull { (it as? Number)?.toLong() }.distinct()
        result.put("dismissedExamIds", JSONArray(dismissed))
        return result
    }

    fun mergePlanner(current: JSONObject, imported: JSONObject): JSONObject {
        val result = copy(current)
        val todos = linkedMapOf<String, JSONObject>()
        objects(current.optJSONArray("todos")).forEach { todos[it.optString("id")] = it }
        objects(imported.optJSONArray("todos")).filter { it.optString("id").isNotEmpty() }.forEach { todos[it.optString("id")] = copy(it) }
        result.put("todos", JSONArray(todos.values.toList()))
        val notes = copy(current.optJSONObject("notes") ?: JSONObject())
        // Wie PlannerData.fromJson: leere Notizen werden nicht übernommen.
        imported.optJSONObject("notes")?.let { n -> n.keys().forEach { k -> if (n.optString(k).isNotBlank()) notes.put(k, n.optString(k)) } }
        result.put("notes", notes)
        val done = (array(current.optJSONArray("homeworkDone")) + array(imported.optJSONArray("homeworkDone"))).filterIsInstance<Number>().map { it.toLong() }.distinct().sorted()
        result.put("homeworkDone", JSONArray(done))
        return result
    }

    /** Spielt eine Sicherung in beide Speicher ein; über die Speicher-Änderung entstehen Zeitstempel für den Geräteabgleich. */
    fun apply(contents: Contents, book: NativeGradeBookStore, planner: NativePlannerStore) {
        contents.gradeBook?.let { book.importFrom(mergeGrades(book.snapshot(), it)) }
        contents.planner?.let { planner.importFrom(mergePlanner(planner.snapshot(), it)) }
    }
}
