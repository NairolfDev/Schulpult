package dev.nairolf.schulpult.nativepreview.wear

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

class WearPayloadTest {
    private val zone = ZoneId.of("Europe/Vienna")
    private fun fixture(): JSONObject = JSONObject(generateSequence(File(requireNotNull(System.getProperty("user.dir"))).absoluteFile) { it.parentFile }.map { File(it, "spec/fixtures/watch_payload.json") }.first { it.isFile }.readText())

    @Test fun sharedFixtureCoversBoundaryAndCancellation() {
        val data = fixture()
        val payload = WearPayload.parse(data.getJSONObject("payload").toString(), zone)!!
        val cases = data.getJSONArray("cases")
        for (i in 0 until cases.length()) {
            val row = cases.getJSONObject(i)
            val at = LocalDateTime.parse(row.getString("at")).atZone(zone).toInstant().toEpochMilli()
            val state = payload.at(at)
            val current = if (row.isNull("current")) null else row.getString("current")
            val next = if (row.isNull("next")) null else row.getString("next")
            assertEquals(current, state.current?.subject)
            assertEquals(next, state.next?.subject)
        }
        assertEquals(3, payload.lessons.size)
    }

    @Test fun rejectsUnknownVersionAndMalformedData() {
        assertNull(WearPayload.parse("""{"v":2,"at":"2026-11-25T07:45","days":[]}""", zone))
        assertNull(WearPayload.parse("""{"v":1,"at":"broken","days":[]}""", zone))
        assertNull(WearPayload.parse("""{"v":1,"at":"2026-11-25T07:45"}""", zone))
        assertNull(WearPayload.parse("""{"v":1,"at":"2026-11-25T07:45","days":[{"date":"2026-11-25","lessons":[{"s":"2026-11-25T09:00","e":"2026-11-25T08:00"}]}]}""", zone))
    }

    @Test fun statusIsTheSameForEverySurface() {
        val fresh = WearPayload.parse("""{"v":1,"at":"2026-11-25T08:00","lang":"de","days":[]}""", zone)!!
        val at = LocalDateTime.parse("2026-11-25T09:00").atZone(zone).toInstant().toEpochMilli()
        assertEquals(WearStatus.CURRENT, fresh.status(at))
        assertEquals(WearStatus.STALE, fresh.status(at + 37 * 3_600_000L))
        val off = WearPayload.parse("""{"v":1,"at":"2026-11-25T08:00","lang":"en","days":[],"off":1}""", zone)!!
        assertTrue(off.transferOff)
        assertEquals(WearStatus.TRANSFER_OFF, off.status(at))
        assertNull(off.texts.note(WearStatus.CURRENT))
        assertEquals("Transfer is turned off on the phone.", off.texts.note(WearStatus.TRANSFER_OFF))
        assertEquals("Übertragung am Handy ausgeschaltet.", fresh.texts.note(WearStatus.TRANSFER_OFF))
        assertEquals(fresh.texts.stale, fresh.texts.note(WearStatus.STALE))
    }

    @Test fun olderDataReplacesOnlyTheTransferOffMarker() {
        fun payload(at: String, extra: String = "") = WearPayload.parse("""{"v":1,"at":"$at","days":[]$extra}""", zone)!!
        val current = payload("2026-11-25T08:00")
        assertFalse(WearPayload.accepts(current, payload("2026-11-25T07:00")))
        assertTrue(WearPayload.accepts(current, payload("2026-11-25T08:00")))
        assertTrue(WearPayload.accepts(null, current))
        val off = payload("2026-11-25T10:00", ""","off":1""")
        assertTrue(WearPayload.accepts(off, payload("2026-11-25T07:00")))
    }

    @Test fun emptyPayloadCanClearTheWatch() {
        val payload = WearPayload.parse("""{"v":1,"at":"2026-11-25T08:00","lang":"en","days":[]}""", zone)!!
        assertTrue(payload.lessons.isEmpty())
        assertEquals("en", payload.language)
    }

    @Test fun displaysDatedSchoolItemsAndLessonProgressFromTheV1Payload() {
        val data = fixture().getJSONObject("payload")
            .put("exam", JSONObject().put("date", "2026-11-26").put("sub", "DBI").put("title", "Test"))
            .put("due", JSONObject().put("date", "2026-11-27").put("sub", "DBI"))
            .put("abs", JSONObject().put("h", 12).put("max", 32))
        val payload = WearPayload.parse(data.toString(), zone)!!
        assertEquals(WearExam(LocalDate.of(2026, 11, 26), "DBI", "Test"), payload.exam)
        assertEquals(LocalDate.of(2026, 11, 27), payload.deadline?.day)
        assertEquals(WearAbsence(12, 32), payload.absence)
        val first = payload.lessons.first()
        assertEquals(0.5f, first.progressAt(first.start + (first.end - first.start) / 2), 0.001f)
        assertEquals(1f, first.progressAt(first.end + 1), 0.001f)
        data.put("abs", JSONObject().put("h", -1))
        assertNull(WearPayload.parse(data.toString(), zone)?.absence)
        assertEquals(first.start, WearPayload.parse(data.toString(), zone)?.lessons?.first()?.start)
    }

    private val noon = LocalDateTime.parse("2026-11-25T12:00").atZone(zone).toInstant().toEpochMilli()
    private val hour = 3_600_000L
    private fun snap(extra: String = "", lessons: String = "", at: String = "2026-11-25T08:00") =
        WearPayload.parse("""{"v":1,"at":"$at","lang":"de","days":[{"date":"2026-11-25","lessons":[$lessons]}]$extra}""", zone)!!
    private val lesson = """{"s":"2026-11-25T13:00","e":"2026-11-25T13:50","sub":"M","name":"Mathe"}"""

    @Test fun statusCoversCurrentEmptyStaleAndOfflineData() {
        val full = snap(lessons = lesson)
        assertEquals(WearStatus.CURRENT, full.status(noon))
        assertEquals(WearStatus.CURRENT, full.status(noon, true))
        assertEquals(WearStatus.CURRENT, full.status(noon, null))
        assertEquals(WearStatus.PHONE_OFFLINE, full.status(noon, false))
        assertEquals(WearStatus.STALE, full.status(noon + 40 * hour, true))
        assertEquals(WearStatus.PHONE_OFFLINE, full.status(noon + 40 * hour, false))
        assertTrue(snap().isCleared)
        assertFalse(snap(lessons = lesson).isCleared)
        assertEquals(WearStatus.TRANSFER_OFF, snap(""","off":1""").status(noon, false))
        assertFalse(snap(""","exam":{"date":"2026-11-30","sub":"M"}""").isCleared)
    }

    @Test fun notesAndBadgesFollowTheStatusInBothLanguages() {
        val de = WearTexts("de")
        val en = WearTexts("en")
        for (status in WearStatus.values()) {
            assertEquals(status == WearStatus.CURRENT, de.note(status) == null)
            assertEquals(status == WearStatus.CURRENT, de.badge(status) == null)
        }
        assertEquals("Handy nicht verbunden. Gespeicherter Stand.", de.note(WearStatus.PHONE_OFFLINE))
        assertEquals("Phone not connected. Saved snapshot.", en.note(WearStatus.PHONE_OFFLINE))
        assertEquals("Phone offline", en.badge(WearStatus.PHONE_OFFLINE))
    }

    @Test fun lessonStateIsTheSameForCurrentAndStaleData() {
        val full = snap(lessons = lesson)
        val at = LocalDateTime.parse("2026-11-25T13:10").atZone(zone).toInstant().toEpochMilli()
        assertEquals("M", full.at(at).current?.subject)
        assertNull(snap().at(at).current)
        assertNull(snap().at(at).next)
    }

    @Test fun signOutMarkerReplacesOldDataButOlderMarkerDoesNot() {
        val old = snap(lessons = lesson, at = "2026-11-25T08:00")
        val marker = snap(at = "2026-11-25T09:00")
        assertTrue(WearPayload.accepts(old, marker))
        assertTrue(marker.isCleared)
        assertFalse(WearPayload.accepts(marker, snap(lessons = lesson, at = "2026-11-25T07:00")))
        assertTrue(WearPayload.accepts(marker, snap(lessons = lesson, at = "2026-11-25T10:00")))
    }

    @Test fun signOutMarkerIsRecognisedAndOldPayloadsStayValid() {
        val out = snap(""","out":1""")
        assertTrue(out.signedOut); assertTrue(out.isCleared)
        // a marker beats leftover data, an old payload without the field is not signed out
        assertTrue(snap(lessons = lesson, extra = ""","out":1""").isCleared)
        assertFalse(snap(lessons = lesson).signedOut)
        assertFalse(snap(lessons = lesson).isCleared)
        assertTrue(snap().isCleared && !snap().signedOut)
    }

    @Test fun nullJsonFieldsAndColorValuesAreSafelySanitized() {
        val raw = """
            {
              "v": 1,
              "at": "2026-11-25T07:42",
              "lang": "de",
              "profile": null,
              "days": [
                {
                  "date": "2026-11-25",
                  "lessons": [
                    { "s": "2026-11-25T08:00", "e": "2026-11-25T08:50", "sub": "M", "name": null, "room": null, "teacher": null, "st": null, "c": null },
                    { "s": "2026-11-25T09:00", "e": "2026-11-25T09:50", "sub": "D", "room": "E12", "st": "normal", "c": 2450411 },
                    { "s": "2026-11-25T10:00", "e": "2026-11-25T10:50", "sub": "E", "room": "E14", "st": "normal", "c": "bad" }
                  ]
                }
              ]
            }
        """.trimIndent()
        val payload = WearPayload.parse(raw, zone)!!
        assertEquals("", payload.profile)
        assertEquals("", payload.lessons[0].name)
        assertEquals("", payload.lessons[0].room)
        assertEquals("", payload.lessons[0].teacher)
        assertEquals("normal", payload.lessons[0].state)
        assertNull(payload.lessons[0].color)
        assertEquals(0xFF2563EB.toInt(), payload.lessons[1].color)
        assertNull(payload.lessons[2].color)
    }

    @Test fun lookIsOptionalAndUnknownValuesMeanTheDefault() {
        assertEquals(Look.LINIE, snap(lessons = lesson).look) // Nachricht eines älteren Handys
        assertEquals(Look.HEFT, snap(""","look":"heft"""", lesson).look)
        for (bad in listOf("\"purple\"", "null", "3", "{}")) {
            val payload = snap(""","look":$bad""", lesson)
            assertEquals(bad, Look.LINIE, payload.look)
            assertEquals(1, payload.lessons.size)
        }
        // Derselbe Stand mit neuem Look muss ankommen, auch bei gleichem Zeitpunkt.
        assertTrue(WearPayload.accepts(snap(lessons = lesson), snap(""","look":"block"""", lesson)))
    }

    @Test fun headlineIsNeverEmptyOrNegative() {
        val payload = snap(lessons = lesson)
        val start = payload.lessons.first().start
        assertEquals("60 min", payload.headline(start - hour))
        assertEquals("2:05 h", payload.headline(start - 125 * 60_000L))
        assertEquals("1 min", payload.headline(start - 1))
        assertEquals("50 min", payload.headline(start))
        assertEquals("1 min", payload.headline(start + 50 * 60_000L - 1))
        val after = start + 50 * 60_000L
        assertEquals("Frei", payload.headline(after)); assertEquals("Schluss für heute", payload.freeLine(after))
        assertEquals("Frei", payload.headline(start - 24 * hour)); assertEquals("Morgen, 13:00: M", payload.freeLine(start - 24 * hour))
        assertEquals("Frei", snap(""","exam":{"date":"2026-11-30","sub":"M"}""").headline(noon))
    }

    @Test fun simultaneousLessonsPreferTheOneThatTakesPlace() {
        val payload = snap(lessons = """{"s":"2026-11-25T13:00","e":"2026-11-25T13:50","sub":"D","st":"cancelled"},$lesson""")
        assertEquals("M", payload.at(payload.lessons.first().start).current?.subject)
        assertEquals("50 min", payload.headline(payload.lessons.first().start))
    }

    @Test fun nowBlockTextStaysReadableInEveryLook() {
        for (look in Look.entries) for (i in 0 until 60) {
            val (fill, on) = nowPair(watchColors(look), snap(lessons = lesson).lessons.first().copy(subject = "S$i"))
            assertTrue("$look S$i", contrast(fill, on) >= 4.5f && contrast(elapsedShade(fill, on), on) >= 4.5f)
        }
    }

    @Test fun profileIsParsedAndTrimmed() {
        val p = snap(extra = ""","profile":"  Muster-Gymnasium · 6B  """", lessons = lesson)
        assertEquals("Muster-Gymnasium · 6B", p.profile)
    }

    @Test fun subjectPaletteIsDeterministicAndContainsNoPurpleOrViolet() {
        val subjects = listOf("M", "AM", "D", "E", "PH", "CH", "INF", "DBI", "SYP", "GGP", "BSP", "BIU", "MU", "BE", "RK", "ETH")
        assertEquals(WearPayload.subjectColor("am"), WearPayload.subjectColor(" AM "))
        assertEquals(0xFF93C5FD.toInt(), WearPayload.subjectColor("  "))
        for (sub in subjects) {
            val argb = WearPayload.subjectColor(sub)
            val r = ((argb ushr 16) and 0xFF) / 255.0
            val g = ((argb ushr 8) and 0xFF) / 255.0
            val b = (argb and 0xFF) / 255.0
            val max = maxOf(r, g, b)
            val min = minOf(r, g, b)
            val d = max - min
            if (d > 0.01) {
                val hue = when (max) {
                    r -> ((g - b) / d + if (g < b) 6 else 0) * 60.0
                    g -> ((b - r) / d + 2) * 60.0
                    else -> ((r - g) / d + 4) * 60.0
                }
                assertFalse("Subject $sub mapped to purple/violet hue $hue", hue in 245.0..320.0)
            }
        }
    }

    @Test fun emptyDayMessageDistinguishesSchoolOverFromEmptyAndCleared() {
        val afterSchool = LocalDateTime.parse("2026-11-25T15:00").atZone(zone).toInstant().toEpochMilli()
        val withTodayLesson = snap(lessons = lesson)
        assertEquals("Schluss für heute", withTodayLesson.emptyDayMessage(afterSchool))
        val enAfterSchool = WearPayload.parse(
            """{"v":1,"at":"2026-11-25T08:00","lang":"en","days":[{"date":"2026-11-25","lessons":[$lesson]}]}""",
            zone,
        )!!
        assertEquals("Done for today", enAfterSchool.emptyDayMessage(afterSchool))

        val tomorrowOnly = WearPayload.parse(
            """{"v":1,"at":"2026-11-25T08:00","lang":"de","days":[{"date":"2026-11-26","lessons":[{"s":"2026-11-26T08:00","e":"2026-11-26T08:50","sub":"M"}]}]}""",
            zone,
        )!!
        assertEquals("Keine Stunden", tomorrowOnly.emptyDayMessage(noon))
        assertEquals("Öffne Schulpult am Handy.", snap().emptyDayMessage(noon))
        assertEquals("Öffne Schulpult am Handy.", snap(lessons = lesson, extra = ""","out":1""").emptyDayMessage(noon))
        assertEquals("Übertragung am Handy ausgeschaltet.", snap(""","off":1""").emptyDayMessage(noon))
    }

    @Test fun nextSummaryAndUpdatedLabelFormatSameDayAndFutureDays() {
        val raw = """
            {
              "v": 1,
              "at": "2026-11-25T07:42",
              "lang": "de",
              "days": [
                {
                  "date": "2026-11-25",
                  "lessons": [
                    { "s": "2026-11-25T08:00", "e": "2026-11-25T08:50", "sub": "M", "room": "E12", "teacher": "MAI" },
                    { "s": "2026-11-25T09:00", "e": "2026-11-25T09:50", "sub": "E", "room": "R3", "st": "cancelled" },
                    { "s": "2026-11-25T10:00", "e": "2026-11-25T10:50", "sub": "CH", "room": "Lab", "st": "exam" }
                  ]
                },
                {
                  "date": "2026-11-26",
                  "lessons": [
                    { "s": "2026-11-26T08:00", "e": "2026-11-26T08:50", "sub": "INF", "room": "E21" }
                  ]
                }
              ]
            }
        """.trimIndent()
        val payload = WearPayload.parse(raw, zone)!!
        val at0810 = LocalDateTime.parse("2026-11-25T08:10").atZone(zone).toInstant().toEpochMilli()
        val state0810 = payload.at(at0810)
        assertEquals("M", state0810.current?.subject)
        assertEquals("CH", state0810.next?.subject)
        assertEquals("Danach: CH · Lab · 10:00", payload.texts.thenLine(payload.nextSummary(state0810.next!!, at0810)))
        assertEquals("07:42", payload.updatedLabel(at0810))

        val at1010 = LocalDateTime.parse("2026-11-25T10:10").atZone(zone).toInstant().toEpochMilli()
        val state1010 = payload.at(at1010)
        assertEquals("CH", state1010.current?.subject)
        assertEquals("INF", state1010.next?.subject)
        assertEquals("INF · E21 · Morgen", payload.nextSummary(state1010.next!!, at1010))

        val nextDay = LocalDateTime.parse("2026-11-26T08:00").atZone(zone).toInstant().toEpochMilli()
        assertTrue(payload.updatedLabel(nextDay)!!.endsWith("07:42"))
        assertTrue(payload.updatedLabel(nextDay)!!.contains("25"))

        // Cancelled lesson still keeps hasLessonsToday true during cancelled slot
        val duringCancelled = LocalDateTime.parse("2026-11-25T09:15").atZone(zone).toInstant().toEpochMilli()
        assertNull(payload.at(duringCancelled).current)
        assertEquals("CH", payload.at(duringCancelled).next?.subject)
        assertTrue(payload.hasLessonsToday(duringCancelled))

        // Boundaries skip cancelled lesson 09:00 and 09:50
        val boundaries = payload.boundariesAfter(at0810, 10)
        assertEquals(5, boundaries.size) // 08:50, 10:00, 10:50, tomorrow 08:00, tomorrow 08:50
    }

    @Test fun textsFormatConciseLabelsInGermanAndEnglish() {
        val de = WearTexts("de")
        val en = WearTexts("en")
        assertEquals("Nächste Abgabe", de.nextDeadline)
        assertEquals("Next deadline", en.nextDeadline)
        assertEquals("in 45 min", de.inMinutes(45))
        assertEquals("in 1 h", de.inMinutes(60))
        assertEquals("in 1 h 15 min", en.inMinutes(75))
        assertEquals("noch 12 min", de.minutesLeft(12))
        assertEquals("12 min left", en.minutesLeft(12))
        assertEquals("Vom Handy · 07:42", de.fromPhone("07:42"))
        assertEquals("From phone · 07:42", en.fromPhone("07:42"))
        assertEquals("Alles entfällt", de.allCancelled)
        assertEquals("All cancelled", en.allCancelled)
    }

    @Test fun allCancelledTodayCoversDeEnMixedAndFutureDay() {
        val at0900 = LocalDateTime.parse("2026-11-25T09:00").atZone(zone).toInstant().toEpochMilli()
        val deAll = WearPayload.parse(
            """
            {
              "v": 1, "at": "2026-11-25T07:30", "lang": "de",
              "days": [{ "date": "2026-11-25", "lessons": [
                { "s": "2026-11-25T08:00", "e": "2026-11-25T08:50", "sub": "M", "st": "cancelled" },
                { "s": "2026-11-25T09:00", "e": "2026-11-25T09:50", "sub": "D", "st": "cancelled" }
              ]}]
            }
            """.trimIndent(),
            zone,
        )!!
        assertTrue(deAll.allCancelledToday(at0900))
        assertEquals("Alles entfällt", deAll.emptyDayMessage(at0900))
        assertNull(deAll.at(at0900).current)
        assertNull(deAll.at(at0900).next)

        val enAllWithTomorrow = WearPayload.parse(
            """
            {
              "v": 1, "at": "2026-11-25T07:30", "lang": "en",
              "days": [
                { "date": "2026-11-25", "lessons": [
                  { "s": "2026-11-25T08:00", "e": "2026-11-25T08:50", "sub": "M", "st": "cancelled" }
                ]},
                { "date": "2026-11-26", "lessons": [
                  { "s": "2026-11-26T08:00", "e": "2026-11-26T08:50", "sub": "E", "st": "normal" }
                ]}
              ]
            }
            """.trimIndent(),
            zone,
        )!!
        assertTrue(enAllWithTomorrow.allCancelledToday(at0900))
        assertEquals("All cancelled", enAllWithTomorrow.emptyDayMessage(at0900))
        assertEquals("E", enAllWithTomorrow.at(at0900).next?.subject)

        val mixed = WearPayload.parse(
            """
            {
              "v": 1, "at": "2026-11-25T07:30", "lang": "de",
              "days": [{ "date": "2026-11-25", "lessons": [
                { "s": "2026-11-25T08:00", "e": "2026-11-25T08:50", "sub": "M", "st": "cancelled" },
                { "s": "2026-11-25T09:00", "e": "2026-11-25T09:50", "sub": "D", "st": "normal" }
              ]}]
            }
            """.trimIndent(),
            zone,
        )!!
        assertFalse(mixed.allCancelledToday(at0900))
        assertEquals("D", mixed.at(at0900).current?.subject)
        assertFalse(snap().allCancelledToday(at0900))
    }

    @Test fun lastLessonOfDayHasCurrentWithoutNext() {
        val full = snap(lessons = lesson)
        val during = LocalDateTime.parse("2026-11-25T13:25").atZone(zone).toInstant().toEpochMilli()
        val state = full.at(during)
        assertEquals("M", state.current?.subject)
        assertNull(state.next)
        assertEquals(0.5f, state.current!!.progressAt(during), 0.001f)
        val after = LocalDateTime.parse("2026-11-25T13:50").atZone(zone).toInstant().toEpochMilli()
        assertNull(full.at(after).current)
        assertNull(full.at(after).next)
        assertEquals("Schluss für heute", full.emptyDayMessage(after))
    }

    @Test fun subjectPaletteMatchesAllNineFlutterHuesWithoutPurple() {
        val expectedNine = setOf(
            0xFF60A5FA.toInt(),
            0xFF38BDF8.toInt(),
            0xFF22D3EE.toInt(),
            0xFF2DD4BF.toInt(),
            0xFF34D399.toInt(),
            0xFF4ADE80.toInt(),
            0xFFA3E635.toInt(),
            0xFF94A3B8.toInt(),
            0xFFA8A29E.toInt(),
        )
        val observed = (0 until 120).map { WearPayload.subjectColor("SUB$it") }.toSet()
        assertEquals(expectedNine, observed)
        for (argb in observed) {
            val r = ((argb ushr 16) and 0xFF) / 255.0
            val g = ((argb ushr 8) and 0xFF) / 255.0
            val b = (argb and 0xFF) / 255.0
            val max = maxOf(r, g, b)
            val min = minOf(r, g, b)
            val d = max - min
            if (d > 0.01) {
                val hue = when (max) {
                    r -> ((g - b) / d + if (g < b) 6 else 0) * 60.0
                    g -> ((b - r) / d + 2) * 60.0
                    else -> ((r - g) / d + 4) * 60.0
                }
                assertFalse("Palette color ${Integer.toHexString(argb)} has purple/violet hue $hue", hue in 245.0..320.0)
            }
        }
    }

    @Test fun refreshNeverHidesTheSavedStateAndSaysWhatHappened() {
        val de = WearTexts("de"); val en = WearTexts("en")
        assertEquals("Aktualisieren", de.refresh)
        assertEquals("Refresh", en.refresh)
        assertNull(de.refreshNote(WearRefresh.IDLE))
        assertEquals("Handy nicht erreichbar. Gespeicherter Stand.", de.refreshNote(WearRefresh.NO_PHONE))
        WearRefresh.entries.filter { it != WearRefresh.IDLE }.forEach { assertEquals(false, de.refreshNote(it) == en.refreshNote(it)) }
    }
}
