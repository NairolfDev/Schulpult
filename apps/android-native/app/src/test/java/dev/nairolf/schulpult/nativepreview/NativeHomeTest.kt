package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDateTime

class NativeHomeTest {
    private class Memory : NativeHomeCards.Storage {
        var value: String? = null
        override fun read() = value
        override fun write(value: String) { this.value = value }
    }
    private fun lesson(id: Long, start: Int, end: Int, subject: String, status: String = "normal", date: Int = 20261214) =
        Lesson(id, date, start, end, subject, "R1", "T", subject, status)

    @Test fun orderAddsMissingAndDropsUnknownCards() {
        assertEquals(NativeHomeCards.ids, NativeHomeCards.parse(null))
        assertEquals(listOf("exams", "now") + NativeHomeCards.ids.filter { it != "exams" && it != "now" }, NativeHomeCards.parse("""["exams","x","now","exams"]"""))
    }

    @Test fun editsPersistWithWireFormat() {
        val memory = Memory(); val cards = NativeHomeCards(memory)
        assertTrue(cards.entries().isEmpty())
        cards.move("exams", -1); cards.setHidden(setOf("news", "bogus"))
        assertEquals("exams", cards.order()[3]); assertEquals(setOf("news"), cards.hidden())
        assertEquals(setOf("news"), NativeHomeCards(memory).hidden())
        assertEquals("[\"news\"]", cards.entries().getValue(NativeHomeCards.HIDDEN).value)
        cards.reset(); assertEquals(NativeHomeCards.ids, cards.order()); assertTrue(cards.hidden().isEmpty())
    }

    @Test fun remoteWinsWhenNewerButLocalEditDuringSyncSurvives() {
        val cards = NativeHomeCards(Memory())
        cards.setHidden(setOf("news"))
        val local = cards.entries().getValue(NativeHomeCards.HIDDEN)
        val remote = mapOf(NativeHomeCards.HIDDEN to NativeProfileSync.Entry(local.timestamp + 10, """["day"]"""), NativeHomeCards.ORDER to NativeProfileSync.Entry(5, """["messages"]"""))
        assertTrue(cards.applyMerged(remote))
        assertEquals(setOf("day"), cards.hidden()); assertEquals("messages", cards.order().first())
        cards.setHidden(setOf("exams"))
        cards.applyMerged(remote)
        assertEquals(setOf("exams"), cards.hidden())
        assertFalse(cards.applyMerged(mapOf("other" to NativeProfileSync.Entry(1, "x"))))
    }

    @Test fun contentFromTimetableAndModules() {
        val lessons = listOf(lesson(1, 800, 850, "AM"), lesson(2, 900, 950, "E", "cancelled"), lesson(3, 1000, 1050, "D", "changed"), lesson(4, 800, 850, "M", date = 20261213, status = "changed"))
        val exams = JSONArray("""[{"date":20261220,"name":"SA","subject":"AM"},{"date":20261201,"name":"old"}]""")
        val homework = JSONArray("""[{"id":"1","dueDate":20261216,"text":"S. 4","subject":"AM"},{"id":"2","dueDate":20261215,"text":"fertig","subject":"E","completed":true},{"id":"3","dueDate":20261215,"text":"erledigt","subject":"D"}]""")
        val c = NativeHome.build(lessons, exams, homework, setOf("3"), LocalDateTime.of(2026, 12, 14, 8, 20), false)
        assertEquals(listOf("Jetzt: AM · R1 (bis 08:50)", "Danach: 10:00 · D · R1"), c["now"])
        assertEquals(3, c.getValue("day").size); assertTrue(c.getValue("day")[1].endsWith("entfällt"))
        assertEquals(listOf("14.12. 09:00 · E · R1 · Entfall", "14.12. 10:00 · D · R1 · Änderung"), c["changes"])
        assertEquals(listOf("20.12. · AM · SA"), c["exams"])
        assertEquals(listOf("16.12. · AM · S. 4"), c["homework"])
        assertTrue(NativeHome.build(emptyList(), null, null, emptySet(), LocalDateTime.now(), true).values.all { it.isEmpty() })
    }

    @Test fun gradePromptsSettingUsesTheFlutterFieldAndSyncsAsJsonBool() {
        val memory = Memory(); val cards = NativeHomeCards(memory)
        assertTrue(cards.gradePromptsEnabled()); assertTrue(NativeHomeCards.accepts("gradePromptsEnabled")); assertFalse(NativeHomeCards.accepts("language"))
        cards.setGradePromptsEnabled(false)
        assertFalse(cards.gradePromptsEnabled()); assertFalse(NativeHomeCards(memory).gradePromptsEnabled())
        val local = cards.entries().getValue("gradePromptsEnabled")
        assertEquals("false", local.value)
        assertTrue(cards.applyMerged(mapOf("gradePromptsEnabled" to NativeProfileSync.Entry(local.timestamp + 5, "true"))))
        assertTrue(cards.gradePromptsEnabled())
        cards.reset(); assertTrue(cards.gradePromptsEnabled())
    }
}
