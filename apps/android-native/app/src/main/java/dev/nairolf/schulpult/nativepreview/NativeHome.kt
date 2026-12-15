package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

/** Reihenfolge und Sichtbarkeit der Startkarten im Format von UserSettings.homeCardOrder/homeHiddenCards; Werte sind JSON-Strings mit Zeitstempel wie im Flutter-Einstellungsdokument. */
internal class NativeHomeCards(private val storage: Storage) {
    interface Storage { fun read(): String?; fun write(value: String) }
    companion object {
        val ids = listOf("now", "day", "news", "absences", "exams", "changes", "homework", "eduvidual", "holidays", "messages")
        const val ORDER = "homeCardOrder"; const val HIDDEN = "homeHiddenCards"
        /** Einstellung „Nach Prüfungen fragen“, Flutter-Feldname und Wert als JSON-Bool ("true"/"false"). */
        const val GRADE_PROMPTS = "gradePromptsEnabled"
        fun accepts(field: String) = field == ORDER || field == HIDDEN || field == GRADE_PROMPTS
        /** Bekannte IDs in gespeicherter Reihenfolge ohne Doppelte; fehlende werden angehängt. */
        fun parse(raw: String?): List<String> {
            val array = runCatching { JSONArray(raw) }.getOrNull()
            val stored = array?.let { a -> (0 until a.length()).map { a.optString(it) } }.orEmpty()
            return (stored.filter { it in ids }.distinct() + ids).distinct()
        }
    }
    private var entries: Map<String, NativeProfileSync.Entry> = runCatching {
        val json = JSONObject(storage.read() ?: "{}")
        json.keys().asSequence().filter(::accepts).associateWith { json.getJSONObject(it).let { e -> NativeProfileSync.Entry(e.getLong("t"), e.optString("v")) } }
    }.getOrDefault(emptyMap())
    fun order(): List<String> = parse(entries[ORDER]?.value)
    fun hidden(): Set<String> = runCatching { JSONArray(entries[HIDDEN]?.value) }.getOrNull()?.let { a -> (0 until a.length()).map { a.optString(it) }.filter { it in ids }.toSet() }.orEmpty()
    /** Standard ist an wie in Flutter; unlesbare Werte zählen als an. */
    fun gradePromptsEnabled(): Boolean = entries[GRADE_PROMPTS]?.value?.trim() != "false"
    fun setGradePromptsEnabled(on: Boolean) = put(GRADE_PROMPTS, on.toString())
    /** Nur lokal bearbeitete Felder; sie gehen mit ihrem Zeitstempel in den Abgleich. */
    fun entries(): Map<String, NativeProfileSync.Entry> = entries
    private fun put(field: String, value: String) {
        entries = entries + (field to NativeProfileSync.Entry(maxOf(System.currentTimeMillis(), (entries[field]?.timestamp ?: 0) + 1), value))
        save()
    }
    private fun save() = storage.write(JSONObject().also { out -> entries.forEach { (k, e) -> out.put(k, JSONObject().put("t", e.timestamp).put("v", e.value)) } }.toString())
    fun setOrder(order: List<String>) = put(ORDER, JSONArray(parse(JSONArray(order).toString())).toString())
    fun setHidden(hidden: Set<String>) = put(HIDDEN, JSONArray(ids.filter { it in hidden }).toString())
    fun move(id: String, delta: Int) {
        val list = order().toMutableList(); val from = list.indexOf(id); val to = from + delta
        if (from < 0 || to !in list.indices) return
        list.add(to, list.removeAt(from)); setOrder(list)
    }
    fun reset() { setOrder(ids); setHidden(emptySet()) }
    /** Übernimmt das Ergebnis von syncProfile; true, wenn sich die Anzeige geändert hat. */
    fun applyMerged(merged: Map<String, NativeProfileSync.Entry>): Boolean {
        val before = Triple(order(), hidden(), gradePromptsEnabled())
        // Eine lokale Änderung während des Abgleichs bleibt erhalten und geht beim nächsten Abgleich hinaus.
        entries = (merged.keys + entries.keys).filter(::accepts).mapNotNull { f ->
            listOfNotNull(entries[f], merged[f]).maxByOrNull { it.timestamp }?.takeIf { it.value != null }?.let { f to it }
        }.toMap()
        save()
        return before != Triple(order(), hidden(), gradePromptsEnabled())
    }
}

/** Inhalte der Startkarten aus vorhandenen Daten: Stundenplan, WebUntis-Module im Zwischenspeicher. */
internal object NativeHome {
    private fun time(value: Int) = "%02d:%02d".format(value / 100, value % 100)
    private fun date(value: String): LocalDate? = runCatching { if (value.length == 8) LocalDate.parse(value, DateTimeFormatter.BASIC_ISO_DATE) else LocalDate.parse(value.take(10)) }.getOrNull()
    private fun subject(row: JSONObject) = when (val v = row.opt("subject")) { is JSONObject -> v.optString("name").ifBlank { v.optString("longName") }; is String -> v; else -> "" }
    private fun rows(a: JSONArray?) = (0 until (a?.length() ?: 0)).mapNotNull { a?.optJSONObject(it) }
    private fun label(l: Lesson) = l.longName.ifBlank { l.subject } + if (l.room.isBlank()) "" else " · ${l.room}"

    /** Nachrichtentext ohne HTML, für Karten und Suche. */
    fun plain(html: String) = html.replace(Regex("<[^>]*>"), " ").replace("&nbsp;", " ").replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace(Regex("\\s+"), " ").trim()
    fun sender(row: JSONObject): String = when (val v = row.opt("sender")) { is JSONObject -> v.optString("displayName").ifBlank { v.optString("name") }; is String -> v; else -> "" }
    fun unread(row: JSONObject) = !(if (row.has("isMessageRead")) row.optBoolean("isMessageRead") else row.optBoolean("isRead"))

    /** Wie PlannerLogic.schoolDaysBetween: Wochentage von heute (einschließlich) bis [until] (ausschließlich) außerhalb der Ferien. */
    fun schoolDaysBetween(today: LocalDate, until: LocalDate, holidays: List<ClosedRange<LocalDate>>): Int =
        generateSequence(today) { it.plusDays(1) }.takeWhile { it.isBefore(until) }.take(800).count { it.dayOfWeek.value <= 5 && holidays.none { h -> it in h } }

    fun holidayRanges(holidays: JSONArray?): List<Triple<String, LocalDate, LocalDate>> = rows(holidays).mapNotNull { r ->
        val start = date(r.opt("startDate")?.toString().orEmpty()) ?: return@mapNotNull null
        val end = date(r.opt("endDate")?.toString().orEmpty())?.takeUnless { it.isBefore(start) } ?: return@mapNotNull null
        Triple(r.optString("longName").ifBlank { r.optString("name") }, start, end)
    }

    /** Laufende oder nächste Ferien wie HolidayCard; nichts, wenn sie erst in über 60 Tagen beginnen. */
    fun holidayLines(holidays: JSONArray?, today: LocalDate, english: Boolean): List<String> {
        val all = holidayRanges(holidays)
        val best = all.filter { !it.third.isBefore(today) }.minByOrNull { it.second } ?: return listOf(if (english) "No holidays in sight." else "Keine Ferien in Sicht.")
        val (name, start, end) = best
        val fmt = DateTimeFormatter.ofPattern("dd.MM.")
        if (!start.isAfter(today)) return listOf(name + if (english) " · until " else " · bis " + end.format(DateTimeFormatter.ofPattern("dd.MM.yyyy")))
        if (java.time.temporal.ChronoUnit.DAYS.between(today, start) > 60) return listOf(if (english) "No holidays in sight." else "Keine Ferien in Sicht.")
        val days = schoolDaysBetween(today, start, all.map { it.second..it.third })
        val left = when {
            english -> if (days == 0) "Free from tomorrow" else if (days == 1) "1 school day left" else "$days school days left"
            else -> if (days == 0) "Ab morgen frei" else if (days == 1) "Noch 1 Schultag" else "Noch $days Schultage"
        }
        return listOf("$name · $left · ${start.format(fmt)} – ${end.format(fmt)}")
    }

    fun messageLines(messages: JSONArray?, english: Boolean): List<String> {
        val open = rows(messages).filter(::unread)
        if (open.isEmpty()) return listOf(if (english) "No unread messages." else "Keine ungelesenen Nachrichten.")
        val head = if (english) (if (open.size == 1) "1 unread message" else "${open.size} unread messages") else (if (open.size == 1) "1 ungelesene Nachricht" else "${open.size} ungelesene Nachrichten")
        return listOf(head) + open.take(3).map { listOf(sender(it), plain(it.optString("subject"))).filter { s -> s.isNotBlank() }.joinToString(" · ") }
    }

    fun newsLines(news: JSONArray?, english: Boolean): List<String> {
        val items = rows(news).map { listOf(plain(it.optString("subject")), plain(it.optString("text"))).filter { s -> s.isNotBlank() }.joinToString(": ").take(160) }.filter { it.isNotBlank() }
        return items.take(3).ifEmpty { listOf(if (english) "No news today." else "Heute keine Neuigkeiten.") }
    }

    fun build(lessons: List<Lesson>, exams: JSONArray?, homework: JSONArray?, homeworkDone: Set<String>, now: LocalDateTime, english: Boolean,
              news: JSONArray? = null, holidays: JSONArray? = null, messages: JSONArray? = null): Map<String, List<String>> {
        val today = now.toLocalDate(); val todayNumber = today.format(DateTimeFormatter.BASIC_ISO_DATE).toInt(); val clock = now.hour * 100 + now.minute
        val all = lessons.distinctBy { listOf(it.id, it.date, it.start) }.sortedWith(compareBy({ it.date }, { it.start }))
        val day = all.filter { it.date == todayNumber }
        val active = day.filter { it.status != "cancelled" }
        val current = active.firstOrNull { it.start <= clock && clock < it.end }
        val next = active.firstOrNull { it.start > clock }
        val nowLines = listOfNotNull(
            current?.let { (if (english) "Now: " else "Jetzt: ") + label(it) + (if (english) " (until " else " (bis ") + time(it.end) + ")" },
            next?.let { (if (english) "Next: " else "Danach: ") + time(it.start) + " · " + label(it) },
        )
        val dayLines = day.map { "${time(it.start)}–${time(it.end)} · ${label(it)}" + if (it.status == "cancelled") (if (english) " · cancelled" else " · entfällt") else "" }
        val changes = all.filter { it.date >= todayNumber && it.status in listOf("cancelled", "changed", "extra") }.take(5).map {
            val d = date(it.date.toString())?.format(DateTimeFormatter.ofPattern("dd.MM.")).orEmpty()
            val kind = when (it.status) { "cancelled" -> if (english) "cancelled" else "Entfall"; "extra" -> if (english) "extra lesson" else "Zusatzstunde"; else -> if (english) "changed" else "Änderung" }
            "$d ${time(it.start)} · ${label(it)} · $kind"
        }
        val examLines = rows(exams).mapNotNull { r -> date(r.optString("date").ifBlank { r.optString("examDate") })?.takeUnless { it.isBefore(today) }?.let { it to r } }
            .sortedWith(compareBy({ it.first }, { it.second.optInt("startTime") })).take(5).map { (d, r) ->
                "${d.format(DateTimeFormatter.ofPattern("dd.MM."))} · " + listOf(subject(r), r.optString("name").ifBlank { r.optString("examType") }).filter { it.isNotBlank() }.joinToString(" · ")
            }
        val homeworkLines = rows(homework).filter { !it.optBoolean("completed") && it.optString("id") !in homeworkDone }
            .mapNotNull { r -> date(r.optString("dueDate").ifBlank { r.optString("date") })?.takeUnless { it.isBefore(today) }?.let { it to r } }
            .sortedBy { it.first }.take(5).map { (d, r) -> "${d.format(DateTimeFormatter.ofPattern("dd.MM."))} · " + listOf(subject(r), r.optString("text")).filter { it.isNotBlank() }.joinToString(" · ") }
        // Karten ohne gespeicherten Stand bleiben leer und zeigen „noch nicht verfügbar“.
        return mapOf("now" to nowLines, "day" to dayLines, "changes" to changes, "exams" to examLines, "homework" to homeworkLines) +
            listOfNotNull(
                news?.let { "news" to newsLines(it, english) }, holidays?.let { "holidays" to holidayLines(it, today, english) }, messages?.let { "messages" to messageLines(it, english) },
            ).toMap()
    }
}

@Composable
internal fun NativeHomeScreen(cards: NativeHomeCards, content: Map<String, List<String>>, english: Boolean, revision: Int, onOpen: (String) -> Unit, onChanged: () -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    var local by remember(cards) { mutableIntStateOf(0) }
    var customize by remember(cards) { mutableStateOf(false) }
    val order = remember(cards, local, revision) { cards.order() }
    val hidden = remember(cards, local, revision) { cards.hidden() }
    fun title(id: String) = when (id) {
        "now" -> t("Jetzt", "Now"); "day" -> t("Heute", "Today"); "news" -> t("Neuigkeiten", "News"); "absences" -> t("Fehlzeiten", "Absences")
        "exams" -> t("Prüfungen", "Exams"); "changes" -> t("Änderungen", "Changes"); "homework" -> t("Hausübungen", "Homework"); "eduvidual" -> "Eduvidual"
        "holidays" -> t("Ferien", "Holidays"); else -> t("Nachrichten", "Messages")
    }
    fun target(id: String) = when (id) { "absences" -> "absences"; "eduvidual" -> "courses"; "messages" -> "messages"; "news", "holidays" -> ""; else -> "timetable" }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(t("Start", "Home"), style = MaterialTheme.typography.headlineSmall, modifier = Modifier.weight(1f))
            TextButton(onClick = { customize = true }) { Text(t("Anpassen", "Customize")) }
        }
        order.filter { it !in hidden }.forEach { id ->
            ElevatedCard(Modifier.fillMaxWidth()) { Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title(id), style = MaterialTheme.typography.titleMedium)
                val lines = content[id].orEmpty()
                when {
                    lines.isNotEmpty() -> lines.forEach { Text(it) }
                    id in listOf("news", "holidays") || id == "messages" -> Text(t("Auf diesem Gerät noch nicht verfügbar.", "Not available on this device yet."), style = MaterialTheme.typography.bodySmall)
                    id in listOf("absences", "eduvidual") -> Unit
                    else -> Text("–")
                }
                if (target(id).isNotEmpty()) TextButton(onClick = { onOpen(target(id)) }) { Text(t("Öffnen", "Open")) }
            } }
        }
    }
    if (customize) AlertDialog(onDismissRequest = { customize = false }, title = { Text(t("Startkarten anpassen", "Customize home cards")) }, text = {
        Column(Modifier.verticalScroll(rememberScrollState())) {
            order.forEachIndexed { index, id ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Switch(checked = id !in hidden, onCheckedChange = { on -> cards.setHidden(if (on) hidden - id else hidden + id); local++; onChanged() })
                    Text(title(id), Modifier.weight(1f).padding(start = 8.dp))
                    TextButton(onClick = { cards.move(id, -1); local++; onChanged() }, enabled = index > 0) { Text("▲") }
                    TextButton(onClick = { cards.move(id, 1); local++; onChanged() }, enabled = index < order.lastIndex) { Text("▼") }
                }
            }
        }
    }, confirmButton = { TextButton(onClick = { customize = false }) { Text(t("Fertig", "Done")) } },
        dismissButton = { TextButton(onClick = { cards.reset(); local++; onChanged() }) { Text(t("Zurücksetzen", "Reset")) } })
}
