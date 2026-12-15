package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import org.json.JSONObject

/** Globale Suche wie lib/core/services/search_index.dart: Umlaute normalisiert, jedes Wort muss treffen, Rang exakt > Präfix > Wortanfang > Teilstring. */
internal object NativeSearch {
    /** Reihenfolge der Gruppen wie SearchKind in Flutter. */
    enum class Kind { TODO, EXAM, HOMEWORK, COURSE, SUBJECT, TEACHER, ROOM, MESSAGE, NOTE, GRADE, SETTING }
    /** [target] ist ein Bereich der App (timetable, courses, planner, grades, absences); [date] springt im Stundenplan zur Woche. */
    data class Hit(val kind: Kind, val title: String, val subtitle: String, val score: Int, val target: String, val date: Int? = null, val id: String = "")
    data class Todo(val id: String, val title: String, val subject: String, val note: String, val done: Boolean)
    data class Shortcut(val title: String, val target: String, val keywords: String = "")
    data class Sources(
        val todos: List<Todo> = emptyList(), val lessons: List<Lesson> = emptyList(), val courses: List<SchoolEntry> = emptyList(),
        val notes: Map<String, String> = emptyMap(), val grades: List<JSONObject> = emptyList(), val shortcuts: List<Shortcut> = emptyList(),
        val exams: List<NativeStudyPlan.Exam> = emptyList(), val homework: List<JSONObject> = emptyList(), val messages: List<JSONObject> = emptyList(),
    )

    fun normalize(text: String): String = buildString {
        text.lowercase().forEach { c ->
            append(when (c) {
                'ä', 'á', 'à', 'â' -> "a"; 'ö', 'ó', 'ò', 'ô' -> "o"; 'ü', 'ú', 'ù', 'û' -> "u"
                'é', 'è', 'ê', 'ë' -> "e"; 'í', 'ì', 'î', 'ï' -> "i"; 'ß' -> "ss"; else -> c.toString()
            })
        }
    }

    /** 0 = kein Treffer; Felder nach Wichtigkeit (erstes zählt dreifach, zweites doppelt). */
    fun score(query: String, fields: List<String>): Int {
        val words = normalize(query).split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty()) return 0
        val normalized = fields.map(::normalize)
        var total = 0
        for (word in words) {
            var best = 0
            normalized.forEachIndexed { i, field ->
                if (field.isEmpty()) return@forEachIndexed
                val weight = if (i == 0) 3 else if (i == 1) 2 else 1
                val s = when {
                    field == word -> 100
                    field.startsWith(word) -> 60
                    Regex("(^|[^a-z0-9])" + Regex.escape(word)).containsMatchIn(field) -> 40
                    word.length >= 2 && field.contains(word) -> 20
                    else -> 0
                }
                if (s * weight > best) best = s * weight
            }
            if (best == 0) return 0
            total += best
        }
        return total
    }

    fun search(query: String, sources: Sources, perKind: Int = 6): List<Hit> {
        if (query.isBlank()) return emptyList()
        val hits = mutableListOf<Hit>()
        fun add(fields: List<String>, bonus: Int = 0, build: (Int) -> Hit) { val s = score(query, fields); if (s > 0) hits += build(s + bonus) }
        val names = sources.lessons.filter { it.subject.isNotBlank() }.associate { it.subject.uppercase() to it.longName }
        fun label(code: String) = names[code.uppercase()]?.takeIf { it.isNotEmpty() && it != code }?.let { "$it ($code)" } ?: code
        sources.shortcuts.forEach { s -> add(listOf(s.title, s.keywords)) { Hit(Kind.SETTING, s.title, "", it, s.target) } }
        sources.todos.forEach { t ->
            add(listOf(t.title, t.subject, names[t.subject.uppercase()].orEmpty(), t.note), if (t.done) 0 else 5) { Hit(Kind.TODO, t.title, label(t.subject), it, "planner", id = t.id) }
        }
        sources.exams.forEach { e ->
            val subject = e.subject.uppercase()
            add(listOf(e.title, e.subject, names[subject].orEmpty(), e.text)) {
                Hit(Kind.EXAM, e.title.ifBlank { e.subject }, listOf(e.date.toString(), e.text).filter { s -> s.isNotBlank() }.joinToString(" · "), it, "planner", e.date.format(java.time.format.DateTimeFormatter.BASIC_ISO_DATE).toInt(), e.id.toString())
            }
        }
        sources.homework.forEach { h ->
            val subject = h.optString("subject")
            add(listOf(h.optString("text"), subject, names[subject.uppercase()].orEmpty(), h.optString("remark"))) {
                Hit(Kind.HOMEWORK, listOf(label(subject), h.optString("text")).filter { s -> s.isNotBlank() }.joinToString(" · "), h.optString("dueDate"), it, "planner", id = h.optString("id"))
            }
        }
        sources.messages.forEach { m ->
            add(listOf(m.optString("subject"), NativeHome.sender(m), NativeHome.plain(m.optString("contentPreview").ifBlank { m.optString("content").ifBlank { m.optString("body") } }))) {
                Hit(Kind.MESSAGE, NativeHome.plain(m.optString("subject")).ifBlank { NativeHome.sender(m) }, NativeHome.sender(m), it + if (NativeHome.unread(m)) 5 else 0, "messages", id = m.optString("id"))
            }
        }
        sources.courses.forEach { c -> add(listOf(c.title, c.detail)) { Hit(Kind.COURSE, c.title, c.detail, it, "courses", id = c.id.toString()) } }
        sources.lessons.distinctBy { it.subject }.filter { it.subject.isNotBlank() }.forEach { l ->
            add(listOf(l.subject, l.longName)) { Hit(Kind.SUBJECT, l.longName.ifEmpty { l.subject }, l.subject, it, "timetable") }
        }
        sources.lessons.map { it.teacher }.filter { it.isNotBlank() }.distinct().forEach { n -> add(listOf(n)) { Hit(Kind.TEACHER, n, "", it, "timetable") } }
        sources.lessons.map { it.room }.filter { it.isNotBlank() }.distinct().forEach { n -> add(listOf(n)) { Hit(Kind.ROOM, n, "", it, "timetable") } }
        sources.notes.forEach { (key, text) ->
            val lesson = NativeNotes.parseLesson(key)
            val subject = lesson?.second ?: key.removePrefix("S:").takeIf { key.startsWith("S:") }.orEmpty()
            add(listOf(text, subject, names[subject.uppercase()].orEmpty())) {
                Hit(Kind.NOTE, text.lineSequence().first(), if (lesson == null) label(subject) else "${label(subject)} · ${lesson.first}", it,
                    if (lesson == null) "planner" else "timetable", lesson?.first, key)
            }
        }
        sources.grades.forEach { g ->
            val subject = g.optString("subject"); val title = g.optString("title")
            add(listOf(title, subject, names[subject.uppercase()].orEmpty(), g.optString("note"))) {
                Hit(Kind.GRADE, listOf(label(subject), title).filter { s -> s.isNotEmpty() }.joinToString(" · "), g.optString("category"), it, "grades", id = g.optString("id"))
            }
        }
        return hits.groupBy { it.kind }.toSortedMap().values.flatMap { group -> group.sortedByDescending { it.score }.take(perKind) }
    }
}

@Composable
internal fun NativeSearchScreen(sources: NativeSearch.Sources, english: Boolean, onOpen: (NativeSearch.Hit) -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    var query by remember { mutableStateOf("") }
    val hits = remember(query, sources) { NativeSearch.search(query, sources) }
    fun group(kind: NativeSearch.Kind) = when (kind) {
        NativeSearch.Kind.TODO -> t("Aufgaben", "Tasks"); NativeSearch.Kind.EXAM -> t("Prüfungen", "Exams"); NativeSearch.Kind.HOMEWORK -> t("Hausübungen", "Homework")
        NativeSearch.Kind.MESSAGE -> t("Nachrichten", "Messages"); NativeSearch.Kind.COURSE -> t("Kurse", "Courses"); NativeSearch.Kind.SUBJECT -> t("Fächer", "Subjects")
        NativeSearch.Kind.TEACHER -> t("Lehrkräfte", "Teachers"); NativeSearch.Kind.ROOM -> t("Räume", "Rooms"); NativeSearch.Kind.NOTE -> t("Notizen", "Notes")
        NativeSearch.Kind.GRADE -> t("Noten", "Grades"); NativeSearch.Kind.SETTING -> t("Bereiche", "Sections")
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        OutlinedTextField(query, { query = it }, Modifier.fillMaxWidth(), label = { Text(t("Suchen", "Search")) }, singleLine = true)
        if (query.isNotBlank() && hits.isEmpty()) Text(t("Keine Treffer für „${query.trim()}“.", "No results for \"${query.trim()}\"."))
        var last: NativeSearch.Kind? = null
        hits.forEach { hit ->
            if (hit.kind != last) { last = hit.kind; Text(group(hit.kind), style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(top = 8.dp)) }
            ListItem(headlineContent = { Text(hit.title, maxLines = 1) }, supportingContent = hit.subtitle.takeIf { it.isNotEmpty() }?.let { { Text(it, maxLines = 1) } },
                modifier = Modifier.clickable { onOpen(hit) })
        }
    }
}
