package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.security.MessageDigest
import java.time.LocalDate
import java.util.Base64

/** Jeder Block aus spec/fixtures/superschul.json; `quizPage` prüft tool/check_quiz_form.mjs mit dem echten form.js. */
class SuperschulTest {
    private fun fixture(name: String) = JSONObject(listOf("spec/fixtures", "../../spec/fixtures", "../../../spec/fixtures").map { File(it, name) }.first { it.isFile }.readText())
    private val all = fixture("superschul.json")
    private fun flat(value: JSONObject) = value.keys().asSequence().associateWith { value.get(it).toString() }
    private fun block(name: String) = all.getJSONObject(name)

    @Test fun inboxMarksWhatNeedsAConfirmation() {
        val b = block("untisMessages")
        val rows = NativeMessages.rows(ModuleParsers.messages(b.getJSONObject("response").toString()))
        val expected = b.getJSONArray("expected").objects()
        assertEquals(expected.map { listOf(it.getLong("id"), it.getString("subject"), it.getBoolean("needsConfirmation"), it.getBoolean("read"), it.getBoolean("canReply")) },
            rows.map { listOf(it.id, it.subject, it.needsConfirmation, !it.unread, it.canReply) })
        assertTrue(rows[1].hasFiles)
        val after = NativeMessages.rows(NativeMessages.confirmed(ModuleParsers.messages(b.getJSONObject("response").toString())!!, 12))
        assertTrue(after.none { it.needsConfirmation })
    }

    @Test fun permissionsAndRecipients() {
        for (who in listOf("student", "readOnly")) {
            val b = block("untisPermissions").getJSONObject(who); val e = b.getJSONObject("expected")
            val p = UntisExtras.permissions(b.getJSONObject("response"))
            assertEquals(listOf(e.getBoolean("canWrite"), e.getBoolean("showSent"), e.getBoolean("showDrafts")), listOf(p.canWrite, p.showSent, p.showDrafts))
            assertEquals(who == "student", p.canAttach)
        }
        val b = block("untisRecipients")
        assertEquals(b.getJSONArray("expected").objects().map { UntisExtras.Recipient(it.getString("type"), it.getLong("userId"), it.getString("name"), it.getString("detail")) },
            UntisExtras.recipients(b.getJSONArray("response")))
    }

    @Test fun sendAndReplyBodies() {
        val send = block("untisSend"); val body = send.getJSONObject("body")
        assertEquals(flat(body), flat(UntisExtras.sendBody("Frage", "Wann ist der Test?", listOf(5))))
        assertEquals(send.getString("path"), "/WebUntis/api/" + UntisExtras.SEND_PATH)
        val multipart = String(untisMultipart("X", body.toString(), listOf(EduFileAdd("a\"b.txt", "inhalt".toByteArray()))), Charsets.UTF_8)
        assertTrue(multipart.contains("name=\"${send.getString("multipartJsonField")}\"") && multipart.contains("name=\"${send.getString("multipartFileField")}\"; filename=\"a%22b.txt\"") && multipart.endsWith("inhalt\r\n--X--\r\n"))
        val reply = block("untisReply")
        assertEquals(flat(reply.getJSONObject("body")), flat(UntisExtras.replyBody("Wandertag", "Danke!")))
        assertEquals("Re: Wandertag", UntisExtras.replyBody("Re: Wandertag", "").getString("subject"))
        assertEquals(reply.getString("path"), "/WebUntis/api/" + UntisExtras.replyPath(11))
    }

    @Test fun messageDetailKeepsFilesAndRepliesWithoutAddresses() {
        val raw = JSONObject("""{"content":"<p>Hallo</p>","isReplyAllowed":true,"attachments":[{"name":"alt.pdf"}],"storageAttachments":[{"id":"ab-1","name":"neu.pdf","downloadUrl":"https://x/?sig=geheim"},{"id":"../x","name":"boes.pdf"}],
            "replyHistory":[{"sender":{"displayName":"Ich"},"sentDateTime":"2026-12-14T09:00:00","content":"Danke &lt;3<br>bis morgen"}]}""")
        val stored = NativeMessages.stored(raw)
        assertFalse(stored.contains("geheim") || NativeMessages.outdated(stored))
        assertTrue(NativeMessages.outdated("""{"content":"alt","attachments":[]}"""))
        val detail = NativeMessages.detail(JSONObject(stored))!!
        assertEquals(setOf("alt.pdf", "neu.pdf", "boes.pdf"), detail.attachments.toSet())
        assertEquals(listOf("ab-1" to "neu.pdf"), detail.stored)
        assertEquals(listOf(NativeMessages.Reply("Ich", "2026-12-14T09:00:00", "Danke <3\nbis morgen")), detail.replies)
        assertTrue(detail.canReply)
    }

    @Test fun officeHoursSkipUnknownRows() {
        val b = block("officeHours")
        assertEquals(listOf(UntisExtras.OfficeClass(7, "5A")), UntisExtras.officeClasses(b.getJSONObject("classes")))
        assertEquals(b.getJSONArray("expected").objects().map { UntisExtras.OfficeHour(it.getString("teacher"), it.getString("when"), it.getString("start"), it.getString("end"), it.getString("room"), it.optString("email")) },
            UntisExtras.officeHours(b.getJSONObject("hours")))
        assertThrows(IllegalStateException::class.java) { UntisExtras.officeHours("<html>") }
    }

    @Test fun servicesShowOnlyWhatIsRecognised() {
        val rows = UntisExtras.dateRows(JSONObject("""{"data":{"classServices":[{"name":"Tafeldienst","startDate":20261214,"endDate":20261218,"text":"Max und Lena"},{"name":"ohne Datum"},{"startDate":"2026-12-14","reason":{"name":"Arzt"}},{"startDate":20261214},{"x":1}]}}"""))
        assertEquals(listOf(UntisExtras.DateRow("Tafeldienst", LocalDate.of(2026, 12, 14), LocalDate.of(2026, 12, 18), "Max und Lena"), UntisExtras.DateRow("Arzt", LocalDate.of(2026, 12, 14), null, "")), rows)
    }

    @Test fun lessonDetails() {
        val info = UntisExtras.lessonInfo(JSONObject("""{"calendarEntries":[{"teachingContent":"Satz des <b>Pythagoras</b>","notesAll":"Zirkel mitnehmen","homeworks":[{"text":"Seite 12","remark":"nur a","attachments":[{"name":"blatt.pdf"}]}],"attachments":[{"fileName":"folie.pdf"}]}]}"""))
        assertEquals(UntisExtras.LessonInfo("Satz des Pythagoras", listOf("Seite 12 – nur a"), "Zirkel mitnehmen", listOf("folie.pdf", "blatt.pdf")), info)
        assertTrue(UntisExtras.lessonInfo(JSONObject("""{"calendarEntries":[]}""")).empty)
    }

    @Test fun attachmentTargetsNeverCarrySessionHeaders() {
        val target = UntisExtras.attachmentTarget(JSONObject("""{"downloadUrl":"https://speicher.example/x?sig=1","additionalHeaders":[{"key":"x-ms","value":"1"},{"key":"Cookie","value":"a"},{"key":"Host","value":"b"},{"key":"X-Untis-Token","value":"c"},{"key":"bad","value":"a\r\nb"}]}"""))!!
        assertEquals(mapOf("x-ms" to "1"), target.headers)
        for (bad in listOf("http://speicher.example/x", "https://a:b@speicher.example/x", "file:///x", "")) assertNull(bad, UntisExtras.attachmentTarget(JSONObject().put("downloadUrl", bad)))
    }

    @Test fun courseContents() {
        val b = block("courseContents")
        val section = EduCourse.sections(b.getJSONArray("response")).single()
        assertEquals("Woche 1" to "<p>Einstieg</p>", section.title to section.html)
        val expected = b.getJSONArray("expected").objects()
        assertEquals(expected.map { listOf(it.getLong("id"), it.getString("opens"), it.getString("tick"), it.optBoolean("done"), it.optString("hint")) },
            section.items.map { listOf(it.id, it.opens.name.lowercase(), it.tick.name.lowercase(), it.done, it.hint) })
        val ticked = EduCourse.withTick(b.getJSONArray("response").toString(), 103, false)
        assertFalse(EduCourse.sections(JSONArray(ticked)).single().items.first { it.id == 103L }.done)
    }

    @Test fun courseEdgeCases() {
        val sections = EduCourse.sections(JSONArray("""[{"id":1,"name":"Leer","modules":[]},{"id":2,"name":"Zu","uservisible":false,"availabilityinfo":"Ab <b>Mai</b>","modules":[
            {"id":5,"modname":"kaltura","name":"Video","uservisible":true,"url":"https://fremd.example/x"},
            {"id":6,"modname":"url","name":"Rechner","uservisible":true,"contents":[{"type":"url","fileurl":"https://example.org/a?wstoken=geheim"}]},
            {"id":7,"modname":"url","name":"Kaputt","uservisible":true,"contents":[{"type":"url","fileurl":"javascript:alert(1)"}]},
            {"id":8,"modname":"book","name":"Buch","uservisible":true,"contents":[{"type":"content","content":"[{\"title\":\"Eins\",\"href\":\"11/index.html\",\"subitems\":[{\"title\":\"Unter\",\"href\":\"12/index.html\"}]}]"},
                {"type":"file","filename":"index.html","filepath":"/12/","fileurl":"https://www.eduvidual.at/webservice/pluginfile.php/1/b","filesize":1},{"type":"file","filename":"index.html","filepath":"/11/","fileurl":"https://www.eduvidual.at/webservice/pluginfile.php/1/a","filesize":1},{"type":"file","filename":"bild.png","filepath":"/11/","fileurl":"x","filesize":1}]}]}]"""))
        assertEquals("" to "Ab Mai", sections[0].hint to sections[1].hint)
        val items = sections[1].items
        assertEquals(Opens.WEB to "https://www.eduvidual.at/mod/kaltura/view.php?id=5", items[0].opens to items[0].link)
        assertEquals("https://example.org/a?wstoken=", items[1].link)
        assertEquals("https://www.eduvidual.at/mod/url/view.php?id=7", items[2].link)
        assertEquals(listOf("Eins", "Unter"), items[3].files.map { it.title })
    }

    @Test fun quizGateNeverGuesses() {
        val b = block("quizGate")
        assertEquals(b.strings("nativeTypes").toSet(), EduCourse.nativeTypes); assertEquals(b.strings("nativeRules").toSet(), EduCourse.nativeRules)
        for (case in b.getJSONArray("cases").objects())
            assertEquals(case.toString(), case.getString("expected"), EduCourse.quizGate(case.strings("qtypes"), case.strings("rules"), case.getBoolean("can"), case.strings("prevent")).name.lowercase())
    }

    /** Was form.js liefert, geht genau so als Formular an Moodle. */
    @Test fun quizFieldsBecomeFormData() {
        val expected = block("quizPage").getJSONArray("expected")
        val fields = QuizField.parse(JSONArray((0 until expected.length()).map { JSONObject().put("name", expected.getJSONArray(it).getString(0)).put("value", expected.getJSONArray(it).getString(1)) }).toString())!!
        val params = QuizField.params(fields)
        assertEquals("q9:1_answer" to "1", params["data[1][name]"] to params["data[1][value]"])
        assertEquals("Mein Text", params["data[6][value]"]); assertEquals(14, params.size)
        assertNull(QuizField.parse("kein json"))
    }

    @Test fun ssoLinkNeedsTheOwnSignature() {
        val b = block("ssoLink")
        fun md5(v: String) = MessageDigest.getInstance("MD5").digest(v.toByteArray()).joinToString("") { "%02x".format(it) }
        fun link(site: String, passport: String, token: String = b.getString("token")) = "${b.getString("scheme")}://token=" + Base64.getEncoder().encodeToString("${md5(site + passport)}:::$token:::privat".toByteArray())
        val site = b.getString("site"); val passport = b.getString("passport")
        assertEquals("tok0000", EduvidualSso.token(link(site, passport), passport))
        assertEquals("tok0000", EduvidualSso.token(link("https://eduvidual.at", passport), passport))
        assertNull(EduvidualSso.token(link(site, "fremd"), passport)); assertNull(EduvidualSso.token(link("https://evil.example", passport), passport))
        assertNull(EduvidualSso.token(link(site, ""), "")); assertNull(EduvidualSso.token(link(site, passport, "a&b=c"), passport)); assertNull(EduvidualSso.token("moodlemobile://token=%%%", passport))
        assertNull(EduvidualSso.token(link(site, passport).replace("moodlemobile", "https"), passport))
        assertEquals(32, EduvidualSso.passport().length); assertNotEquals(EduvidualSso.passport(), EduvidualSso.passport())
    }

    @Test fun choice() {
        val b = block("choice"); val e = b.getJSONArray("expected")
        assertEquals((0 until e.length()).map { e.getJSONArray(it).let { r -> Triple(r.getLong(0), r.getString(1), r.getBoolean(2)) } }, EduCourse.choice(b.getJSONObject("response")).map { Triple(it.id, it.text, it.open) })
    }

    @Test fun gradedSubmissionShowsCommentAndTeacherFiles() {
        val b = fixture("eduvidual_extras.json").getJSONObject("feedback")
        val graded = b.getJSONObject("graded").getJSONObject("response")
        graded.getJSONObject("feedback").getJSONArray("plugins").getJSONObject(1).put("fileareas", JSONArray("""[{"area":"feedback_files","files":[{"filename":"korrektur.pdf","filesize":3,"fileurl":"https://www.eduvidual.at/webservice/pluginfile.php/1/k.pdf?token=geheim"}]}]"""))
        val json = EduvidualCodec.submission(EduvidualActivities.submission(graded)) { EduvidualCodec.withoutAddresses(NativeMessages.text(it)) }
        assertFalse(json.contains("geheim"))
        val s = EduvidualCodec.submission(json); val e = b.getJSONObject("graded").getJSONObject("expected")
        assertEquals(e.getString("comment"), s.comment.replace(Regex("\\s+"), " ")); assertEquals(e.getInt("attempt"), s.attempt)
        assertEquals(listOf("korrektur.pdf"), s.files.map { it.fileName })
        assertEquals(EduvidualSubmission("a", "b", "c"), EduvidualCodec.submission("""{"state":"a","grade":"b","gradingState":"c"}"""))
    }

    @Test fun assignmentsWithoutDraftsAreHandedInBySaving() {
        fun state(drafts: Int, statement: Int) = EduWrite.parse(JSONObject("""{"courses":[{"id":7,"assignments":[{"id":41,"submissiondrafts":$drafts,"requiresubmissionstatement":$statement,"configs":[
            {"subtype":"assignsubmission","plugin":"onlinetext","name":"enabled","value":"1"},{"subtype":"assignsubmission","plugin":"file","name":"enabled","value":"1"}]}]}]}"""),
            JSONObject("""{"lastattempt":{"canedit":true,"cansubmit":false,"submission":{"status":"new","plugins":[{"type":"file","fileareas":[{"area":"submission_files","files":[]}]}]}}}"""), 7, 41)
        val direct = state(0, 0)
        assertTrue(direct.direct && direct.writable && direct.files!!.editable); assertEquals("submitted", direct.savedState)
        // Eine verlangte Erklärung kann die App dabei nicht mitschicken.
        assertFalse(state(0, 1).writable || state(0, 1).files!!.editable)
        assertTrue(state(1, 1).writable); assertEquals("draft", state(1, 0).savedState)
    }

    @Test fun talksAndGrades() {
        val talks = EduCourse.talks(JSONObject("""{"conversations":[{"id":61,"name":"","unreadcount":1,"members":[{"id":90,"fullname":"Lena"}],"messages":[{"text":"<p>Hallo</p>","timecreated":5}]},{"id":62,"name":"Gruppe","unreadcount":null,"messages":[{"text":"x","timecreated":9}]}]}"""))
        assertEquals(listOf("Gruppe" to 0L, "Lena" to 1L), talks.map { it.name to it.unread })
        val lines = EduCourse.lines(JSONObject("""{"members":[{"id":90,"fullname":"Lena"}],"messages":[{"id":2,"useridfrom":7,"text":"Ja","timecreated":6},{"id":1,"useridfrom":90,"text":"Hallo","timecreated":5}]}"""), 7)
        assertEquals(listOf(false to "Lena", true to ""), lines.map { it.mine to it.sender })
        assertEquals(mapOf(5L to "1,80"), EduCourse.gradeOverview(JSONObject("""{"grades":[{"courseid":5,"grade":"1,80"},{"courseid":6,"grade":"-"}]}""")))
        assertThrows(IllegalStateException::class.java) { EduCourse.talks(JSONObject("{}")) }
    }
}
