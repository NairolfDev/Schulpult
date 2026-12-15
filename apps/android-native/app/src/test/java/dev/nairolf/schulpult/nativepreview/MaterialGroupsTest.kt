package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test

class MaterialGroupsTest {
    private val names = mapOf("SYP" to "Systemplanung", "E" to "Englisch")

    @Test fun codesAndLongNamesFindTheSubject() {
        assertEquals("SYP", MaterialGroups.subjectCode("SJ 26/27 5X SYP-Theorie", names))
        assertEquals("E", MaterialGroups.subjectCode("SJ 26/27 5X Englisch - Meyer", names))
        assertEquals("SYP", MaterialGroups.subjectCode("Unterlagenkurs SYP 1", names))
        assertNull(MaterialGroups.subjectCode("Digitaler Schulhof", names))
        assertNull(MaterialGroups.subjectCode("SJ 26/27 5X SYP", emptyMap()))
    }

    @Test fun coursesOfOneSubjectShareAGroup() {
        val item = listOf(EduvidualItem(1, "Skript"))
        val groups = MaterialGroups.group(listOf(
            SchoolEntry("SJ 26/27 5X SYP-Theorie", id = 1) to item,
            SchoolEntry("SJ 26/27 5X SYP-Praxis", id = 2) to item,
            SchoolEntry("Digitaler Schulhof", id = 3) to item,
            SchoolEntry("SJ 26/27 5X Englisch", id = 4) to emptyList(),
        ), names)
        assertEquals(listOf("Digitaler Schulhof", "Systemplanung"), groups.map { it.label })
        assertEquals(2, groups[1].courses.size)
    }
}
