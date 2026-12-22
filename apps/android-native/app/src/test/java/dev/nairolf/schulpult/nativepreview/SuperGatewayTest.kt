package dev.nairolf.schulpult.nativepreview

import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.net.URLDecoder
import java.nio.file.Files
import java.time.Instant
import java.time.LocalDate
import java.util.concurrent.CopyOnWriteArrayList

/** WebUntis, Eduvidual und ein fremder Speicher in einem Nachbau; merkt sich jeden Aufruf mit Kopfzeilen. */
private class FakeSchool : SchoolHttp {
    class Call(val url: String, val body: String, val headers: Map<String, String>, val single: Boolean) {
        val form get() = body.split('&').associate { URLDecoder.decode(it.substringBefore('='), "UTF-8") to URLDecoder.decode(it.substringAfter('=', ""), "UTF-8") }
        val function get() = form["wsfunction"].orEmpty()
    }
    val calls = CopyOnWriteArrayList<Call>()
    var functions = listOf("core_course_get_contents", "mod_choice_submit_choice_response", "core_message_get_unread_conversations_count", EduResource.TICK)
    var status = 200
    /** Antwort auf den nächsten Aufruf der Funktion oder des Pfads; `Exception` wird geworfen. */
    val answers = HashMap<String, Any>()
    var tokenValid = true
    private var cookie = 0

    override fun send(url: String, body: String?, contentType: String?, headers: Map<String, String>, singleSend: Boolean): HttpResult {
        val call = Call(url, body.orEmpty(), headers, singleSend)
        calls += call
        if (url.contains("speicher.example")) return HttpResult(200, "datei", emptyList())
        if (url.contains("eduvidual.at")) return edu(call)
        if (url.contains("jsonrpc")) {
            val method = JSONObject(body!!).getString("method")
            if (method == "authenticate") return HttpResult(200, """{"result":{"sessionId":"s","personId":7,"personType":5}}""", listOf("JSESSIONID=s${++cookie}"))
            return HttpResult(200, """{"error":{"code":-8509}}""", emptyList())
        }
        if (url.contains("token/new")) return HttpResult(200, "bearer", emptyList())
        return answer(url.substringAfter("/WebUntis/api/").substringBefore('?'), url.contains("messages/status")) { HttpResult(status, if (status == 200) "{}" else "", emptyList()) }
    }
    private fun answer(key: String, quiet: Boolean = false, other: () -> HttpResult): HttpResult = when (val a = answers[key].takeUnless { quiet }) {
        null -> if (quiet) HttpResult(200, "{}", emptyList()) else other()
        is Exception -> throw a
        is Int -> HttpResult(a, "", emptyList())
        else -> HttpResult(200, a.toString(), emptyList())
    }
    private fun edu(call: Call): HttpResult {
        if (call.url.contains("login/token.php")) return HttpResult(200, """{"token":"tok1"}""", emptyList())
        if (!tokenValid) return HttpResult(200, """{"exception":"x","errorcode":"invalidtoken","message":"weg"}""", emptyList())
        if (call.function == "core_webservice_get_site_info") return HttpResult(200, JSONObject().put("userid", 77).put("username", "max").put("functions", functions.map { JSONObject().put("name", it) }).toString(), emptyList())
        return answer(call.function) { HttpResult(200, "{}", emptyList()) }
    }
}

class SuperGatewayTest {
    private val http = FakeSchool()
    private val account = Credentials("https://demo.example", "Demo", "kind", "geheim")
    private val repository = SchoolRepository(account, http)
    private fun sent(part: String) = http.calls.filter { it.url.contains(part) || it.function == part }
    private suspend inline fun <reified T : Throwable> fails(block: () -> Unit): T = try { block(); throw AssertionError("kein Fehler") } catch (e: Throwable) { if (e is T) e else throw e }

    @Test fun onlyListedFunctionsAreCalledAndErrorsKeepTheirMeaning() = runBlocking {
        repository.eduConnect("max", "pw")
        fails<EduvidualUnavailable> { repository.eduGet("mod_wiki_get_subwiki_pages") }
        fails<EduvidualUnavailable> { repository.eduPost("mod_quiz_start_attempt", emptyMap()) }
        assertTrue(sent("mod_wiki_get_subwiki_pages").isEmpty() && sent("mod_quiz_start_attempt").isEmpty())
        http.answers["core_message_get_unread_conversations_count"] = "3"
        assertEquals(3, repository.eduGet("core_message_get_unread_conversations_count"))
        http.answers["core_course_get_contents"] = """{"exception":"e","errorcode":"requireloginerror","message":"nein"}"""
        fails<EduvidualUnavailable> { repository.eduGet("core_course_get_contents") }
        http.answers["core_course_get_contents"] = """{"exception":"e","errorcode":"andererfehler","message":"Grund"}"""
        assertEquals("andererfehler" to "Grund", fails<MoodleError> { repository.eduGet("core_course_get_contents") }.let { it.code to it.detail })
    }

    @Test fun aWriteIsNeverRepeated() = runBlocking {
        repository.eduConnect("max", "pw")
        val vote = "mod_choice_submit_choice_response"
        http.answers[vote] = java.io.IOException()
        fails<EduWriteUncertain> { repository.eduPost(vote, mapOf("choiceid" to "4", "responses[0]" to "1")) }
        assertEquals(1, sent(vote).size); assertTrue(sent(vote).single().single); assertEquals("1", sent(vote).single().form["responses[0]"])
        http.answers[vote] = """{"exception":"e","errorcode":"choicefull","message":"Voll"}"""
        fails<MoodleError> { repository.eduPost(vote, emptyMap()) }
        http.tokenValid = false
        assertEquals("invalidtoken", fails<MoodleError> { repository.eduPost(vote, emptyMap()) }.code)
        assertEquals(3, sent(vote).size)
        // Abgelaufen heißt nicht ausgeführt: Der nächste Aufruf bekommt einen neuen Zugang.
        http.tokenValid = true; http.answers[vote] = """{"answers":[],"warnings":[]}"""
        repository.eduPost(vote, emptyMap()); assertEquals(2, sent("login/token.php").size)
    }

    @Test fun browserSignInUsesTheTokenAndNeverAPassword() = runBlocking {
        assertEquals("max", repository.eduLoginToken("tok0000"))
        assertTrue(sent("login/token.php").isEmpty()); assertEquals("tok0000", sent("core_webservice_get_site_info").single().form["wstoken"])
        http.tokenValid = false
        fails<LoginRejected> { repository.eduGet("core_course_get_contents") }
        val before = http.calls.size
        fails<LoginRejected> { repository.eduGet("core_course_get_contents") }
        assertTrue(http.calls.drop(before).none { it.url.contains("login/token.php") })
    }

    @Test fun missingAreasAreForbiddenAndNetworkErrorsAreNot() = runBlocking {
        for (answer in listOf<Any>(403, 404, 401, "<!doctype html><title>Login</title>")) {
            http.answers["public/officehours/classes"] = answer
            fails<SchoolForbidden> { repository.untisGet("public/officehours/classes") }
        }
        http.answers["public/officehours/classes"] = java.io.IOException()
        fails<java.io.IOException> { repository.untisGet("public/officehours/classes") }
        http.answers["public/officehours/classes"] = 500
        assertFalse(fails<IllegalStateException> { repository.untisGet("public/officehours/classes") } is SchoolForbidden)
    }

    @Test fun messagesAreSentOnceAsMultipart() = runBlocking {
        val body = UntisExtras.sendBody("Frage", "Wann?", listOf(5))
        repository.untisPost(UntisExtras.SEND_PATH, body, listOf(EduFileAdd("a.txt", "abc".toByteArray())))
        val call = sent("v2/messages/users").single()
        assertTrue(call.single && call.body.contains("name=\"request\"") && call.body.contains(body.toString()) && call.body.contains("filename=\"a.txt\""))
        assertEquals("Bearer bearer", call.headers["Authorization"])
        http.answers["rest/view/v2/messages/11/reply"] = java.io.IOException()
        fails<EduWriteUncertain> { repository.untisPost(UntisExtras.replyPath(11), UntisExtras.replyBody("A", "B")) }
        assertEquals(1, sent("messages/11/reply").size)
        http.answers["rest/view/v2/messages/11/reply"] = 403
        fails<SchoolForbidden> { repository.untisPost(UntisExtras.replyPath(11), UntisExtras.replyBody("A", "B")) }
        http.answers["rest/view/v2/messages/11/reply"] = 400
        assertFalse(fails<IllegalStateException> { repository.untisPost(UntisExtras.replyPath(11), UntisExtras.replyBody("A", "B")) } is EduWriteUncertain)
    }

    @Test fun attachmentsNeverSendTheSessionToAForeignHost() = runBlocking {
        http.answers["rest/view/v1/messages/ab-1/attachmentstorageurl"] = """{"downloadUrl":"https://speicher.example/datei?sig=1","additionalHeaders":[{"key":"x-demo","value":"1"},{"key":"Cookie","value":"boese"}]}"""
        val out = ByteArrayOutputStream()
        repository.untisAttachment("ab-1", out)
        assertEquals("datei", out.toString()); assertEquals(mapOf("x-demo" to "1"), sent("speicher.example").single().headers)
        val before = http.calls.size
        fails<IllegalArgumentException> { repository.untisAttachment("../../x", out) }
        http.answers["rest/view/v1/messages/ab-2/attachmentstorageurl"] = """{"downloadUrl":"http://speicher.example/x"}"""
        fails<SchoolForbidden> { repository.untisAttachment("ab-2", out) }
        assertTrue(http.calls.drop(before).none { it.url.contains("speicher.example") })
    }

    @Test fun classRegisterFallsBackToTheSecondWay() = runBlocking {
        http.answers["classreg/classregevents"] = """{"data":{"classRegEvents":[{"id":1,"date":20261214,"text":"Heft vergessen"}]}}"""
        assertTrue(repository.part(SchoolPart.CLASSREG, LocalDate.of(2026, 12, 21)).contains("Heft vergessen"))
        assertTrue(sent("classregevents").single().url.contains("studentId=7"))
    }

    /** Ein verbotener Bereich nimmt keinem anderen etwas weg, und der gespeicherte Stand hat nie ein Token. */
    @Test fun resourcesAreStoredWithoutTokenAndForbiddenStaysLocal() = runBlocking {
        val root = Files.createTempDirectory("super").toFile()
        val store = SchoolStore(FileStorage(root), { Instant.parse("2026-12-21T08:00:00Z") })
        val session = SchoolSession(account, true, store, repository) { it }
        http.answers["public/officehours/classes"] = "<html>"
        assertEquals(LoadFailure.FORBIDDEN, session.untisResource(UntisResource.officeClasses).failure)
        http.answers["rest/view/v1/messages/permissions"] = """{"recipientOptions":["TEACHER"]}"""
        assertNull(session.untisResource(UntisResource.permissions).failure)
        http.answers["public/officehours/hours"] = java.io.IOException()
        assertEquals(LoadFailure.NETWORK, session.untisResource(UntisResource.officeHours(7, "20261214")).failure)
        assertTrue(root.walkTopDown().filter { it.isFile }.none { it.readText().contains("bearer") })
    }
}
