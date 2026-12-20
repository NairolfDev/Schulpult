package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

internal fun greeting(hour: Int, text: Copy) = when {
    hour < 11 -> text("Guten Morgen", "Good morning")
    hour < 18 -> text("Guten Tag", "Good afternoon")
    else -> text("Guten Abend", "Good evening")
}

/** Start: Begrüßung, JETZT-Karte, Heute-Liste und die übrigen Startkarten; breit in zwei Spalten. */
@Composable
internal fun NativeHomeScreen(
    cards: NativeHomeCards, content: Map<String, List<String>>, lessons: List<Lesson>, text: Copy, wide: Boolean, revision: Int,
    username: String, stand: String, questions: Int, busy: Boolean,
    onOpen: (String) -> Unit, onSearch: () -> Unit, onRefresh: () -> Unit, onQuestions: () -> Unit, onProfile: () -> Unit, onChanged: () -> Unit,
) {
    var local by remember(cards) { mutableIntStateOf(0) }
    var customize by remember(cards) { mutableStateOf(false) }
    val order = remember(cards, local, revision) { cards.order() }
    val hidden = remember(cards, local, revision) { cards.hidden() }
    val now by produceState(LocalDateTime.now()) { while (true) { delay(30_000); value = LocalDateTime.now() } }
    fun title(id: String) = when (id) {
        "now" -> text("Jetzt", "Now"); "day" -> text("Heute", "Today"); "news" -> text("Neuigkeiten", "News"); "absences" -> text("Fehlzeiten", "Absences")
        "exams" -> text("Prüfungen", "Exams"); "changes" -> text("Änderungen", "Changes"); "homework" -> text("Hausübungen", "Homework"); "eduvidual" -> "Eduvidual"
        "holidays" -> text("Ferien", "Holidays"); else -> text("Nachrichten", "Messages")
    }
    fun icon(id: String) = when (id) { "news" -> Ico.news; "absences" -> Ico.absences; "exams" -> Ico.exam; "changes" -> Ico.changes; "homework" -> Ico.homework; "eduvidual" -> Ico.edu; "holidays" -> Ico.holiday; else -> Ico.messages }
    fun target(id: String) = when (id) { "absences" -> "absences"; "eduvidual" -> "courses"; "messages" -> "messages"; "news", "holidays" -> ""; else -> "timetable" }
    val visible = order.filter { it !in hidden }
    val today = lessons.distinctBy { listOf(it.id, it.date, it.start) }.filter { it.date == now.toLocalDate().format(DateTimeFormatter.BASIC_ISO_DATE).toInt() }.sortedBy { it.start }

    val card: @Composable (String) -> Unit = { id ->
        when (id) {
            "now" -> NowCard(text, today, now)
            "day" -> TodayCard(text, today, now)
            else -> SpCard(Modifier.fillMaxWidth()) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Icon(icon(id), null, tint = sp.text1)
                    Text(title(id), Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = sp.text1)
                    if (target(id).isNotEmpty()) TextButton({ onOpen(target(id)) }) { Text(text("Öffnen", "Open")) }
                }
                val lines = content[id].orEmpty()
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    when {
                        lines.isNotEmpty() -> lines.forEach { Text(it, color = sp.text1, style = MaterialTheme.typography.bodyMedium) }
                        id in listOf("news", "holidays", "messages") -> Text(text("Auf diesem Gerät noch nicht verfügbar.", "Not available on this device yet."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                        id == "absences" -> Text(text("Öffne Fehlzeiten, um deinen aktuellen Stand zu laden.", "Open Absences to load your current status."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                        id == "eduvidual" -> Text(text("Öffne Eduvidual, um Kurse und Abgaben zu sehen.", "Open Eduvidual to view courses and deadlines."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                        else -> Text("–", color = sp.text2)
                    }
                }
            }
        }
    }
    val questionCard: @Composable () -> Unit = {
        if (questions > 0) SpCard(Modifier.fillMaxWidth(), color = sp.accent.copy(alpha = 0.10f), border = sp.accent.copy(alpha = 0.45f)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(Ico.quiz, null, tint = sp.accent)
                Text(if (questions == 1) text("1 Frage zu deinen Prüfungen", "1 question about your exams") else text("$questions Fragen zu deinen Prüfungen", "$questions questions about your exams"), Modifier.weight(1f), fontWeight = FontWeight.SemiBold, color = sp.text1)
            }
            Spacer(Modifier.height(10.dp))
            Button(onQuestions, Modifier.align(Alignment.End), shape = RoundedCornerShape(14.dp)) { Text(text("Jetzt beantworten", "Answer now")) }
        }
    }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 24.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                val name = firstNameOf(username)
                Text(greeting(now.hour, text) + if (name.isNotBlank()) ", $name" else "", style = MaterialTheme.typography.headlineMedium, color = sp.text1, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(now.toLocalDate().format(DateTimeFormatter.ofPattern("EEEE, d. MMMM", text.locale)) + if (stand.isNotBlank()) " · $stand" else "", color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            IconButton(onSearch) { Icon(Ico.search, text("Suche", "Search"), tint = sp.text1) }
            if (busy) CircularProgressIndicator(Modifier.padding(12.dp).size(24.dp), strokeWidth = 2.dp, color = sp.accent)
            else IconButton(onRefresh) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = sp.text1) }
            IconButton(onClick = { customize = true }) { Icon(Ico.tune, text("Anpassen", "Customize"), tint = sp.text1) }
            Avatar(initialsOf(username), 40.dp, Modifier.padding(start = 4.dp).clip(CircleShape).clickable(onClick = onProfile))
        }
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            questionCard()
            if (wide) {
                val left = visible.filter { it == "now" || it == "day" }
                val right = visible - left.toSet()
                Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.Top) {
                    Column(Modifier.weight(1.15f), verticalArrangement = Arrangement.spacedBy(14.dp)) { left.forEach { card(it) } }
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(14.dp)) { right.forEach { card(it) } }
                }
            } else visible.forEach { card(it) }
        }
    }
    if (customize) SpDialog(onDismissRequest = { customize = false }, title = { Text(text("Startkarten anpassen", "Customize home cards")) }, text = {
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
    }, confirmButton = { TextButton(onClick = { customize = false }) { Text(text("Fertig", "Done")) } },
        dismissButton = { TextButton(onClick = { cards.reset(); local++; onChanged() }) { Text(text("Zurücksetzen", "Reset")) } })
}


@Composable
private fun NowCard(text: Copy, today: List<Lesson>, now: LocalDateTime) {
    val clock = now.hour * 100 + now.minute
    val active = today.filter { it.status != "cancelled" }
    val current = active.firstOrNull { it.start <= clock && clock < it.end }
    val next = active.firstOrNull { it.start > clock }
    val shape = RoundedCornerShape(28.dp)
    Column(Modifier.fillMaxWidth().clip(shape).background(Brand.gradient).padding(22.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Box(Modifier.size(10.dp).clip(CircleShape).background(if (current != null) Color(0xFF4ADE80) else Color.White.copy(alpha = 0.6f)))
            Text(if (current != null) text("JETZT", "NOW") else text("ALS NÄCHSTES", "UP NEXT"), color = Color.White.copy(alpha = 0.9f), fontWeight = FontWeight.Bold, letterSpacing = 1.5.sp, fontSize = 14.sp)
        }
        val shown = current ?: next
        if (shown == null) {
            Spacer(Modifier.height(10.dp))
            Text(if (today.isEmpty()) text("Heute kein Unterricht", "No lessons today") else text("Für heute ist Schluss", "Done for today"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 26.sp)
            return@Column
        }
        Spacer(Modifier.height(10.dp))
        Text(shown.longName.ifBlank { shown.subject }, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 28.sp, lineHeight = 33.sp)
        val sub = listOf(shown.room, shown.teacher).filter { it.isNotBlank() }.joinToString(" · ")
        if (sub.isNotEmpty()) Text(sub, color = Color.White.copy(alpha = 0.85f), fontSize = 17.sp, modifier = Modifier.padding(top = 6.dp))
        Text("${clockText(shown.start)}–${clockText(shown.end)}", color = Color.White.copy(alpha = 0.85f), fontSize = 16.sp, modifier = Modifier.padding(top = 4.dp))
        if (current != null) {
            val s = current.start / 100 * 60 + current.start % 100
            val e = current.end / 100 * 60 + current.end % 100
            val minute = now.hour * 60 + now.minute
            val progress = if (e > s) ((minute - s).toFloat() / (e - s)).coerceIn(0f, 1f) else 0f
            LinearProgressIndicator({ progress }, Modifier.padding(top = 16.dp).fillMaxWidth().height(8.dp).clip(CircleShape), color = Color.White, trackColor = Color.White.copy(alpha = 0.3f), strokeCap = androidx.compose.ui.graphics.StrokeCap.Round, gapSize = 0.dp, drawStopIndicator = {})
            Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(text("noch ${(e - minute).coerceAtLeast(0)} min", "${(e - minute).coerceAtLeast(0)} min left"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 18.sp)
                Spacer(Modifier.weight(1f))
                val after = active.firstOrNull { it.start >= current.end }
                if (after != null) Text(text("Danach: ", "Next: ") + after.subject.ifBlank { after.longName } + (if (after.room.isNotBlank()) " · ${after.room}" else ""), color = Color.White.copy(alpha = 0.8f), maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1.5f), textAlign = androidx.compose.ui.text.style.TextAlign.End)
            }
        }
    }
}

@Composable
private fun TodayCard(text: Copy, today: List<Lesson>, now: LocalDateTime) {
    SpCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(Ico.calendar, null, tint = sp.text1)
            Text(text("Heute", "Today"), Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, color = sp.text1)
            Text(text("${today.size} Stunden", "${today.size} lessons"), color = sp.text2)
        }
        Spacer(Modifier.height(8.dp))
        if (today.isEmpty()) Text(text("Heute kein Unterricht.", "No lessons today."), color = sp.text2, modifier = Modifier.padding(vertical = 8.dp))
        today.forEach { l ->
            val tint = subjectTint(l.subject.ifBlank { l.longName }, sp.dark)
            val cancelled = l.status == "cancelled"
            val clock = now.hour * 100 + now.minute
            val current = !cancelled && l.start <= clock && clock < l.end
            val past = l.end <= clock
            val shape = RoundedCornerShape(14.dp)
            Row(
                Modifier.fillMaxWidth().padding(vertical = 3.dp).then(if (current) Modifier.clip(shape).background(sp.accent.copy(alpha = 0.10f)).border(1.5.dp, sp.accent, shape) else Modifier).padding(horizontal = 6.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(clockText(l.start), Modifier.width(44.dp), color = if (past) sp.text3 else sp.text2, fontWeight = FontWeight.Medium)
                Box(Modifier.width(4.dp).height(38.dp).clip(CircleShape).background(if (cancelled) sp.cancelled else tint.stripe))
                Column(Modifier.weight(1f)) {
                    Text(l.longName.ifBlank { l.subject }, fontWeight = FontWeight.SemiBold, color = if (past || cancelled) sp.text3 else sp.text1, maxLines = 1, overflow = TextOverflow.Ellipsis, textDecoration = if (cancelled) TextDecoration.LineThrough else null)
                    val sub = listOf(l.subject.takeIf { l.longName.isNotBlank() && it != l.longName }, l.room, l.teacher).filter { !it.isNullOrBlank() }.joinToString(" · ")
                    if (sub.isNotEmpty()) Text(sub, style = MaterialTheme.typography.bodySmall, color = sp.text3, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (cancelled) Text(text("Entfall", "Cancelled"), color = sp.cancelled, fontWeight = FontWeight.SemiBold, fontSize = 12.sp)
                else if (l.status == "changed") Text(text("Vertretung", "Changed"), color = sp.substitution, fontWeight = FontWeight.SemiBold, fontSize = 12.sp)
            }
        }
    }
}
