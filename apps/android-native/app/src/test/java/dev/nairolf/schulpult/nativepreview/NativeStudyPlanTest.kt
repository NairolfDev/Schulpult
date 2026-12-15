package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime

class NativeStudyPlanTest {
    private fun d(day: Int) = LocalDate.of(2026, 12, day)
    private val items = JSONArray("""[
        {"id":77,"examDate":20261209,"startTime":800,"endTime":950,"subject":{"name":"AM"},"name":"SA","text":"Kap. 4","rooms":["R1","R2"]},
        {"id":5,"date":20261201,"subject":"M","examType":"Test"},
        {"id":6,"subject":"E"}]""")

    @Test fun studyDaysMatchFlutter() {
        assertEquals(listOf(d(2), d(4), d(6), d(8)), NativeStudyPlan.studyDays(d(1), d(9)))
        assertEquals(listOf(d(8)), NativeStudyPlan.studyDays(d(8), d(9)))
        assertTrue(NativeStudyPlan.studyDays(d(9), d(9)).isEmpty())
        assertEquals(2, NativeStudyPlan.studyDays(d(7), d(9), 6).size)
    }

    @Test fun examsParseSortAndSplit() {
        val exams = NativeStudyPlan.exams(items)
        assertEquals(listOf(5L, 77L), exams.map { it.id })
        assertEquals("AM · SA", exams.last().title)
        assertEquals("R1, R2", exams.last().rooms)
        val (upcoming, past) = NativeStudyPlan.split(exams, d(5))
        assertEquals(listOf(77L), upcoming.map { it.id })
        assertEquals(listOf(5L), past.map { it.id })
    }

    @Test fun planIsLinkedToExamAndStoredInFlutterFormat() {
        val exam = NativeStudyPlan.exams(items).last()
        var n = 0
        val plan = NativeStudyPlan.plan(exam, d(1), LocalDateTime.of(2026, 12, 1, 8, 0), false) { "id${n++}" }
        assertEquals(listOf("AM: lernen (1/4)", "AM: lernen (2/4)", "AM: lernen (3/4)", "AM: wiederholen"), plan.map { it.getString("title") })
        assertTrue(plan.all { it.getLong("examId") == 77L && it.getString("subject") == "AM" && it.getString("note") == "Kap. 4" })
        assertEquals("2026-12-08T00:00:00.000", plan.last().getString("due"))
        val store = NativePlannerStore(object : NativePlannerStore.Storage {
            val m = mutableMapOf<String, String>()
            override fun read(key: String) = m[key]
            override fun write(key: String, value: String) { m[key] = value }
        }, Credentials("s.example", "school", "u", "p"))
        store.upsert(JSONObject().put("id", "own").put("title", "Eigene"))
        store.addTasks(plan)
        assertTrue(NativeStudyPlan.hasPlan(store.tasks(), 77))
        store.deleteStudyPlan(77)
        assertFalse(NativeStudyPlan.hasPlan(store.tasks(), 77))
        assertEquals(listOf("own"), store.tasks().map { it.getString("id") })
    }

    @Test fun classbookReadsRpcFields() {
        val rows = NativeStudyPlan.classbook(JSONArray("""[
            {"id":1,"date":20261201,"subjectname":"M","reason":"Vergessen","text":"Heft"},
            {"id":2,"date":20261205,"subject":{"name":"E"},"category":{"label":"Lob"},"text":"Gut"}]"""))
        assertEquals(listOf(2L, 1L), rows.map { it.id })
        assertEquals("Lob", rows[0].category); assertEquals("E", rows[0].subject)
        assertEquals("Vergessen", rows[1].category); assertEquals("M", rows[1].subject)
    }

    @Test fun shareTextMatchesFlutterLayout() {
        val exam = NativeStudyPlan.exams(items).last()
        assertEquals("Mathe · SA\n${java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.FULL).withLocale(java.util.Locale.GERMANY).format(exam.date)} · 08:00–09:50 · Raum R1, R2\nKap. 4",
            NativeStudyPlan.shareText(exam, "Mathe", false))
        val bare = NativeStudyPlan.exams(items).first()
        assertTrue(NativeStudyPlan.shareText(bare, "", true).startsWith("M · Test\n"))
        assertFalse(NativeStudyPlan.shareText(bare, "", true).contains("Room"))
    }
    @Test fun promptForExamFindsMatchingEntry() {
        val prompts = listOf(NativeGradeImport.Prompt(JSONObject().put("examId", 77), false), NativeGradeImport.Prompt(JSONObject().put("id", "x"), true))
        assertTrue(NativeStudyPlan.prompt(prompts, 77) != null); assertNull(NativeStudyPlan.prompt(prompts, 5))
    }
}

class EduvidualMaterialsTest {
    private val contents = org.json.JSONArray("""[
      {"name":"Woche 1","modules":[
        {"id":11,"modname":"resource","name":"Skript","contents":[{"type":"file","filename":"skript.pdf","timemodified":1700000100},{"type":"file","filename":"zweit.pdf","timemodified":1700000500}]},
        {"id":12,"modname":"folder","name":"Ordner","contents":[{"type":"file","filename":"a.txt","filepath":"/Sub/","timemodified":1700000900}]},
        {"id":13,"modname":"url","name":"Link","contents":[{"type":"url","fileurl":"https://x.example/?token=SECRET"}]},
        {"id":14,"modname":"forum","name":"Forum"},
        {"id":15,"modname":"label","name":"Text"}]}]""")

    @Test fun listsFilesAndLinksNewestFirstWithoutDownloadAddresses() {
        val rows = EduvidualActivities.materials(contents)
        assertEquals(listOf("a.txt", "Skript", "Link"), rows.map { it.title })
        assertEquals("Woche 1 › Ordner › Sub", rows[0].description)
        assertEquals(setOf("folder", "resource", "url"), rows.map { it.state }.toSet())
        assertEquals(rows.size, rows.map { it.id }.toSet().size)
        assertFalse(rows.toString().contains("SECRET"))
    }

    @Test fun moduleUrlStaysOnEduvidualWithoutToken() {
        assertEquals("https://www.eduvidual.at/mod/resource/view.php?id=11", EduvidualActivities.moduleUrl("resource", 11))
        assertNull(EduvidualActivities.moduleUrl("forum", 11))
        assertNull(EduvidualActivities.moduleUrl("url", 0))
        assertEquals(mapOf("courseid" to "7"), EduvidualList.MATERIALS.parameters(7, 1))
    }
}
