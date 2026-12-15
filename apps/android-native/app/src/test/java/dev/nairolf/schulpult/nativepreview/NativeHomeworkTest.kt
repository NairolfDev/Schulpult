package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate

class NativeHomeworkTest {
    private val today = LocalDate.of(2026, 12, 15)
    private val rows = JSONArray("""[
      {"id":3,"dueDate":20261220,"subject":"M","text":"Später"},
      {"id":1,"dueDate":20261210,"subject":"DBI","text":"Alt"},
      {"id":2,"dueDate":20261215,"subject":{"name":"E"},"text":"Heute","teacher":"Mai"},
      {"id":4,"dueDate":20261201,"subject":"D","completed":true},
      {"id":5,"subject":"X"}]""")
    private class Memory : NativePlannerStore.Storage {
        val data = mutableMapOf<String, String>()
        override fun read(key: String) = data[key]
        override fun write(key: String, value: String) { data[key] = value }
    }

    @Test fun skipsRowsWithoutDueDateAndSortsByDue() {
        assertEquals(listOf(4L, 1L, 2L, 3L), NativeHomework.items(rows, emptySet()).map { it.id })
        assertEquals("E", NativeHomework.items(rows, emptySet()).first { it.id == 2L }.subject)
    }
    @Test fun openFilterHidesDoneAndSplitsAtToday() {
        val items = NativeHomework.items(rows, setOf(2L))
        val (upcoming, past) = NativeHomework.split(items, today, false)
        assertEquals(listOf(3L), upcoming.map { it.id })
        assertEquals(listOf(1L), past.map { it.id })
        assertTrue(items.first { it.id == 1L }.overdue(today))
        assertFalse(items.first { it.id == 2L }.overdue(today))
        val all = NativeHomework.split(items, today, true)
        assertEquals(listOf(2L, 3L), all.first.map { it.id })
        assertEquals(listOf(1L, 4L), all.second.map { it.id })
        assertTrue(items.first { it.id == 4L }.locked)
    }
    @Test fun doneIdsAreStoredAsNumbersLikeFlutter() {
        val store = NativePlannerStore(Memory(), Credentials("s.example", "school", "a", "pw"))
        store.setHomeworkDone(201, true); store.setHomeworkDone(7, true); store.setHomeworkDone(201, true)
        assertEquals(setOf(7L, 201L), store.homeworkDone())
        assertTrue(store.snapshot().getJSONArray("homeworkDone").get(0) is Number)
        store.setHomeworkDone(7, false)
        assertEquals(setOf(201L), store.homeworkDone())
    }
    @Test fun mergeInterleavesEduByDueAndKeepsUndatedLast() {
        val now = java.time.LocalDateTime.of(2026, 12, 15, 10, 0)
        val web = NativeHomework.items(rows, emptySet())
        val edu = listOf(
            NativeHomework.Edu(10, "AM", "Heute früh", now.minusHours(2), false), NativeHomework.Edu(11, "AM", "Heute spät", now.plusHours(3), false),
            NativeHomework.Edu(12, "AM", "Ohne Frist", null, false), NativeHomework.Edu(13, "AM", "Fertig", now.plusDays(1), true))
        val (upcoming, past) = NativeHomework.merge(web, edu, now, false)
        assertEquals(listOf("Heute", "Heute spät", "Später", "Ohne Frist"), upcoming.map { it.web?.text ?: it.edu?.title })
        assertEquals(listOf("Heute früh", "Alt"), past.map { it.web?.text ?: it.edu?.title })
        assertTrue(NativeHomework.merge(web, edu, now, true).first.any { it.edu?.id == 13L })
    }
}
