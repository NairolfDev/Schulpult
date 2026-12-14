package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NativeSearchTest {
    private val lesson = Lesson(1, 20261130, 800, 850, "AM", "2.14", "Mayer", "Angewandte Mathematik", "regular")
    private val sources = NativeSearch.Sources(
        todos = listOf(NativeSearch.Todo("t1", "Mathe lernen", "AM", "", false), NativeSearch.Todo("t2", "Mathe Hefte", "", "", true)),
        lessons = listOf(lesson), courses = listOf(SchoolEntry("SJ 26/27 AM", "Kurs", 5)),
        notes = mapOf("L:20261130:AM:800" to "Integrale wiederholen", "S:AM" to "Formelheft mitnehmen"),
        grades = listOf(JSONObject("""{"id":"g1","subject":"AM","title":"Integral-Test","category":"test"}""")),
        shortcuts = listOf(NativeSearch.Shortcut("Noten", "grades", "notenverlauf")),
    )

    @Test fun normalizesAndRanks() {
        assertEquals("grosse ubung cafe", NativeSearch.normalize("Größe Übung Café"))
        assertTrue(NativeSearch.score("am", listOf("AM")) > NativeSearch.score("am", listOf("AMx")))
        assertTrue(NativeSearch.score("mat", listOf("Mathe")) > NativeSearch.score("mat", listOf("Ang. Mathe")))
        assertTrue(NativeSearch.score("mathe hefte", listOf("Mathe-Hefte kaufen")) > 0)
        assertEquals(0, NativeSearch.score("mathe deutsch", listOf("Mathe-Hefte kaufen")))
        assertTrue(NativeSearch.score("mayer", listOf("Mayer", "")) > NativeSearch.score("mayer", listOf("", "Mayer")))
    }

    @Test fun findsEverySourceWithTarget() {
        val note = NativeSearch.search("integrale", sources).single { it.kind == NativeSearch.Kind.NOTE }
        assertEquals("timetable", note.target); assertEquals(20261130, note.date)
        assertEquals("planner", NativeSearch.search("formelheft", sources).single().target)
        assertEquals(NativeSearch.Kind.TEACHER, NativeSearch.search("mayer", sources).single().kind)
        assertEquals(NativeSearch.Kind.ROOM, NativeSearch.search("2.14", sources).single().kind)
        assertEquals(NativeSearch.Kind.GRADE, NativeSearch.search("integral-test", sources).first().kind)
        assertEquals("grades", NativeSearch.search("notenverlauf", sources).single().target)
        assertEquals("courses", NativeSearch.search("sj 26", sources).single().target)
        assertTrue(NativeSearch.search("   ", sources).isEmpty())
    }

    @Test fun prefersOpenTasksAndCapsGroups() {
        val todos = NativeSearch.search("mathe", sources).filter { it.kind == NativeSearch.Kind.TODO }
        assertEquals("t1", todos.first().id)
        assertEquals("Angewandte Mathematik (AM)", todos.first().subtitle)
        val many = NativeSearch.Sources(lessons = (0 until 20).map { lesson.copy(teacher = "Muster $it") })
        assertEquals(6, NativeSearch.search("muster", many).size)
    }

    @Test fun noteKeysMatchFlutter() {
        assertEquals("L:20261130:AM:800", NativeNotes.lesson(lesson))
        assertEquals("S:POS", NativeNotes.subject(" pos "))
        assertEquals(Triple(20261201, "POS", 955), NativeNotes.parseLesson("L:20261201:POS:955"))
        assertNull(NativeNotes.parseLesson("S:POS")); assertNull(NativeNotes.parseLesson("L:x:A:1"))
        assertFalse(NativeNotes.isNote("S:"))
    }
}
