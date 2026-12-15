package dev.nairolf.schulpult.nativepreview

import org.junit.Assert.*
import org.junit.Test
import org.json.JSONObject
import java.io.File

class SharedFixtureTest {
 private fun fixture(name:String):JSONObject {
   val candidates=listOf(File("../../spec/fixtures/$name"),File("../../../spec/fixtures/$name"),File("spec/fixtures/$name"))
   return JSONObject(candidates.first { it.isFile }.readText(Charsets.UTF_8))
 }
 @Test fun parsesTimetable() { val json=fixture("webuntis.json").getJSONObject("timetable_response").getJSONArray("result");val lesson=SchoolParsers.lessons(json).single();assertEquals(101L,lesson.id);assertEquals(20261125,lesson.date);assertEquals(800,lesson.start);assertEquals("DBI",lesson.subject);assertEquals("R1",lesson.room) }
 @Test fun parsesCourses() { val json=fixture("eduvidual.json").getJSONObject("courses_page");val course=SchoolParsers.courses(json).single();assertEquals("SJ 26/27 5B DBI",course.title);assertEquals("DBI",course.detail) }
}
