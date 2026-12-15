package dev.nairolf.schulpult.nativepreview

import dev.nairolf.schulpult.nativepreview.platform.WeeklyWidget
import java.time.LocalDate
import java.util.Locale
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WeeklyWidgetTest {
    @Test
    fun showsEarlierDaysAndCancelledLessonsOnlyWithinTheCurrentWeek() {
        val week = JSONObject("""{"week":"2026-12-07","days":[
            {"date":"2026-12-07","lessons":[{"s":"2026-12-07T08:00","sub":"Mathematik","st":"cancelled"}]},
            {"date":"2026-12-11","lessons":[{"s":"2026-12-11T09:00","sub":"Englisch","room":"12"}]}
        ]}""")
        val text = WeeklyWidget.formatWeek(week, LocalDate.parse("2026-12-11"), Locale.GERMANY, "Leer", "Entfall").orEmpty()
        assertTrue(text.contains("08:00 · Mathematik · Entfall"))
        assertTrue(text.contains("09:00 · Englisch · 12"))
        assertNull(WeeklyWidget.formatWeek(week, LocalDate.parse("2026-12-14"), Locale.GERMANY, "Leer", "Entfall"))
        assertEquals("Leer", WeeklyWidget.formatWeek(JSONObject("""{"week":"2026-12-07","days":[]}"""), LocalDate.parse("2026-12-11"), Locale.GERMANY, "Leer", "Entfall"))
    }
}
