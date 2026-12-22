package dev.nairolf.schulpult.nativepreview

import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

/** Formate im Zwischenspeicher, Übernahme aus 5.0.1 und Dateien offline. */
class CacheDataTest {
    private fun fixture(name: String) = JSONObject(listOf("../../spec/fixtures", "../../../spec/fixtures", "spec/fixtures").map { File(it, name) }.first { it.isFile }.readText(Charsets.UTF_8))
    private val account = Credentials("https://demo.example", "Demo", "kind", "x")
    private val at = Instant.parse("2026-12-20T10:00:00Z")
    private fun store() = SchoolStore(FileStorage(Files.createTempDirectory("store").toFile()), { at.plusSeconds(60) })

    @Test fun inboxContainsMessagesThatNeedConfirmation() {
        val shared = fixture("superschul.json").getJSONObject("untisMessages")
        val rows = NativeMessages.rows(ModuleParsers.messages(shared.getJSONObject("response").toString()))
        val expected = shared.getJSONArray("expected")
        assertEquals((0 until expected.length()).map { expected.getJSONObject(it).getLong("id") }, rows.map { it.id })
        assertEquals((0 until expected.length()).map { !expected.getJSONObject(it).getBoolean("read") }, rows.map { it.unread })
        assertNull("Unbekannte Antwort ist nie ein leerer Posteingang", ModuleParsers.messages("""{"error":"x"}"""))
        assertEquals(0, ModuleParsers.messages("""{"incomingMessages":[]}""")!!.length())
    }

    @Test fun deadlinesFollowTheSharedCases() {
        val shared = fixture("eduvidual_extras.json").getJSONObject("calendar")
        val rows = EduvidualActivities.deadlines(shared.getJSONObject("response"))
        val expected = shared.getJSONArray("expected")
        assertEquals((0 until expected.length()).map { i -> expected.getJSONArray(i).let { listOf(it.getString(1), it.getString(2), it.getString(3), it.getLong(4)) } },
            rows.map { listOf(it.title, it.kind, it.course, it.at.toEpochMilli()) })
        assertEquals(rows, EduvidualCodec.deadlines(EduvidualCodec.deadlines(rows) { it }))
    }

    @Test fun calendarAddsOnlyWhatTheCoursesDoNotKnow() {
        val later = at.plusSeconds(9000)
        val known = EduvidualItem(id = 20, title = "Aufsatz", at = later, module = 200)
        val calendar = listOf(
            EduDeadline(200, "assign", 5, "Deutsch", "Aufsatz ist fällig", later), EduDeadline(20, "assign", 5, "Deutsch", "Anders", later),
            EduDeadline(30, "quiz", 5, "Deutsch", "Test", later.minusSeconds(10)), EduDeadline(31, "quiz", 5, "Deutsch", "Vorbei", at.minusSeconds(1)),
        )
        // Abgegeben: nicht in der offenen Liste, darf über den Kalender aber nicht zurückkommen.
        assertEquals(listOf("Test"), WearExtras.withCalendar(emptyList(), calendar, { listOf(known) }, at).map { it.title })
    }

    @Test fun noOpenDeadlinesOnlyAfterASourceIsComplete() {
        val first = LoadState.FIRST_LOAD; val content = LoadState.CONTENT; val failed = LoadState.FAILED; val forbidden = LoadState.FORBIDDEN
        assertEquals(LoadState.CONTENT_STALE, WearExtras.deadlineState(LoadState.CONTENT_STALE, failed, null))
        assertEquals(first, WearExtras.deadlineState(failed, first, null))
        assertEquals("Kurse ohne Aufgaben reichen nicht", first, WearExtras.deadlineState(failed, content, listOf(content, first)))
        assertEquals(failed, WearExtras.deadlineState(forbidden, content, listOf(content, failed)))
        assertEquals(content, WearExtras.deadlineState(forbidden, content, listOf(content, forbidden)))
        assertEquals(forbidden, WearExtras.deadlineState(forbidden, content, listOf(forbidden)))
        assertEquals("Keine Kurse", content, WearExtras.deadlineState(failed, content, emptyList()))
    }

    @Test fun eduvidualCacheNeverHoldsTokens() {
        val token = "0123456789abcdef"
        val item = EduvidualItem(id = 1, title = "Blatt https://www.eduvidual.at/x?token=$token", description = "wstoken=$token", files = listOf("a.pdf"),
            module = 4, fileUrl = "https://www.eduvidual.at/webservice/pluginfile.php/1/a.pdf?forcedownload=1&token=$token", size = 5, fileName = "a.pdf")
        val saved = EduvidualCodec.page(EduActivityPage(listOf(item), setOf(1L)), EduvidualCodec::withoutAddresses)
        assertFalse(saved, saved.contains(token))
        val back = EduvidualCodec.page(saved)
        assertEquals("https://www.eduvidual.at/webservice/pluginfile.php/1/a.pdf", back.items.single().fileUrl)
        assertEquals(setOf(1L), back.actionIds)
        val old = """[{"id":3,"title":"Alt","description":"","author":"","state":"","grade":"","files":[]}]"""
        assertEquals("Liste aus 5.0.1", "Alt", EduvidualCodec.page(old).items.single().title)
    }

    @Test fun dataOfVersion501IsTakenOverWithItsTime() {
        val scope = account.scopeId()
        val lesson = Lesson(1, 20261221, 800, 850, "M", "R1", "HUB", "Mathematik", "normal")
        val rows = mutableMapOf<String, String>()
        WeeklyTimetableCache(object : WeeklyTimetableCache.Storage {
            override fun read(key: String) = rows[key]
            override fun write(key: String, value: String) { rows[key] = value }
            override fun removePrefix(prefix: String) { rows.keys.removeAll { it.startsWith(prefix) } }
        }).save(account, LocalDate.of(2026, 12, 21), listOf(lesson), at)
        fun module(items: String) = """{"at":"$at","items":$items}"""
        val modules = mapOf("active" to scope, "activeProfile" to "p", "$scope:exams" to module("""[{"id":5}]"""), "$scope:absences" to module("""[{"id":1}]"""),
            "$scope:absence_ledger" to module("""[{"id":1},{"id":2}]"""), "$scope:absence_calendar" to module("""[{"year":{"id":9},"grid":[],"holidays":null,"appData":{"token":"alt","tenant":{"name":"Demo Schule"}}}]"""), "$scope:homework" to "kaputt")
        val store = store()
        LegacyCache.adopt(store, rows + ("$scope:2026-12-28" to "kaputt"), modules)
        val session = SchoolSession(account, true, store, SchoolRepository(account)) { it }
        assertEquals(listOf(lesson) to at, session.lessons(LocalDate.of(2026, 12, 21)))
        assertNull(session.lessons(LocalDate.of(2026, 12, 28)))
        assertEquals(5, session.items(SchoolPart.EXAMS)!!.getJSONObject(0).getInt("id"))
        assertEquals("Das ganze Schuljahr hat Vorrang", 2, session.items(SchoolPart.ABSENCES)!!.length())
        assertEquals(9, ModuleSnapshots.read(store, scope, "absence_calendar")!!.getJSONArray("items").getJSONObject(0).getJSONObject("year").getInt("id"))
        assertNull(store.peek(scope, SchoolPart.HOLIDAYS.key))
        assertFalse(store.peek(scope, SchoolPart.APP_DATA.key)!!.json.contains("alt"))
        assertTrue(store.peek(scope, SchoolPart.APP_DATA.key)!!.json.contains("Demo Schule"))
        assertNull(store.peek(scope, SchoolPart.HOMEWORK.key))
    }

    @Test fun offlineFilesAreReplacedWhenChangedAndRespectTheLimit() = runBlocking {
        val root = Files.createTempDirectory("files").toFile()
        val files = OfflineFiles(root, account)
        fun item(id: Long, size: Long = 10, day: Long = id) = EduvidualItem(id = id, title = "T$id", at = at.plusSeconds(day * 86400), fileUrl = "https://www.eduvidual.at/pluginfile.php/$id", size = size, fileName = "b.pdf")
        val saved = files.save(item(1)) { it.write(ByteArray(10)) }
        assertEquals(saved, files.find(item(1)))
        assertNull("Neue Fassung der Lehrkraft", files.find(item(1, day = 9)))
        assertTrue(runCatching { files.save(item(2)) { it.write(1); error("Abbruch") } }.isFailure)
        assertFalse(files.saved(item(2)))
        assertEquals(10, files.bytes())
        // Neueste zuerst, nur bis zur Grenze, Vorhandenes nicht noch einmal.
        assertEquals(listOf(4L, 3L), OfflineFiles.plan(listOf(item(1), item(2), item(3), item(4), item(5, size = 0)), files::saved, files.bytes(), 35).map { it.id })
        saved.setLastModified(1000)
        val second = files.save(item(3)) { it.write(ByteArray(10)) }
        val part = saved.parentFile!!.parentFile!!.parentFile!!.resolve("laeuft.part").apply { writeBytes(ByteArray(3)); setLastModified(1) }
        files.trim(10, keep = second)
        assertTrue("Laufendes Laden bleibt unberührt", part.exists())
        part.delete()
        assertFalse(saved.exists()); assertTrue(second.exists())
        OfflineFiles(root, Credentials("https://demo.example", "Demo", "andere", "x")).clear()
        assertTrue(second.exists())
    }

    @Test fun widgetShowsLocalTime() {
        val zone = ZoneId.of("Europe/Vienna")
        val utc = PlatformHooks.widgetTime("2026-12-21T07:30:00Z", Locale.GERMANY, zone)
        assertTrue(utc, utc!!.contains("08:30"))
        assertTrue(PlatformHooks.widgetTime("2026-12-21T08:30:00", Locale.GERMANY, zone)!!.contains("08:30"))
        assertNull(PlatformHooks.widgetTime("", Locale.GERMANY, zone))
    }

    @Test fun standIsTheSavedTimeWithTheDateOnOtherDays() {
        val zone = ZoneId.of("Europe/Vienna")
        assertEquals("Stand 11:00", standText(at, Copy(false), at.plusSeconds(3600), zone))
        assertEquals("Stand 20.12.26, 11:00", standText(at, Copy(false), at.plusSeconds(86400), zone))
        assertNull(standText(null, Copy(false)))
    }
}
