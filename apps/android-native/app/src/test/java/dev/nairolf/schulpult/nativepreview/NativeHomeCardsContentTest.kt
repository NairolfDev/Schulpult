package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime

class NativeHomeCardsContentTest {
    private val now = LocalDateTime.of(2026, 12, 15, 10, 0)
    private val holidays = JSONArray("""[{"longName":"Weihnachtsferien","startDate":20261224,"endDate":20270106},{"name":"Sommer","startDate":20270703,"endDate":20270904}]""")

    @Test fun holidayCardCountsSchoolDaysAndShowsRunningHoliday() {
        // Di 15.12. bis Do 24.12.: 15.–18. und 21.–23. = 7 Schultage
        assertEquals(listOf("Weihnachtsferien · Noch 7 Schultage · 24.12. – 06.01."), NativeHome.holidayLines(holidays, LocalDate.of(2026, 12, 15), false))
        assertEquals(listOf("Weihnachtsferien · 7 school days left · 24.12. – 06.01."), NativeHome.holidayLines(holidays, LocalDate.of(2026, 12, 15), true))
        assertEquals(listOf("Weihnachtsferien · bis 06.01.2027"), NativeHome.holidayLines(holidays, LocalDate.of(2026, 12, 28), false))
        assertEquals(listOf("Weihnachtsferien · until 06.01.2027"), NativeHome.holidayLines(holidays, LocalDate.of(2026, 12, 28), true))
        val monday = JSONArray("""[{"name":"Semesterferien","startDate":20270111,"endDate":20270116}]""")
        assertEquals(listOf("Semesterferien · Ab morgen frei · 11.01. – 16.01."), NativeHome.holidayLines(monday, LocalDate.of(2027, 1, 10), false))
        assertEquals(listOf("Semesterferien · Noch 1 Schultag · 11.01. – 16.01."), NativeHome.holidayLines(monday, LocalDate.of(2027, 1, 8), false))
        assertEquals(listOf("Keine Ferien in Sicht."), NativeHome.holidayLines(holidays, LocalDate.of(2027, 2, 1), false))
        assertEquals(listOf("Keine Ferien in Sicht."), NativeHome.holidayLines(JSONArray(), LocalDate.of(2026, 12, 15), false))
    }

    @Test fun messageCardListsUnreadWithoutHtml() {
        val messages = JSONArray("""[
            {"id":1,"subject":"<b>Ausflug</b>","sender":{"displayName":"Lehrer A"},"isMessageRead":false},
            {"id":2,"subject":"Alt","sender":"B","isMessageRead":true},
            {"id":3,"subject":"Test","sender":"C","isRead":false}]""")
        assertEquals(listOf("2 ungelesene Nachrichten", "Lehrer A · Ausflug", "C · Test"), NativeHome.messageLines(messages, false))
        assertEquals(listOf("Keine ungelesenen Nachrichten."), NativeHome.messageLines(JSONArray(), false))
    }

    @Test fun newsCardAndBuildKeepUnavailableCardsEmpty() {
        val news = JSONArray("""[{"subject":"Heute","text":"<p>Fr&uuml;her Schluss &amp; Hitzefrei</p>"},{"subject":"","text":""}]""")
        assertEquals(listOf("Heute: Fr&uuml;her Schluss & Hitzefrei"), NativeHome.newsLines(news, false))
        assertEquals(listOf("Heute keine Neuigkeiten."), NativeHome.newsLines(JSONArray(), false))
        val none = NativeHome.build(emptyList(), null, null, emptySet(), now, false)
        assertFalse(none.containsKey("news") || none.containsKey("holidays") || none.containsKey("messages"))
        val some = NativeHome.build(emptyList(), null, null, emptySet(), now, false, news, holidays, JSONArray())
        assertEquals(setOf("news", "holidays", "messages"), some.keys.intersect(setOf("news", "holidays", "messages")))
    }

    @Test fun searchFindsExamsHomeworkAndMessages() {
        val exam = NativeStudyPlan.exams(JSONArray("""[{"id":9,"date":20261220,"subject":"M","name":"Schularbeit Integrale"}]"""))
        val sources = NativeSearch.Sources(
            exams = exam,
            homework = listOf(JSONObject("""{"id":4,"subject":"E","text":"Vokabeln lernen","dueDate":20261216}""")),
            messages = listOf(JSONObject("""{"id":7,"subject":"Elternabend","sender":{"displayName":"Direktion"},"isMessageRead":false}""")),
        )
        assertEquals(NativeSearch.Kind.EXAM, NativeSearch.search("integrale", sources).single().kind)
        assertEquals(NativeSearch.Kind.HOMEWORK, NativeSearch.search("vokabeln", sources).single().kind)
        val message = NativeSearch.search("elternabend", sources).single()
        assertEquals(NativeSearch.Kind.MESSAGE, message.kind); assertEquals("Direktion", message.subtitle); assertEquals("7", message.id)
        assertEquals(NativeSearch.Kind.MESSAGE, NativeSearch.search("direktion", sources).single().kind)
    }
}
