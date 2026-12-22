package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant

/** Zeilen einer Antwort; etwas anderes als eine Liste ist leer. */
internal fun Any?.objects(): List<JSONObject> = (this as? JSONArray)?.let { a -> (0 until a.length()).mapNotNull(a::optJSONObject) }.orEmpty()
/** Eine Liste, ohne die die Antwort nicht gilt: So wird ein Fehler nie zu „Keine …“. */
internal fun JSONObject.needed(key: String): List<JSONObject> = (opt(key) as? JSONArray ?: error("Invalid $key")).objects()
/** Erster nicht leerer Wert; JSON-null und Objekte zählen nicht. */
internal fun JSONObject?.str(vararg keys: String): String = keys.firstNotNullOfOrNull { key ->
    when (val value = this?.opt(key)) { is String -> value.trim(); is Number -> value.toString(); else -> "" }.ifEmpty { null }
}.orEmpty()
internal fun JSONObject?.num(key: String): Long = when (val value = this?.opt(key)) { is Number -> value.toLong(); is String -> value.trim().toLongOrNull() ?: 0; else -> 0 }
internal fun JSONObject?.strings(key: String): List<String> = this?.optJSONArray(key)?.let { a -> (0 until a.length()).mapNotNull { a.opt(it) as? String } }.orEmpty()
internal fun JSONObject.time(key: String): Instant? = num(key).takeIf { it > 0 }?.let(Instant::ofEpochSecond)

/** Womit die App eine Aktivität öffnet. [WEB]: Browser in der App, [LOCKED]: für dich gesperrt. */
internal enum class Opens { ASSIGN, FORUM, QUIZ, PAGE, BOOK, GLOSSARY, WIKI, CHOICE, FEEDBACK, FILES, LINK, TEXT, WEB, LOCKED }
internal enum class Tick { NONE, MANUAL, AUTO }

internal data class CourseItem(
    /** Kursmodul und Nummer der Aktivität selbst. */
    val id: Long, val instance: Long, val title: String, val type: String, val opens: Opens,
    val tick: Tick = Tick.NONE, val done: Boolean = false,
    /** Wortlaut von Moodle, warum die Aktivität gesperrt oder eingeschränkt ist. */
    val hint: String = "", val html: String = "",
    /** Adresse für den Browser, nie mit Token. */
    val link: String = "",
    /** Dateien des Moduls; bei einem Buch sind es die Kapitel in ihrer Reihenfolge, [EduvidualItem.title] ist dann der Kapitelname. */
    val files: List<EduvidualItem> = emptyList(),
)
internal data class CourseSection(val id: Long, val title: String, val html: String, val hint: String, val items: List<CourseItem>)

internal object EduCourse {
    private val inApp = mapOf("assign" to Opens.ASSIGN, "forum" to Opens.FORUM, "quiz" to Opens.QUIZ, "page" to Opens.PAGE, "book" to Opens.BOOK, "glossary" to Opens.GLOSSARY,
        "wiki" to Opens.WIKI, "choice" to Opens.CHOICE, "feedback" to Opens.FEEDBACK, "resource" to Opens.FILES, "folder" to Opens.FILES, "url" to Opens.LINK, "label" to Opens.TEXT)

    fun plain(html: String) = NativeMessages.text(html)

    /** Seite der Aktivität auf Eduvidual; eine Adresse aus der Antwort zählt dafür nicht. */
    fun moduleLink(type: String, id: Long) = if (id > 0 && Regex("[a-z0-9_]+").matches(type)) "${EduFiles.HOST}/mod/$type/view.php?id=$id" else ""

    /** Antwort von core_course_get_contents: alle Abschnitte und Aktivitäten, auch gesperrte und unbekannte. */
    fun sections(response: JSONArray): List<CourseSection> = response.objects().map { section ->
        CourseSection(section.num("id"), plain(section.str("name")), section.str("summary"),
            if (section.opt("uservisible") == false) plain(section.str("availabilityinfo")).ifEmpty { "-" } else "",
            section.opt("modules").objects().map { item(it, plain(section.str("name"))) })
    }

    private fun item(module: JSONObject, section: String): CourseItem {
        val type = module.str("modname"); val id = module.num("id")
        val hint = plain(module.str("availabilityinfo"))
        val base = CourseItem(id, module.num("instance"), plain(module.str("name")), type, Opens.LOCKED, hint = hint)
        if (module.opt("uservisible") == false) return base
        val opens = inApp[type] ?: Opens.WEB
        val contents = module.opt("contents").objects()
        val files = contents.filter { it.str("type") == "file" && it.str("filename").isNotEmpty() }.mapIndexed { index, file ->
            file.str("filepath").trim('/') to EduvidualActivities.fileItem(file, file.str("filename"), section, type, id, index)
        }
        return base.copy(
            opens = opens,
            tick = when (module.num("completion")) { 1L -> Tick.MANUAL; 2L -> Tick.AUTO; else -> Tick.NONE },
            done = module.optJSONObject("completiondata").num("state") in 1..2,
            html = module.str("description"),
            link = when (opens) {
                Opens.TEXT -> ""
                Opens.LINK -> contents.firstOrNull { it.str("type") == "url" }?.let { SafePage.webLink(it.str("fileurl")) } ?: moduleLink(type, id)
                else -> moduleLink(type, id)
            },
            files = if (opens == Opens.BOOK) chapters(contents, files) else files.map { it.second },
        )
    }

    /** Das Inhaltsverzeichnis liegt als JSON in den Inhalten, jedes Kapitel als `/<Nummer>/index.html`. */
    private fun chapters(contents: List<JSONObject>, files: List<Pair<String, EduvidualItem>>): List<EduvidualItem> {
        val names = LinkedHashMap<String, String>()
        fun walk(rows: Any?) { rows.objects().forEach { names[it.str("href").substringBefore('/')] = plain(it.str("title")); walk(it.opt("subitems")) } }
        walk(runCatching { JSONArray(contents.firstOrNull { it.str("type") == "content" }.str("content")) }.getOrNull())
        val order = names.keys.toList()
        return files.filter { it.second.fileName == "index.html" }.sortedBy { (path, _) -> order.indexOf(path).let { if (it < 0) order.size else it } }
            .map { (path, file) -> file.copy(title = names[path]?.ifEmpty { null } ?: path) }
    }

    /** Gespeicherter Kursinhalt mit geändertem Häkchen, damit es sofort und auch nach einem Neustart stimmt. */
    fun withTick(json: String, id: Long, done: Boolean): String = JSONArray(json).also { root ->
        root.objects().flatMap { it.opt("modules").objects() }.filter { it.num("id") == id }.forEach {
            it.put("completiondata", (it.optJSONObject("completiondata") ?: JSONObject()).put("state", if (done) 1 else 0))
        }
    }.toString()

    // ---- Kleine Aktivitäten
    data class Text(val title: String, val html: String)
    fun page(response: JSONObject, item: CourseItem): Text = response.needed("pages").firstOrNull { it.num("coursemodule") == item.id || it.num("id") == item.instance }
        ?.let { Text(plain(it.str("name")), it.str("content")) } ?: throw EduvidualUnavailable()
    fun glossary(response: JSONObject): List<Text> = response.needed("entries").map { Text(plain(it.str("concept")), it.str("definition")) }
    /** Startseite zuerst, die übrigen in der Reihenfolge von Moodle. */
    fun wiki(response: JSONObject): List<Text> = response.needed("pages").sortedByDescending { it.optBoolean("firstpage") }.map { Text(plain(it.str("title")), it.str("cachedcontent")) }

    data class Option(val id: Long, val text: String, val open: Boolean, val checked: Boolean = false)
    fun choice(response: JSONObject): List<Option> = response.needed("options").map { Option(it.num("id"), plain(it.str("text")), it.opt("disabled") != true, it.opt("checked") == true) }
    fun choiceResults(response: JSONObject): List<Pair<String, Long>> = response.needed("options").map { plain(it.str("text")) to it.num("numberofuser").coerceAtLeast(0) }

    data class Feedback(val open: Boolean, val submitted: Boolean, val anonymous: Boolean)
    fun feedback(access: JSONObject) = Feedback(access.optBoolean("isopen") && access.optBoolean("cancomplete"), access.optBoolean("isalreadysubmitted"), access.optBoolean("isanonymous"))
    fun feedbackQuestions(page: JSONObject): List<String> = page.needed("items").map { plain(it.str("name")) }.filter(String::isNotEmpty)

    // ---- Tests
    enum class Gate { APP, BROWSER, BLOCKED }
    val nativeTypes = setOf("multichoice", "truefalse", "shortanswer", "numerical", "calculated", "calculatedsimple", "calculatedmulti", "match", "randomsamatch", "essay", "gapselect", "multianswer", "description")
    val nativeRules = setOf("numattempts", "openclosedate", "timelimit", "delaybetweenattempts", "password", "ipaddress", "offlineattempts").map { "quizaccess_$it" }.toSet()
    /** Ohne bekannte Fragetypen geht der Test im Browser, nie auf gut Glück in der App. */
    fun quizGate(types: List<String>, rules: List<String>, can: Boolean, prevent: List<String>): Gate = when {
        !can || prevent.isNotEmpty() -> Gate.BLOCKED
        types.isNotEmpty() && nativeTypes.containsAll(types) && nativeRules.containsAll(rules) -> Gate.APP
        else -> Gate.BROWSER
    }
    data class Quiz(val id: Long, val module: Long, val title: String, val intro: String, val minutes: Long, val attempts: Long, val sequential: Boolean)
    fun quizzes(response: JSONObject): List<Quiz> = response.needed("quizzes").filter { it.num("id") > 0 }.map {
        Quiz(it.num("id"), it.num("coursemodule"), plain(it.str("name")), it.str("intro"), it.num("timelimit") / 60, it.num("attempts"), it.str("navmethod") == "sequential")
    }

    // ---- Noten und Direktnachrichten
    /** Kurs und Gesamtnote; Kurse ohne Note fehlen. */
    fun gradeOverview(response: JSONObject): Map<Long, String> = response.needed("grades").associate { it.num("courseid") to plain(it.str("grade")) }.filter { it.key > 0 && it.value.isNotEmpty() && it.value != "-" }

    data class Talk(val id: Long, val name: String, val unread: Long, val last: String, val at: Instant?)
    fun talks(response: JSONObject): List<Talk> = response.needed("conversations").filter { it.num("id") > 0 }.map { row ->
        val last = row.opt("messages").objects().firstOrNull()
        Talk(row.num("id"), plain(row.str("name")).ifEmpty { row.opt("members").objects().map { it.str("fullname") }.filter(String::isNotEmpty).joinToString(", ") },
            row.num("unreadcount").coerceAtLeast(0), plain(last.str("text")), last?.time("timecreated"))
    }.sortedByDescending { it.at }
    data class Line(val id: Long, val mine: Boolean, val sender: String, val text: String, val at: Instant?)
    fun lines(response: JSONObject, me: Long): List<Line> {
        val names = response.opt("members").objects().associate { it.num("id") to it.str("fullname") }
        return response.needed("messages").map { val from = it.num("useridfrom"); Line(it.num("id"), from == me, names[from].orEmpty(), plain(it.str("text")), it.time("timecreated")) }
            .sortedWith(compareBy({ it.at }, { it.id }))
    }

    /** Ältere Beiträge anhängen, ohne Doppelte: Inzwischen kann ein neuer dazugekommen sein. */
    fun older(shown: List<EduvidualItem>, more: List<EduvidualItem>) = (shown + more).distinctBy { it.id }
}
