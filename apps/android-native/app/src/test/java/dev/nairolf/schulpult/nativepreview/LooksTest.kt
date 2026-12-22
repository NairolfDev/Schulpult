package dev.nairolf.schulpult.nativepreview

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import java.io.File

/** Alle Werte der Looks gegen spec/fixtures/looks.json. */
class LooksTest {
    private val fixture = JSONObject(listOf(File("../../spec/fixtures/looks.json"), File("../../../spec/fixtures/looks.json"), File("spec/fixtures/looks.json")).first { it.isFile }.readText())
    private fun hex(s: String) = Color(("FF" + s.removePrefix("#")).toLong(16))
    /** Liest eine Rolle über ihren Namen, damit eine neue Rolle in der Datei hier auffällt. */
    private fun role(c: SpColors, name: String): Color =
        Color(SpColors::class.java.getDeclaredField(name).apply { isAccessible = true }.getLong(c).toULong())
    private fun contrast(a: Color, b: Color): Float { val x = a.luminance(); val y = b.luminance(); return (maxOf(x, y) + 0.05f) / (minOf(x, y) + 0.05f) }

    @Test fun everyRoleMatchesTheFixtureInEveryMode() {
        val looks = fixture.getJSONObject("looks")
        assertEquals(Look.entries.map { it.key }.toSet(), looks.keys().asSequence().toSet())
        for (look in Look.entries) {
            val json = looks.getJSONObject(look.key)
            for ((mode, dark, amoled) in listOf(Triple("light", false, false), Triple("dark", true, false), Triple("amoled", true, true))) {
                val expected = JSONObject(json.getJSONObject(if (dark) "dark" else "light").toString())
                if (amoled) json.getJSONObject("amoled").let { over -> over.keys().forEach { expected.put(it, over.getString(it)) } }
                val c = lookTokens(look, dark, amoled)
                expected.keys().forEach { assertEquals("${look.key}/$mode/$it", hex(expected.getString(it)), role(c, it)) }
                assertEquals(dark, c.dark); assertEquals(look, c.look)
            }
        }
    }

    @Test fun namesRadiiOrderAndDefaultMatchTheFixture() {
        val order = fixture.getJSONArray("order")
        assertEquals((0 until order.length()).map { order.getString(it) }, Look.entries.map { it.key })
        assertEquals(fixture.getString("default"), Look.of(null).key)
        for (look in Look.entries) {
            val json = fixture.getJSONObject("looks").getJSONObject(look.key)
            assertEquals(json.getJSONObject("name").getString("de"), look.de); assertEquals(json.getJSONObject("name").getString("en"), look.en)
            assertEquals(json.getJSONObject("claim").getString("de"), look.claimDe); assertEquals(json.getJSONObject("claim").getString("en"), look.claimEn)
            val r = json.getJSONObject("radius")
            assertEquals(listOf(r.getInt("card"), r.getInt("control"), r.getInt("tile")), listOf(look.card, look.control, look.tile))
        }
    }

    @Test fun everySubjectPairMatchesTheFixture() {
        for (look in Look.entries) for (dark in listOf(false, true)) {
            val pairs = fixture.getJSONObject("looks").getJSONObject(look.key).getJSONObject("subjects").getJSONArray(if (dark) "dark" else "light")
            val seen = mutableSetOf<Int>()
            (0 until 120).map { "SUB$it" }.plus("").forEach { subject ->
                val i = subjectHueIndex(subject); seen += i
                assertEquals("${look.key}/$dark/$subject", hex(pairs.getJSONArray(i).getString(0)) to hex(pairs.getJSONArray(i).getString(1)), subjectPair(look, dark, subject, null))
            }
            assertEquals(pairs.length(), seen.size)
        }
    }

    @Test fun unknownLookFallsBackToTheDefault() {
        for (key in listOf("purple", "", null, "Heft", "LINIE")) assertEquals(Look.LINIE, Look.of(key))
        Look.entries.forEach { assertEquals(it, Look.of(it.key)) }
    }

    @Test fun customSubjectColorsStayReadableAndPurpleIsReplaced() {
        val purple = listOf(0xFF7C3AED, 0xFF4F46E5, 0xFF8B5CF6, 0xFFA21CAF, 0xFF7C3AEDL and 0xFFFFFF)
        val fine = listOf(0xFFFFFFFF, 0xFF000000, 0xFFFFFFE0, 0xFF0A0A14, 0xFF808080, 0xFFDB2777, 0xFF2563EB, 0xFFFFEE00)
        for (look in Look.entries) for (dark in listOf(false, true)) {
            purple.forEach { assertEquals(subjectPair(look, dark, "M", null), subjectPair(look, dark, "M", it.toInt())) }
            fine.forEach {
                val (fill, on) = subjectPair(look, dark, "M", it.toInt())
                assertEquals(Color(it), fill)
                assertTrue("${it.toString(16)} nur ${contrast(fill, on)}", contrast(fill, on) >= 4.5f)
            }
            assertEquals(Color.Black, subjectPair(look, dark, "M", 0xFFFFFFFF.toInt()).second)
            assertEquals(Color.White, subjectPair(look, dark, "M", 0xFF000000.toInt()).second)
        }
    }

    @Test fun subjectColoursFromWebUntisAreOnlyValidOnes() {
        val rows = org.json.JSONArray("""[{"name":"Am","backColor":"ff8000"},{"name":"D","backColor":"#00FF00"},{"name":"E","backColor":"rot"},{"backColor":"112233"},{"name":"M"}]""")
        val colors = SubjectColors.of(rows)
        assertEquals(mapOf("AM" to 0xff8000, "D" to 0x00ff00), colors)
        assertEquals(colors, SubjectColors.decode(SubjectColors.encode(colors)))
        assertTrue(SubjectColors.decode("kaputt").isEmpty())
        assertEquals(listOf("\"webuntis\""), NativeSettingsSync.local(mapOf("subjectColorSource" to "webuntis"), null).filterKeys { it == "subjectColorSource" }.values.toList())
        assertFalse(NativeSettingsSync.local(mapOf("subjectColorSource" to "bunt"), null).containsKey("subjectColorSource"))
    }
}
