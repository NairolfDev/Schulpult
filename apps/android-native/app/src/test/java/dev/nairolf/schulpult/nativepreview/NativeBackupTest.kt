package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDateTime

class NativeBackupTest {
    private class MemoryBook : NativeGradeBookStore.Storage { val m = mutableMapOf<String, String>(); override fun read(key: String) = m[key]; override fun write(key: String, value: String) { m[key] = value } }
    private class MemoryPlanner : NativePlannerStore.Storage { val m = mutableMapOf<String, String>(); override fun read(key: String) = m[key]; override fun write(key: String, value: String) { m[key] = value } }
    private val credentials = Credentials("s.example", "school", "u", "p")
    private fun stores() = NativeGradeBookStore(MemoryBook(), credentials) to NativePlannerStore(MemoryPlanner(), credentials)

    @Test fun exportHasFlutterShapeAndRoundTrips() {
        val (book, planner) = stores()
        book.upsert(JSONObject("""{"id":"g1","subject":"M","category":"test","actualGrade":2,"date":"2026-12-01","status":"done"}"""))
        book.setTarget("M", 1)
        planner.upsert(JSONObject("""{"id":"t1","title":"Eins","done":false,"createdAt":"2026-12-01T10:00:00"}"""))
        planner.setNote("M", "Hallo")
        val json = JSONObject(NativeBackup.encode(book, planner, LocalDateTime.of(2026, 12, 15, 8, 0)))
        assertEquals("units-backup", json.getString("format")); assertEquals(2, json.getInt("version")); assertEquals("2026-12-15T08:00", json.getString("exportedAt"))
        val gb = json.getJSONObject("gradeBook")
        assertEquals(4, gb.getJSONArray("gradeKey").length()); assertEquals(7, gb.getJSONObject("defaultWeights").length())
        assertEquals(1, gb.getJSONObject("targetGrades").getInt("M"))
        assertFalse(json.toString().contains("_nativeEditedAt"))
        val (book2, planner2) = stores()
        NativeBackup.apply(NativeBackup.decode(json.toString()), book2, planner2)
        assertEquals(listOf("g1"), book2.entries().map { it.getString("id") })
        assertEquals("Hallo", planner2.note("M")); assertEquals(listOf("t1"), planner2.tasks().map { it.getString("id") })
        assertEquals(3, NativeBackup.decode(json.toString()).itemCount)
    }

    @Test fun decodeAcceptsLegacyGradesAndRejectsGarbage() {
        assertNotNull(NativeBackup.decode("﻿" + """{"entries":[{"id":"a"}]}""").gradeBook)
        listOf("", "x", "[]", """{"format":"other"}""", """{"gradeBook":{"foo":1}}""").forEach { raw ->
            assertThrows(IllegalArgumentException::class.java) { NativeBackup.decode(raw) }
        }
    }

    @Test fun mergeKeepsCurrentAndImportedWins() {
        val current = JSONObject("""{"entries":[{"id":"a","title":"alt"},{"id":"b"}],"subjectWeights":{"M":{"test":1}},"dismissedExamIds":[1]}""")
        val imported = JSONObject("""{"entries":[{"id":"a","title":"neu"},{"id":"c"}],"gradeKey":[90,80,70,60],"subjectWeights":{"E":{"test":2}},"dismissedExamIds":[1,2]}""")
        val merged = NativeBackup.mergeGrades(current, imported)
        assertEquals(listOf("a", "b", "c"), (0 until 3).map { merged.getJSONArray("entries").getJSONObject(it).getString("id") })
        assertEquals("neu", merged.getJSONArray("entries").getJSONObject(0).getString("title"))
        assertEquals(setOf("M", "E"), merged.getJSONObject("subjectWeights").keys().asSequence().toSet())
        assertEquals(90.0, merged.getJSONArray("gradeKey").getDouble(0), 0.0)
        assertEquals(listOf(1L, 2L), (0 until 2).map { merged.getJSONArray("dismissedExamIds").getLong(it) })
        val planner = NativeBackup.mergePlanner(JSONObject("""{"todos":[{"id":"x","title":"a"}],"notes":{"S:M":"alt"},"homeworkDone":[3]}"""),
            JSONObject("""{"todos":[{"id":"x","title":"b"},{"id":"y"}],"notes":{"S:M":"neu","S:E":" "},"homeworkDone":[3,4]}"""))
        assertEquals("b", planner.getJSONArray("todos").getJSONObject(0).getString("title")); assertEquals(2, planner.getJSONArray("todos").length())
        assertEquals("neu", planner.getJSONObject("notes").getString("S:M")); assertFalse(planner.getJSONObject("notes").has("S:E"))
        assertEquals(JSONArray("[3,4]").toString(), planner.getJSONArray("homeworkDone").toString())
    }
}
