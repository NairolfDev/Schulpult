package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class NativeAbsenceExportTest {
    private val date = LocalDate.of(2026, 12, 14)
    private val calendar = NativeAbsenceStats.Calendar(date, date.plusMonths(6), listOf(480 to 530), emptyList(), false, false)
    private val entry = NativeAbsenceStats.Entry(date, date, 480, 530, NativeAbsenceStats.Status.OPEN, "Krank; \"A\"", "Zeile\n2", null)

    @Test fun csvEscapesFields() {
        val csv = NativeAbsenceExport.csv(listOf(entry), calendar)
        assertTrue(csv.startsWith("\uFEFF"))
        assertTrue(csv.contains("\"Krank; \"\"A\"\"\""))
        assertTrue(csv.contains("\"Zeile\n2\""))
        assertTrue(csv.contains("\"Offen\""))
    }

    @Test fun excuseEscapesInputAndSupportsBlank() {
        val html = NativeAbsenceExport.excuse(listOf(entry), calendar, "<Student>", "", "", "", "", false)
        assertTrue(html.contains("&lt;Student&gt;"))
        assertTrue(html.contains("14.12.2026"))
        assertTrue(html.contains("Krank; &quot;A&quot;"))
        val blank = NativeAbsenceExport.excuse(emptyList(), calendar, "", "", "", "", "", true)
        assertTrue(blank.contains("eigenberechtigt"))
        assertFalse(blank.contains("14.12.2026"))
    }
}
