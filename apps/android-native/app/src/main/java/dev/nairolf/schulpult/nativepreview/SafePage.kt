package dev.nairolf.schulpult.nativepreview

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import org.json.JSONArray
import org.json.JSONObject
import java.net.URI
import java.util.Base64

/**
 * Baut aus fremdem HTML (Kursseiten, Testfragen) ein Dokument ohne Netz: keine fremden Skripte, Bilder nur als `data:`.
 * Die eigentliche Sperre ist die Content-Security-Policy; das Säubern davor ist die zweite Schicht.
 */
internal object SafePage {
    private val options = setOf(RegexOption.IGNORE_CASE, RegexOption.DOT_MATCHES_ALL)
    private const val VALUE = """("[^"]*"|'[^']*'|[^\s>]+)"""
    private val image = Regex("""<img\b[^>]*>""", options)
    private val blocks = listOf("script", "iframe", "object", "noscript", "style").map { Regex("<$it\\b[^>]*>.*?</$it\\s*>", options) }
    private val active = Regex("""</?(script|iframe|object|embed|base|meta|link|form|frame|frameset|noscript)\b[^>]*>""", options)
    // Nie in Antwortfeldern: Dort bleibt jedes Zeichen, wie es ist.
    private val tag = Regex("""<(?!(?:input|option|select|textarea)\b)[a-z][^>]*>""", options)
    private val handler = Regex("""\son[a-z]+\s*=\s*$VALUE""", options)
    private val source = Regex("""\s(src|srcset)\s*=\s*$VALUE""", options)
    private val token = Regex("""token(pluginfile\.php/|=)[^&"'\s<>/]+""", options)

    /** Ein Token hat im HTML nichts verloren, auch wenn der Server es in eine Adresse geschrieben hat. */
    fun withoutToken(text: String) = token.replace(text) { "token" + it.groupValues[1] }
    /** Ganze Antwort für den Zwischenspeicher, in jedem Text ohne Token. */
    fun scrub(value: Any?): Any? = when (value) {
        is String -> withoutToken(value)
        is JSONArray -> JSONArray().also { out -> for (i in 0 until value.length()) out.put(scrub(value.opt(i))) }
        is JSONObject -> JSONObject().also { out -> value.keys().forEach { out.put(it, scrub(value.opt(it))) } }
        else -> value
    }

    /** Nur http(s) ohne Zugangsdaten und ohne Token, sonst null. */
    fun webLink(value: String): String? {
        val url = runCatching { URI(value.trim()) }.getOrNull() ?: return null
        if (url.scheme?.lowercase() !in setOf("https", "http") || url.host.isNullOrEmpty() || url.userInfo != null) return null
        return withoutToken(url.toString())
    }

    private fun attribute(name: String, tag: String): String = Regex("""\s$name\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))""", options).find(tag)
        ?.groupValues?.drop(1)?.firstOrNull(String::isNotEmpty).orEmpty()
    private fun address(tag: String) = attribute("src", tag).replace("&amp;", "&").trim()

    /** Adressen der Bilder in der Reihenfolge des Textes, jede einmal. */
    fun imageSources(html: String): List<String> = image.findAll(html).map { withoutToken(address(it.value)) }.filter { it.isNotEmpty() && !it.startsWith("data:") }.distinct().toList()

    /** Null, wenn es kein Bild ist oder zu groß; der Typ kommt aus dem Inhalt, nicht aus der Antwort. */
    fun dataUri(bytes: ByteArray): String? {
        if (bytes.isEmpty() || bytes.size > EduFiles.MAX_FILE_BYTES) return null
        val start = String(bytes, 0, minOf(bytes.size, 400), Charsets.ISO_8859_1)
        val type = when {
            start.startsWith("\u0089PNG") -> "png"
            start.startsWith("\u00ff\u00d8\u00ff") -> "jpeg"
            start.startsWith("GIF8") -> "gif"
            start.startsWith("RIFF") && start.drop(8).startsWith("WEBP") -> "webp"
            "<svg" in start -> "svg+xml"
            else -> return null
        }
        return "data:image/$type;base64,${Base64.getEncoder().encodeToString(bytes)}"
    }

    fun escape(text: String) = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")

    /** Entfernt Aktives und setzt geladene Bilder ein; Bilder ohne Daten werden durch ihren Ersatztext ersetzt. */
    fun clean(html: String, images: Map<String, String> = emptyMap()): String {
        val quiet = tag.replace(active.replace(blocks.fold(html) { text, block -> block.replace(text, "") }, "")) { withoutToken(handler.replace(it.value, "")) }
        return image.replace(quiet) { found ->
            val address = address(found.value)
            val data = if (address.startsWith("data:image/")) address else images[address]
            val label = attribute("alt", found.value)
            when {
                data != null -> "<img src=\"${escape(data)}\"" + source.replace(found.value, "").drop(4)
                label.isEmpty() || "/theme/" in address -> ""
                else -> "<em>[$label]</em>"
            }
        }
    }

    fun document(body: String, css: String, language: String, nonce: String? = null): String {
        val script = if (nonce == null) "'none'" else "'nonce-$nonce'"
        return "<!DOCTYPE html><html lang=\"$language\"><head><meta charset=\"utf-8\">" +
            "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src data:; style-src 'unsafe-inline'; script-src $script; form-action 'none'; base-uri 'none'\">" +
            "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\"><style>$css</style></head><body>$body</body></html>"
    }

    /**
     * Testseite: jede Frage in einem eigenen Block, dazu [script] (`form.js`) und die Brücke, die nur das Ergebnis von `collect`
     * liefert. Fragen, die die App nicht kann, werden durch einen Hinweis ersetzt und senden nichts.
     */
    fun quiz(questions: List<QuizQuestion>, images: Map<String, String>, script: String, nonce: String, css: String, language: String, restore: List<QuizField>?): String {
        val hint = if (language == "en") "This question only works in the browser." else "Diese Frage geht nur im Browser."
        val label = if (language == "en") "Question" else "Frage"
        val body = questions.joinToString("") { q ->
            val title = if (q.type == "description") "" else "<h2>$label ${escape(q.number)}</h2>"
            "<section>$title<div data-q=\"${if (q.native) "app" else "browser"}\">${clean(q.html, images)}</div></section>"
        }
        val bridge = """
            (function () {
              const root = document.getElementById("schulpult"), api = SchulpultQuiz, saved = ${literal(restore?.let(QuizField::json))};
              for (const el of root.querySelectorAll("[data-q]")) {
                if (el.dataset.q === "app" && !api.needsBrowser(el)) continue;
                const note = document.createElement("p"); note.className = "hint"; note.textContent = ${literal(JSONObject.quote(hint))}; el.replaceChildren(note);
              }
              const send = (kind, fields) => $BRIDGE.post(kind, JSON.stringify(fields));
              if (saved) api.restore(root, saved);
              api.watch(root, (fields) => send("input", fields));
              send("ready", api.collect(root));
            })();
        """.trimIndent()
        return document("<main id=\"schulpult\">$body</main><script nonce=\"$nonce\">$script</script><script nonce=\"$nonce\">$bridge</script>", css, language, nonce)
    }
    const val BRIDGE = "SchulpultBridge"
    /** JSON als JavaScript-Literal; `<` ist maskiert, damit nie ein Tag endet. */
    private fun literal(json: Any?): String = json?.toString()?.replace("<", "\\u003c")?.replace("\u2028", "\\u2028")?.replace("\u2029", "\\u2029") ?: "null"

    private fun hex(color: Color) = "#%06X".format(color.toArgb() and 0xFFFFFF)
    /** Farben und Formen des gewählten Looks; [scale] ist die Schriftgröße des Systems. */
    fun css(c: SpColors, scale: Float = 1f): String {
        val radius = c.look.control
        return ":root{color-scheme:${if (c.dark) "dark" else "light"}}" +
            "body{margin:0;padding:16px;background:${hex(c.canvas)};color:${hex(c.text1)};font:${(16 * scale).toInt()}px/1.5 sans-serif;overflow-wrap:anywhere}" +
            "h1,h2,h3{line-height:1.25}h2{font-size:1.1em}a{color:${hex(c.accent)}}img{max-width:100%;height:auto}" +
            "table{display:block;overflow-x:auto;border-collapse:collapse}td,th{border:1px solid ${hex(c.border)};padding:6px}pre,code{white-space:pre-wrap}" +
            "section{border-bottom:1px solid ${hex(c.border)};padding:8px 0 20px}.hint{color:${hex(c.text2)}}" +
            "input,select,textarea{font:inherit;color:${hex(c.text1)};background:${hex(c.surface)};border:1px solid ${hex(c.text2)};border-radius:${radius}px;padding:10px;max-width:100%;box-sizing:border-box}" +
            "textarea{width:100%;min-height:9em}select{min-height:48px}" +
            "input[type=radio],input[type=checkbox]{width:24px;height:24px;margin:12px 12px 12px 0;padding:0;vertical-align:middle;accent-color:${hex(c.accent)}}" +
            ".answer label{display:inline-block;padding:10px 0;max-width:calc(100% - 48px);vertical-align:middle}" +
            ".questionflag,.submitbtns,.im-controls,.info .state,.info .editquestion,.info .no{display:none}.accesshide,.sr-only{position:absolute;left:-9999px}"
    }
}
