package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.Instant

class EduvidualActivitiesTest {
    @Test
    fun assignmentIdsDeadlinesAndAttachmentsUseTheSelectedCourse() {
        val fixture = fixture("eduvidual.json")
        val course = SchoolParsers.courses(fixture.getJSONObject("courses_page")).single()
        val response = fixture.getJSONObject("assignments")
        val assignments = EduvidualActivities.parse(EduvidualList.ASSIGNMENTS, response, course.id)
        assertEquals(701L, course.id)
        assertEquals(listOf(301L, 302L), assignments.map { it.id })
        assertEquals(Instant.ofEpochSecond(1792187940), assignments.first().at)
        assertEquals(listOf("angabe.pdf"), assignments.first().files)
        assertNull(assignments.last().at)
        assertTrue(EduvidualActivities.parse(EduvidualList.ASSIGNMENTS, response, 99).isEmpty())
    }

    @Test
    fun distinguishesARestrictedCourseFromAnEmptyAssignmentList() {
        val response = JSONObject("""{"courses":[],"warnings":[{"item":"course","itemid":701}]}""")
        assertThrows(EduvidualUnavailable::class.java) {
            EduvidualActivities.parse(EduvidualList.ASSIGNMENTS, response, 701)
        }
    }

    @Test
    fun parsesTeamSubmissionAndGradingStatus() {
        val response = JSONObject(
            """{"lastattempt":{"teamsubmission":{"status":"submitted"},"gradingstatus":"graded"},"feedback":{"gradefordisplay":"8 / 10"}}""",
        )
        assertEquals(EduvidualSubmission("submitted", "8 / 10", "graded"), EduvidualActivities.submission(response))
    }

    @Test
    fun loadsNonDeletedPostsInTimeOrderAndKeepsNotificationReadState() {
        val fixture = fixture("eduvidual_details.json")
        val posts = EduvidualActivities.parse(EduvidualList.POSTS, fixture.getJSONObject("posts").getJSONObject("response"), 1)
        assertEquals(listOf(900L, 902L), posts.map { it.id })
        assertEquals(listOf("stoff.pdf"), posts.first().files)
        val notifications = EduvidualActivities.parse(
            EduvidualList.NOTIFICATIONS, fixture.getJSONObject("notifications").getJSONObject("response"), 0,
        )
        assertEquals(listOf("unread", "read"), notifications.map { it.state })
        assertEquals("x", notifications.last().description)
    }

    @Test
    fun bindsMoodleIdentifiersAndKeepsZeroCloseTimeUnset() {
        val fixture = fixture("eduvidual_details.json")
        val quiz = EduvidualActivities.parse(EduvidualList.QUIZZES, fixture.getJSONObject("quiz").getJSONObject("response"), 101).single()
        assertEquals(30L, quiz.id)
        assertEquals(701L, quiz.module)
        assertEquals("https://www.eduvidual.at/mod/quiz/view.php?id=701", EduvidualActivities.quizUrl(quiz.module))
        assertNull(EduvidualActivities.quizUrl(0))
        assertNull(quiz.at)
        assertEquals(mapOf("quizid" to "30", "status" to "all"), EduvidualList.ATTEMPTS.parameters(quiz.id, 0))
        assertEquals(mapOf("courseid" to "101", "userid" to "42"), EduvidualList.GRADES.parameters(101, 42))
    }

    private fun fixture(name: String): JSONObject {
        val roots = listOf(File("spec/fixtures"), File("../../spec/fixtures"), File("../../../spec/fixtures"))
        return JSONObject(roots.map { File(it, name) }.first { it.isFile }.readText())
    }
}
