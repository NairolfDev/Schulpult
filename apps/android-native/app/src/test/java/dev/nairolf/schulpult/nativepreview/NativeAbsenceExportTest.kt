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

class NativeAbsenceDaysTest {
    private val mon = LocalDate.of(2026, 12, 14)
    private val holiday = LocalDate.of(2026, 12, 16)..LocalDate.of(2026, 12, 16)
    private val calendar = NativeAbsenceStats.Calendar(mon.minusMonths(3), mon.plusMonths(6), listOf(480 to 530, 540 to 590), listOf(holiday), false, false)
    // Montag 09:00 bis Donnerstag 09:50: Mo ab zweiter Stunde, Mi Ferien, Do bis zur ersten Stunde.
    private val multi = NativeAbsenceStats.Entry(mon, mon.plusDays(3), 540, 590, NativeAbsenceStats.Status.OPEN, "Krank", "", null)

    @Test fun multiDayEntryIsCountedPerSchoolDay() {
        assertEquals(listOf(mon, mon.plusDays(1), mon.plusDays(3)), NativeAbsenceStats.days(multi, calendar))
        assertEquals(1, NativeAbsenceStats.unitsOn(multi, mon, calendar))
        assertEquals(2, NativeAbsenceStats.unitsOn(multi, mon.plusDays(1), calendar))
        assertEquals(0, NativeAbsenceStats.unitsOn(multi, mon.plusDays(2), calendar))
        assertEquals(NativeAbsenceStats.units(multi, calendar), NativeAbsenceStats.days(multi, calendar).sumOf { NativeAbsenceStats.unitsOn(multi, it, calendar) })
    }

    @Test fun excuseListsOnlyPickedDays() {
        val all = NativeAbsenceExport.excuse(listOf(multi), calendar, "N", "5A", "S", "T", "", false)
        assertTrue(all.contains("14.12.2026") && all.contains("15.12.2026") && all.contains("17.12.2026") && all.contains("Summe"))
        assertFalse(all.contains("16.12.2026"))
        val one = NativeAbsenceExport.excuse(listOf(multi), calendar, "N", "5A", "S", "T", "", false, setOf(mon.plusDays(1)))
        assertTrue(one.contains("15.12.2026"))
        assertFalse(one.contains("14.12.2026") || one.contains("17.12.2026"))
    }

    @Test fun schoolDetailsComeFromAppDataAndOverridesWin() {
        val app = org.json.JSONObject("""{"user":{"person":{"displayName":"Max Muster"}},"tenant":{"displayName":"HTL Beispiel"}}""")
        val config = org.json.JSONObject("""{"data":{"elements":[{"displayname":"5AHIT","classteacher":{"forename":"Eva","longName":"Lehrer"},"classteacher2":"Z"}]}}""")
        val d = NativeProfileDetails.from(app, config)
        assertEquals(NativeProfileDetails.Details("Max Muster", "HTL Beispiel", "5AHIT", "Eva Lehrer, Z"), d)
        assertEquals("Maxi", NativeProfileDetails.effective(" Maxi ", d.studentName))
        assertEquals("S", NativeProfileDetails.effective("", "", "S"))
        assertEquals("" to "", NativeProfileDetails.pageConfig(org.json.JSONObject("""{"elements":[{"name":"a"},{"name":"b"}]}""")))
        assertEquals("", NativeProfileDetails.studentName(org.json.JSONObject("""{"user":{"name":"a@b.at"}}""")))
    }
}
