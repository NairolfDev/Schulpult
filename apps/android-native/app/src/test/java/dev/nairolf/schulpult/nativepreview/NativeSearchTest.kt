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

    @Test fun freeRoomsHandlesOccupiedCancelledAndMissingRooms() {
        val r1 = SchoolEntity(1, "1.01", "Room 1.01", 4)
        val r2 = SchoolEntity(2, "1.02", "Room 1.02", 4)
        val r3 = SchoolEntity(3, "1.03", "Room 1.03", 4)
        val r4 = SchoolEntity(4, "1.04", "Room 1.04", 4)
        val r5 = SchoolEntity(5, "1.05", "Room 1.05", 4)
        val date = java.time.LocalDate.of(2026, 11, 30)
        val map = mapOf(
            1 to listOf(Lesson(10, 20261130, 800, 850, "M", "1.01", "T", "Math", "normal")),
            2 to listOf(Lesson(11, 20261130, 800, 850, "D", "1.02", "T", "German", "cancelled")),
            3 to listOf(Lesson(12, 20261130, 850, 940, "E", "1.03", "T", "English", "normal")), // adjacent boundary
            5 to listOf(Lesson(13, 20261201, 800, 850, "G", "1.05", "T", "History", "normal")), // different date
        )
        val free = NativeSearch.freeRooms(listOf(r1, r2, r3, r4, r5), map, date, 800, 850)
        assertEquals(listOf("1.02", "1.03", "1.05"), free.map { it.name })

        // Weekend date skips Saturday and Sunday
        val saturday = java.time.LocalDate.of(2026, 12, 5)
        val dates = NativeSearch.freeRoomDates(saturday, 3)
        assertEquals(listOf(
            java.time.LocalDate.of(2026, 12, 7),
            java.time.LocalDate.of(2026, 12, 8),
            java.time.LocalDate.of(2026, 12, 9),
        ), dates)
    }
}
