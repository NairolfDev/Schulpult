package dev.nairolf.schulpult.nativepreview

import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.nio.file.Files
import java.time.Instant
import java.time.LocalDate
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicInteger

/** WebUntis-Nachbau: Sitzungen laufen ab, einzelne Bereiche sind gesperrt oder fallen aus. Kein Netz, keine echten Daten. */
private class FakeUntis : SchoolHttp {
    val logins = AtomicInteger()
    val calls = CopyOnWriteArrayList<String>()
    @Volatile var valid = ""
    @Volatile var rejectLogin = false
    @Volatile var offline = false
    @Volatile var restStatus = 200
    @Volatile var inbox = """{"incomingMessages":[]}"""

    private fun ok(text: String, cookie: String? = null) = HttpResult(200, text, listOfNotNull(cookie))
    override fun send(url: String, body: String?, contentType: String?, headers: Map<String, String>, singleSend: Boolean): HttpResult {
        if (offline) throw java.io.IOException("offline")
        val method = body?.takeIf { it.startsWith("{") }?.let { JSONObject(it).optString("method") }.orEmpty()
        calls += method.ifEmpty { url.substringAfter("/WebUntis/api/").substringBefore('?') }
        if (method == "authenticate") {
            val number = logins.incrementAndGet()
            if (rejectLogin) return ok("""{"error":{"code":-8504}}""")
            Thread.sleep(30) // die anderen Anfragen sollen währenddessen ankommen
            valid = "JSESSIONID=s$number"
            return ok("""{"result":{"sessionId":"s$number","personId":7,"personType":5}}""", valid)
        }
        if (url.contains("/token/new")) return HttpResult(404, "", emptyList())
        val expired = headers["Cookie"] != valid
        if (method.isNotEmpty()) return ok(
            when {
                expired -> """{"error":{"code":-8520}}"""
                method == "getCurrentSchoolyear" -> """{"result":{"id":1,"startDate":20260907,"endDate":20270709}}"""
                method == "getTeachers" -> """{"error":{"code":-8509}}"""
                method == "getTimetable" -> JSONObject().put("result", JSONArray().put(JSONObject().put("id", 1)
                    .put("date", JSONObject(body!!).getJSONObject("params").getJSONObject("options").getInt("startDate")).put("startTime", 800).put("endTime", 850)
                    .put("su", JSONArray().put(JSONObject().put("name", "M" + JSONObject(body).getJSONObject("params").getJSONObject("options").getJSONObject("element").getInt("id")))))).toString()
                else -> """{"result":[]}"""
            },
        )
        if (expired) return HttpResult(401, "", emptyList())
        if (restStatus != 200) return HttpResult(restStatus, "", emptyList())
        return ok(when {
            url.contains("/messages/") -> """{"content":"Text ${url.substringAfterLast('/')}","attachments":[{"name":"a.pdf","downloadUrl":"https://x/?token=geheim"}]}"""
            url.contains("/messages") -> inbox
            url.contains("app/data") -> """{"accessToken":"geheim","user":{"id":7,"email":"geheim@x","person":{"displayName":"Kind Muster"}},"tenant":{"displayName":"Demo Schule"}}"""
            url.contains("pageconfig") -> """{"data":{"session":"geheim","elements":[{"name":"5A","classteacher":{"displayname":"Frau Huber"}}]}}"""
            else -> "[]"
        })
    }
}

class SchoolSessionTest {
    private val account = Credentials("https://demo.example", "Demo", "kind", "geheim")
    private val http = FakeUntis()
    private var now = Instant.parse("2026-12-21T08:00:00Z")
    private val monday = LocalDate.of(2026, 12, 21)
    private val root = Files.createTempDirectory("session").toFile()
    private fun store() = SchoolStore(FileStorage(root), { now })
    private fun session(store: SchoolStore = store(), who: Credentials = account) = SchoolSession(who, true, store, SchoolRepository(who, http)) { it }

    @Test fun severalExpiredRequestsShareOneLoginAndAllContinue() = runBlocking {
        val repository = SchoolRepository(account, http)
        repository.login()
        http.valid = "abgelaufen"
        val parts = listOf(SchoolPart.MESSAGES, SchoolPart.GRID, SchoolPart.HOLIDAYS, SchoolPart.ROOMS)
        assertEquals(4, parts.map { async { repository.part(it, monday) } }.awaitAll().size)
        assertEquals(2, http.logins.get())
    }

    @Test fun rejectedLoginIsTriedOnlyOnceUntilTheUserAsks() = runBlocking {
        http.rejectLogin = true
        val session = session()
        session.update(monday, today = monday)
        assertEquals(1, http.logins.get())
        assertTrue(session.repository.loginRejected)
        session.update(monday, force = true, today = monday)
        assertEquals(1, http.logins.get())
        http.rejectLogin = false
        session.repository.retryLogin()
        assertNull(session.week(monday, force = true).failure)
    }

    @Test fun oneMissingPartDoesNotStopTheOthers() = runBlocking {
        val session = session()
        assertEquals(LoadFailure.FORBIDDEN, session.part(SchoolPart.TEACHERS).failure)
        assertEquals(LoadState.CONTENT, session.part(SchoolPart.ROOMS).state)
        http.restStatus = 403
        session.update(monday, today = monday)
        assertEquals(LoadFailure.FORBIDDEN, session.store.state(session.scope, SchoolPart.HOMEWORK.key).value.failure)
        assertNotNull(session.lessons(monday))
    }

    @Test fun networkFailureKeepsTheSavedStateAndItsTime() = runBlocking {
        val session = session()
        session.update(monday, today = monday)
        val at = now
        now = now.plusSeconds(3600)
        http.offline = true
        session.update(monday, today = monday)
        assertEquals(at, session.lessons(monday)!!.second)
        assertEquals(LoadState.CONTENT_STALE, session.store.state(session.scope, SchoolPart.MESSAGES.key).value.state)
        // Nach einem Neustart ohne Netz ist alles sofort wieder da.
        assertEquals(1, session(store()).lessons(monday)!!.first.size)
    }

    @Test fun startLoadsEachPartOnceAndPrefetchStoresTheWeeksAhead() = runBlocking {
        val session = session()
        session.update(monday, today = monday)
        assertEquals(1, http.calls.count { it == "classreg/absences/students" })
        session.prefetch(monday)
        (-1L..4L).forEach { assertNotNull("Woche $it", session.lessons(monday.plusWeeks(it))) }
        assertNull(session.lessons(monday.plusWeeks(5)))
        val before = http.calls.size
        session.update(monday, today = monday)
        session.prefetch(monday)
        assertEquals("Frisches wird nicht noch einmal geladen", emptyList<String>(), http.calls.drop(before))
    }

    @Test fun plansOfOthersAndProfilesNeverMix() = runBlocking {
        val store = store()
        val session = session(store)
        val a = SchoolEntity(3, "A", "", 2); val b = SchoolEntity(4, "B", "", 2)
        listOf(a, b).map { async { session.foreignWeek(it, monday) } }.awaitAll()
        fun subject(e: SchoolEntity) = LessonJson.decode(store.peek(session.scope, session.foreignKey(e, monday))!!.json).single().subject
        assertEquals("M3", subject(a)); assertEquals("M4", subject(b))
        val other = session(store, Credentials("https://demo.example", "Demo", "geschwister", "x"))
        assertNull(other.lessons(monday))
        session.week(monday)
        assertNull(other.lessons(monday))
        store.clear(other.scope)
        assertNotNull(session.lessons(monday))
    }

    @Test fun messageTextIsSavedUnderItsIdWithoutAddressesAndMarksTheInbox() = runBlocking {
        http.inbox = """{"incomingMessages":[{"id":11,"subject":"A","isMessageRead":false}],"readConfirmationMessages":[{"id":12,"subject":"B","isMessageRead":false}]}"""
        val session = session()
        session.part(SchoolPart.MESSAGES)
        assertFalse("Texte lädt erst das Öffnen, denn das markiert als gelesen", http.calls.any { it.contains("messages/") })
        session.message(11)
        val saved = session.store.peek(session.scope, session.messageKey(11))!!.json
        assertEquals(NativeMessages.Detail("Text 11", listOf("a.pdf")), NativeMessages.detail(JSONObject(saved)))
        assertFalse(saved.contains("token"))
        assertNull(session.store.peek(session.scope, session.messageKey(12)))
        val unread = NativeMessages.rows(session.items(SchoolPart.MESSAGES)).associate { it.id to it.unread }
        assertEquals(mapOf(11L to false, 12L to true), unread)
    }

    @Test fun nothingOfTheAccountIsWrittenToTheCache() = runBlocking {
        val session = session()
        session.update(monday, today = monday)
        session.prefetch(monday)
        val basis = ModuleSnapshots.read(session.store, session.scope, "absence_calendar")!!.getJSONArray("items").getJSONObject(0)
        assertEquals(NativeProfileDetails.Details("Kind Muster", "Demo Schule", "5A", "Frau Huber"), NativeProfileDetails.from(basis.getJSONObject("appData"), basis.getJSONObject("pageConfig")))
        val files = root.walkTopDown().filter { it.isFile }.toList()
        assertTrue(files.isNotEmpty())
        files.forEach { assertFalse(it.readText().contains("geheim") || it.readText().contains("JSESSIONID")) }
    }
}
