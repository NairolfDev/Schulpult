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
    @Test fun subjectKeysOverrideDefaultsAndReset() {
        val store = NativeGradeBookStore(Memory(), Credentials("school.example", "school", "a", "secret"))
        store.configureSubject("M", listOf(1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0), listOf(90.0, 80.0, 70.0, 60.0))
        assertTrue(store.hasSubjectConfig("M"))
        assertEquals(90.0, store.cutoffs("M")[0], 0.0)
        assertEquals(gradeCutoffs, store.cutoffs("E"))
        assertEquals(gradeCutoffs, store.cutoffs())
        store.resetSubject("M")
        assertFalse(store.hasSubjectConfig("M"))
        assertEquals(gradeCutoffs, store.cutoffs("M"))
    }
    @Test fun trendSortsAndUsesSubjectKey() {
        val rows = listOf(
            JSONObject("""{"subject":"M","date":"2026-03-02","actualPercent":80}"""),
            JSONObject("""{"subject":"M","date":"2026-01-05","actualGrade":3}"""),
            JSONObject("""{"subject":"M","date":"2026-02-01","actualGrade":1,"status":"skipped"}"""),
            JSONObject("""{"subject":"M","date":"2026-02-02"}"""))
        val points = NativeGradeExtras.trend(rows) { listOf(90.0, 80.0, 70.0, 60.0) }
        assertEquals(listOf(3.0, 2.0), points.map { it.grade })
        assertEquals("2026-01-05", points.first().date.toString())
    }
    @Test fun csvMatchesFlutterFormat() {
        val rows = listOf(
            JSONObject("""{"subject":"M","subjectLongName":"Mathe","date":"2026-02-01T00:00:00","category":"test","title":"A;\"b\"","actualPercent":80,"estimateGrade":2}"""),
            JSONObject("""{"subject":"E","date":"2026-01-01","category":"oral","title":"x"}"""))
        val csv = NativeGradeExtras.csv(rows, { gradeCutoffs }, { it.uppercase() }, listOf("D", "F"), "offen", false)
        val lines = csv.trimEnd().split("\n")
        assertEquals("\uFEFFD;F", lines[0])
        assertEquals("2026-01-01;E;ORAL;x;;;offen", lines[1])
        assertEquals("2026-02-01;Mathe (M);TEST;\"A;\"\"b\"\"\";2,00;2,00;", lines[2])
        assertTrue(NativeGradeExtras.csv(rows, { gradeCutoffs }, { it }, listOf("D"), "p", true).contains(";2.00;2.00;"))
    }
}
