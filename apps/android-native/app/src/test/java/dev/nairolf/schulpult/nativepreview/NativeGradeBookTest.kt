package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NativeGradeBookTest {
    private class Memory : NativeGradeBookStore.Storage {
        val data = mutableMapOf<String, String>()
        override fun read(key: String) = data[key]
        override fun write(key: String, value: String) { data[key] = value }
    }
    @Test fun profilesAndSettingsPersist() {
        val memory = Memory()
        fun store(user: String) = NativeGradeBookStore(memory, Credentials("school.example", "school", user, "secret"))
        val a = store("a")
        a.upsert(JSONObject("""{"id":"1","subject":"M","category":"test","actualPercent":75}"""))
        a.configure(listOf(1.0,2.0,3.0,4.0,5.0,6.0,7.0), listOf(90.0,80.0,70.0,60.0))
        a.setTarget("M", 3)
        assertEquals(1, store("a").entries().size)
        assertEquals(3, store("a").target("M"))
        assertEquals(80.0, store("a").cutoffs()[1], 0.001)
        assertTrue(store("b").entries().isEmpty())
        assertFalse(memory.data.values.any { it.contains("secret") })
    }
    @Test fun weightedAverageAndRequiredGradeMatchFlutter() {
        val entries = listOf(JSONObject("""{"subject":"M","category":"schoolwork","actualGrade":2}"""), JSONObject("""{"subject":"M","category":"test","actualPercent":50}"""))
        assertEquals(2.0, NativeGradeMath.grade(75.0, gradeCutoffs), 0.0)
        assertEquals(18.0 / 7.0, NativeGradeMath.average(entries, "M", gradeDefaults, gradeCutoffs)!!, 0.00001)
        val (required, percent) = NativeGradeMath.required(entries, "M", gradeDefaults, gradeCutoffs, 2, "test")
        assertEquals(3.5, required!!, 0.00001)
        assertEquals(62.5, percent!!, 0.0)
    }
}
