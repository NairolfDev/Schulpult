package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class SafePageTest {
    private val png = byteArrayOf(0x89.toByte(), 0x50, 0x4E, 0x47, 1)

    @Test fun activeContentAndForeignAddressesDisappear() {
        val html = """<p onclick="x()">Text</p><script>böse()</script><SCRIPT src=x></SCRIPT><iframe src="https://fremd.example"></iframe><form action="/x"><input name="a" value="<b>"></form>
            <img src="https://fremd.example/z.gif" onerror="x()"><img src="https://www.eduvidual.at/pluginfile.php/1/a.png?token=geheim" alt="Netz">"""
        val out = SafePage.clean(html, mapOf("https://www.eduvidual.at/pluginfile.php/1/a.png?token=" to SafePage.dataUri(png)!!))
        for (bad in listOf("böse", "<script", "<SCRIPT", "iframe", "onclick", "onerror", "fremd.example", "geheim", "<form", "pluginfile")) assertFalse(bad, out.contains(bad))
        assertTrue(out.contains("""value="<b>"""") && out.contains("""<img src="data:image/png;base64,""") && out.contains("""alt="Netz""""))
        assertEquals("<em>[Netz]</em>", SafePage.clean("""<img src="x.png" alt="Netz">"""))
    }

    @Test fun imageAddressesHaveNoTokenAndOnlyRealImagesAreInlined() {
        assertEquals(listOf("https://www.eduvidual.at/tokenpluginfile.php//1/a.png"), SafePage.imageSources("""<img src="https://www.eduvidual.at/tokenpluginfile.php/geheim/1/a.png"><img src='data:image/png;base64,x'>"""))
        assertNull(SafePage.dataUri("<html>".toByteArray())); assertNull(SafePage.dataUri(ByteArray(EduFiles.MAX_FILE_BYTES + 1) { png[minOf(it, 4)] })); assertNotNull(SafePage.dataUri(png))
        val saved = SafePage.scrub(JSONObject("""{"a":[{"html":"<a href='https://x/?wstoken=geheim&b=1'>","n":3,"z":null}]}""")).toString()
        assertFalse(saved.contains("geheim")); assertTrue(saved.contains("&b=1") && saved.contains("\"n\":3"))
    }

    @Test fun linksAreOnlyHttp() {
        assertEquals("https://example.org/a", SafePage.webLink("https://example.org/a"))
        for (bad in listOf("javascript:alert(1)", "intent://x", "file:///a", "https://u:p@x.at/", "", "kein link")) assertNull(bad, SafePage.webLink(bad))
    }

    @Test fun quizPageAllowsOnlyTheOwnScriptAndHidesForeignQuestions() {
        val page = SafePage.quiz(listOf(QuizQuestion(1, "1", "essay", "<p>Frage</p>", 1), QuizQuestion(2, "2", "ddwtos", "<p>Ziehen</p>", 1)), emptyMap(), "/*form*/", "abc", "", "de", listOf(QuizField("a", "</script><b>")))
        assertTrue(page.contains("default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src 'nonce-abc'"))
        assertTrue(page.contains("data-q=\"app\"") && page.contains("data-q=\"browser\""))
        assertEquals(2, Regex("<script nonce=\"abc\">").findAll(page).count()); assertEquals(2, Regex("</script").findAll(page).count())
        assertTrue(SafePage.document("x", "", "de").contains("script-src 'none'"))
    }

    @Test fun pageColoursComeFromTheLookAndAreNeverPurple() {
        for (look in Look.entries) for (dark in listOf(false, true)) {
            val css = SafePage.css(lookTokens(look, dark, false))
            Regex("#([0-9A-F]{6})").findAll(css).forEach { assertFalse(it.value, isPurple(it.groupValues[1].toInt(16))) }
        }
    }
}
