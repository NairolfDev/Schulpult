package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NativePlannerStoreTest {
    private class Memory : NativePlannerStore.Storage {
        val data = mutableMapOf<String, String>()
        override fun read(key: String) = data[key]
        override fun write(key: String, value: String) { data[key] = value }
    }
    private val storage = Memory()
    private fun store(user: String) = NativePlannerStore(storage, Credentials("school.example", "school", user, "password"))
    @Test fun profilesAndFlutterFieldsRemainSeparate() {
        val alice = store("alice")
        alice.upsert(JSONObject("""{"id":"a","title":"Study","createdAt":"2026-12-01T10:00:00","due":"2026-12-15","remindAt":"2026-12-14T18:00:00","done":false,"examId":17,"checklist":[{"text":"One","done":false},{"text":"Two","done":false}]}"""))
        alice.setNote("m", "Review")
        assertTrue(store("bob").tasks().isEmpty())
        assertEquals("Review", store("alice").note("M"))
        assertEquals(17, store("alice").tasks().single().getInt("examId"))
        assertFalse(storage.data.values.any { it.contains("password") })
        assertTrue(store("alice").snapshot().has("homeworkDone"))
    }
    @Test fun checklistCompletionAndDeleteUndoPreserveTask() {
        val planner = store("alice")
        planner.upsert(JSONObject("""{"id":"a","title":"Study","done":false,"checklist":[{"text":"One","done":false},{"text":"Two","done":false}]}"""))
        planner.toggleChecklist("a", 0)
        assertFalse(planner.tasks().single().getBoolean("done"))
        planner.toggleChecklist("a", 1)
        assertTrue(planner.tasks().single().getBoolean("done"))
        assertTrue(planner.tasks().single().has("doneAt"))
        val deleted = planner.delete("a")!!
        assertTrue(planner.tasks().isEmpty())
        planner.upsert(deleted)
        planner.toggle("a")
        assertFalse(planner.tasks().single().has("doneAt"))
    }
    @Test fun lessonAndSubjectNotesAreTrimmedAndRemovable() {
        val store = NativePlannerStore(object : NativePlannerStore.Storage {
            val m = mutableMapOf<String, String>()
            override fun read(key: String) = m[key]
            override fun write(key: String, value: String) { m[key] = value }
        }, Credentials("school.example", "school", "a", "secret"))
        store.setNoteKey("L:20261130:AM:800", "  Integrale  ")
        store.setNote("am", "Formelheft")
        assertEquals("Integrale", store.noteFor("L:20261130:AM:800"))
        assertEquals(setOf("L:20261130:AM:800", "S:AM"), store.notes().keys)
        store.setNoteKey("L:20261130:AM:800", "  ")
        assertEquals(setOf("S:AM"), store.notes().keys)
        assertThrows(IllegalArgumentException::class.java) { store.setNoteKey("x", "y") }
    }
    @Test fun sortTasksLikeFlutter() {
        fun task(id: String, due: String? = null, done: Boolean = false, doneAt: String? = null, created: String = "2026-01-01T00:00") =
            JSONObject().put("id", id).put("done", done).put("createdAt", created).apply { due?.let { put("due", it) }; doneAt?.let { put("doneAt", it) } }
        val sorted = NativePlannerStore.sortTasks(listOf(
            task("done-old", done = true, doneAt = "2026-02-01T00:00"), task("none-late", created = "2026-01-05T00:00"), task("later", "2026-12-20"),
            task("done-new", done = true, doneAt = "2026-03-01T00:00"), task("soon", "2026-12-10"), task("none-early", created = "2026-01-02T00:00")))
        assertEquals(listOf("soon", "later", "none-early", "none-late", "done-new", "done-old"), sorted.map { it.optString("id") })
    }
}
