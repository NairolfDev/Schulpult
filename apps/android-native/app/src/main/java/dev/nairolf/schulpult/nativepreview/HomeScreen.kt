package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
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
    username: String, stand: String, questions: Int, states: Map<String, LoadState>,
    onOpen: (String) -> Unit, onSearch: () -> Unit, onRefresh: () -> Unit, onQuestions: () -> Unit, onProfile: () -> Unit, onChanged: () -> Unit,
    onCalendar: (Lesson) -> Unit = {},
    hasNote: (Lesson) -> Boolean = { false },
    onNote: ((Lesson) -> Unit)? = null,
) {
    var local by remember(cards) { mutableIntStateOf(0) }
    var customize by remember(cards) { mutableStateOf(false) }
    var detail by remember { mutableStateOf<Lesson?>(null) }
    val order = remember(cards, local, revision) { cards.order() }
    val hidden = remember(cards, local, revision) { cards.hidden() }
    val now by produceState(LocalDateTime.now()) { while (true) { delay(30_000); value = LocalDateTime.now() } }
    fun title(id: String) = when (id) {
        "now" -> text("Jetzt", "Now"); "day" -> text("Heute", "Today"); "news" -> text("Neuigkeiten", "News"); "absences" -> text("Fehlzeiten", "Absences")
        "exams" -> text("Prüfungen", "Exams"); "changes" -> text("Änderungen", "Changes"); "homework" -> text("Hausübungen", "Homework"); "eduvidual" -> "Eduvidual"
        "holidays" -> text("Ferien", "Holidays"); else -> text("Nachrichten", "Messages")
    }
    fun icon(id: String) = when (id) { "news" -> Ico.news; "absences" -> Ico.absences; "exams" -> Ico.exam; "changes" -> Ico.changes; "homework" -> Ico.homework; "eduvidual" -> Ico.edu; "holidays" -> Ico.holiday; else -> Ico.messages }
    @Composable fun cardAccent(id: String) = when (id) {
        "exams" -> sp.exam
        "changes" -> sp.substitution
        "homework" -> sp.homework
        "absences" -> sp.roomChange
        "holidays" -> sp.success
        else -> sp.accent
    }
    fun target(id: String) = when (id) { "absences" -> "absences"; "eduvidual" -> "courses"; "messages" -> "messages"; "news", "holidays" -> ""; else -> "timetable" }
    val visible = order.filter { it !in hidden }
    val today = lessons.distinctBy { listOf(it.id, it.date, it.start) }.filter { it.date == now.toLocalDate().format(DateTimeFormatter.BASIC_ISO_DATE).toInt() }.sortedBy { it.start }

    val card: @Composable (String) -> Unit = { id ->
        // „Keine …“ erst, wenn der Teil wirklich geladen wurde.
        val hint = states[id]?.let { loadHint(it, text) }
        when (id) {
            "now" -> NowCard(text, today, now, hint)
            "day" -> TodayCard(text, today, now, hint) { detail = it }
            else -> SecondaryHomeCard(id, title(id), icon(id), cardAccent(id), target(id), if (hint == null) content[id].orEmpty() else listOf(hint), text, onOpen)
        }
    }
    val questionCard: @Composable () -> Unit = {
        if (questions > 0) {
            val shape = RoundedCornerShape(24.dp)
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(shape)
                    .background(sp.accent.copy(alpha = if (sp.dark) 0.14f else 0.08f))
                    .border(1.dp, sp.accent.copy(alpha = 0.35f), shape)
                    .padding(horizontal = 18.dp, vertical = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(Ico.quiz, null, Modifier.size(24.dp), tint = sp.accent)
                    Text(
                        if (questions == 1) text("1 Frage zu deinen Prüfungen", "1 question about your exams")
                        else text("$questions Fragen zu deinen Prüfungen", "$questions questions about your exams"),
                        Modifier.weight(1f),
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 15.sp,
                        color = sp.text1,
                    )
                }
                PrimaryButton(
                    text("Jetzt beantworten", "Answer now"),
                    onQuestions,
                    modifier = Modifier.align(Alignment.End).heightIn(min = 44.dp),
                )
            }
        }
    }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 28.dp)) {
        Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 16.dp, top = 14.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                val name = firstNameOf(username)
                Text(
                    greeting(now.hour, text) + if (name.isNotBlank()) ", $name" else "",
                    style = MaterialTheme.typography.headlineMedium,
                    fontSize = 26.sp,
                    color = sp.text1,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    now.toLocalDate().format(DateTimeFormatter.ofPattern("EEEE, d. MMMM", text.locale)) + if (stand.isNotBlank()) " · $stand" else "",
                    style = MaterialTheme.typography.bodySmall,
                    fontSize = 13.sp,
                    color = sp.text2,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            IconButton(onSearch) { Icon(Ico.search, text("Suche", "Search"), tint = sp.text1) }
            IconButton(onRefresh) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = sp.text1) }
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
            Box(Modifier.fillMaxWidth().padding(top = 6.dp), contentAlignment = Alignment.Center) {
                Row(
                    Modifier
                        .clip(CircleShape)
                        .background(sp.surface)
                        .border(1.dp, sp.border, CircleShape)
                        .clickable { customize = true }
                        .padding(horizontal = 16.dp, vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Icon(Ico.tune, null, Modifier.size(16.dp), tint = sp.text2)
                    Text(text("Startkarten anpassen", "Customize home cards"), color = sp.text2, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
    detail?.let { l ->
        LessonDetail(text, l, wide, hasNote(l), onNote?.let { n -> { detail = null; n(l) } }, { detail = null; onCalendar(l) }, { detail = null })
    }
    if (customize) SpDialog(onDismissRequest = { customize = false }, title = { Text(text("Startkarten anpassen", "Customize home cards")) }, text = {
        Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            order.forEachIndexed { index, id ->
                Row(Modifier.fillMaxWidth().heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                    Switch(checked = id !in hidden, onCheckedChange = { on -> cards.setHidden(if (on) hidden - id else hidden + id); local++; onChanged() }, colors = spSwitchColors())
                    Text(title(id), Modifier.weight(1f).padding(start = 10.dp), color = sp.text1)
                    IconButton(onClick = { cards.move(id, -1); local++; onChanged() }, enabled = index > 0, modifier = Modifier.size(36.dp)) {
                        Icon(Ico.expand, text("Nach oben", "Move up"), tint = if (index > 0) sp.text1 else sp.text3)
                    }
                    IconButton(onClick = { cards.move(id, 1); local++; onChanged() }, enabled = index < order.lastIndex, modifier = Modifier.size(36.dp)) {
                        Icon(Ico.chevronDown, text("Nach unten", "Move down"), tint = if (index < order.lastIndex) sp.text1 else sp.text3)
                    }
                }
            }
        }
    }, confirmButton = { TextButton(onClick = { customize = false }) { Text(text("Fertig", "Done"), color = sp.accent) } },
        dismissButton = { TextButton(onClick = { cards.reset(); local++; onChanged() }) { Text(text("Zurücksetzen", "Reset"), color = sp.text2) } })
}

@Composable
private fun SecondaryHomeCard(
    id: String,
    title: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    accent: Color,
    target: String,
    lines: List<String>,
    text: Copy,
    onOpen: (String) -> Unit,
) {
    SpCard(Modifier.fillMaxWidth()) {
        Row(
            Modifier.fillMaxWidth().padding(bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            IconBadge(icon, accent, 34.dp)
            Text(title, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = sp.text1)
            if (target.isNotEmpty()) {
                Row(
                    Modifier
                        .clip(CircleShape)
                        .background(sp.nested)
                        .clickable { onOpen(target) }
                        .padding(horizontal = 10.dp, vertical = 5.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Text(text("Öffnen", "Open"), color = sp.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                    Icon(Ico.next, null, Modifier.size(14.dp), tint = sp.accent)
                }
            }
        }
        if (lines.isEmpty()) {
            val emptyHint = when (id) {
                "exams" -> text("Keine anstehenden Prüfungen.", "No upcoming exams.")
                "homework" -> text("Keine offenen Hausübungen.", "No open homework.")
                "changes" -> text("Keine anstehenden Änderungen.", "No upcoming changes.")
                "absences" -> text("Keine Fehlzeiten.", "No absences.")
                "eduvidual" -> text("Verbinde Eduvidual, um Kurse und Abgaben zu sehen.", "Connect Eduvidual to view courses and deadlines.")
                else -> text("Keine Einträge.", "No entries.")
            }
            Text(emptyHint, style = MaterialTheme.typography.bodySmall, color = sp.text3, modifier = Modifier.padding(vertical = 2.dp))
        } else {
            Column {
                lines.forEachIndexed { idx, raw ->
                    if (idx > 0) HorizontalDivider(color = sp.border, thickness = 1.dp, modifier = Modifier.padding(vertical = 2.dp))
                    val parts = raw.split(" · ")
                    val stripeColor = when {
                        id == "changes" && (raw.contains("Entfall", ignoreCase = true) || raw.contains("cancelled", ignoreCase = true)) -> sp.cancelled
                        id == "changes" && (raw.contains("Zusatz", ignoreCase = true) || raw.contains("extra", ignoreCase = true)) -> sp.special
                        else -> accent
                    }
                    if (id in setOf("exams", "homework", "changes") && parts.size >= 2) {
                        Row(
                            Modifier.fillMaxWidth().padding(vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Box(Modifier.width(3.dp).height(32.dp).clip(CircleShape).background(stripeColor))
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                val head = parts.drop(1).joinToString(" · ")
                                Text(head, color = sp.text1, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                Text(parts.first(), color = sp.text3, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    } else if (id == "messages" && idx == 0 && lines.size > 1) {
                        Text(raw, color = sp.accent, style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold, modifier = Modifier.padding(vertical = 6.dp))
                    } else if (id == "messages" && parts.size >= 2) {
                        Row(
                            Modifier.fillMaxWidth().padding(vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Box(Modifier.size(8.dp).clip(CircleShape).background(sp.accent))
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                                Text(parts.drop(1).joinToString(" · "), color = sp.text1, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(parts.first(), color = sp.text3, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    } else if (id == "absences") {
                        Row(
                            Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(sp.nested).padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Icon(Ico.absences, null, Modifier.size(18.dp), tint = accent)
                            Text(raw, color = sp.text1, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
                        }
                    } else if (id == "eduvidual" && raw.contains(": ")) {
                        val course = raw.substringBefore(": ")
                        val task = raw.substringAfter(": ")
                        Row(
                            Modifier.fillMaxWidth().padding(vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            Box(Modifier.width(3.dp).height(30.dp).clip(CircleShape).background(sp.accent))
                            Column(Modifier.weight(1f)) {
                                Text(task, color = sp.text1, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(course, color = sp.text3, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    } else {
                        Text(raw, color = sp.text1, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(vertical = 6.dp), maxLines = 3, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
    }
}

@Composable
private fun NowCard(text: Copy, today: List<Lesson>, now: LocalDateTime, hint: String?) {
    val clock = now.hour * 100 + now.minute
    val active = today.filter { it.status != "cancelled" }
    val current = active.firstOrNull { it.start <= clock && clock < it.end }
    val next = active.firstOrNull { it.start > clock }
    val shape = RoundedCornerShape(28.dp)
    Column(Modifier.fillMaxWidth().clip(shape).background(Brand.gradient).padding(22.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            val dotColor = if (current != null) Color(0xFF4ADE80) else Color.White.copy(alpha = 0.7f)
            Box(Modifier.size(16.dp).clip(CircleShape).background(dotColor.copy(alpha = 0.28f)), contentAlignment = Alignment.Center) {
                Box(Modifier.size(9.dp).clip(CircleShape).background(dotColor))
            }
            Text(
                if (current != null) text("JETZT", "NOW") else text("ALS NÄCHSTES", "UP NEXT"),
                color = Color.White.copy(alpha = 0.92f),
                fontWeight = FontWeight.Bold,
                letterSpacing = 1.4.sp,
                fontSize = 13.sp,
            )
        }
        val shown = current ?: next
        if (shown == null) {
            Spacer(Modifier.height(10.dp))
            Text(hint ?: if (today.isEmpty()) text("Heute kein Unterricht", "No lessons today") else text("Für heute ist Schluss", "Done for today"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = if (hint == null) 26.sp else 18.sp)
            return@Column
        }
        Spacer(Modifier.height(10.dp))
        Text(shown.longName.ifBlank { shown.subject }, color = Color.White, fontWeight = FontWeight.Bold, fontSize = 28.sp, lineHeight = 33.sp)
        val sub = listOf(shown.room, shown.teacher).filter { it.isNotBlank() }.joinToString(" · ")
        if (sub.isNotEmpty()) Text(sub, color = Color.White.copy(alpha = 0.85f), fontSize = 16.sp, modifier = Modifier.padding(top = 6.dp))
        Text("${clockText(shown.start)}–${clockText(shown.end)}", color = Color.White.copy(alpha = 0.85f), fontSize = 15.sp, modifier = Modifier.padding(top = 3.dp))
        if (current != null) {
            val s = current.start / 100 * 60 + current.start % 100
            val e = current.end / 100 * 60 + current.end % 100
            val minute = now.hour * 60 + now.minute
            val progress = if (e > s) ((minute - s).toFloat() / (e - s)).coerceIn(0f, 1f) else 0f
            LinearProgressIndicator(
                { progress },
                Modifier.padding(top = 18.dp).fillMaxWidth().height(10.dp).clip(CircleShape),
                color = Color.White,
                trackColor = Color.White.copy(alpha = 0.28f),
                strokeCap = androidx.compose.ui.graphics.StrokeCap.Round,
                gapSize = 0.dp,
                drawStopIndicator = {},
            )
            Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(text("noch ${(e - minute).coerceAtLeast(0)} min", "${(e - minute).coerceAtLeast(0)} min left"), color = Color.White, fontWeight = FontWeight.Bold, fontSize = 17.sp)
                Spacer(Modifier.weight(1f))
                val after = active.firstOrNull { it.start >= current.end }
                if (after != null) {
                    Text(
                        text("Danach: ", "Next: ") + after.subject.ifBlank { after.longName } + (if (after.room.isNotBlank()) " · ${after.room}" else " · ${clockText(after.start)}"),
                        color = Color.White.copy(alpha = 0.84f),
                        fontSize = 14.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1.4f),
                        textAlign = TextAlign.End,
                    )
                }
            }
        }
    }
}

@Composable
private fun TodayCard(text: Copy, today: List<Lesson>, now: LocalDateTime, hint: String?, onLesson: (Lesson) -> Unit) {
    val clock = now.hour * 100 + now.minute
    SpCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(Ico.calendar, null, Modifier.size(20.dp), tint = sp.text1)
            Text(text("Heute", "Today"), Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, color = sp.text1)
            if (hint == null) Text(text("${today.size} Stunden", "${today.size} lessons"), color = sp.text2, fontSize = 13.sp)
        }
        Spacer(Modifier.height(10.dp))
        if (today.isEmpty()) Text(hint ?: text("Heute kein Unterricht.", "No lessons today."), color = sp.text2, modifier = Modifier.padding(vertical = 8.dp))
        today.forEachIndexed { idx, l ->
            val tint = subjectTint(l.subject.ifBlank { l.longName }, sp.dark)
            val cancelled = l.status == "cancelled"
            val current = !cancelled && l.start <= clock && clock < l.end
            val prevCurrent = idx > 0 && today[idx - 1].let { it.status != "cancelled" && it.start <= clock && clock < it.end }
            val past = l.end <= clock
            val shape = RoundedCornerShape(16.dp)
            if (idx > 0 && !current && !prevCurrent) {
                HorizontalDivider(color = sp.border, thickness = 1.dp, modifier = Modifier.padding(start = 58.dp))
            }
            Row(
                Modifier
                    .fillMaxWidth()
                    .padding(vertical = if (current) 4.dp else 1.dp)
                    .clip(shape)
                    .then(if (current) Modifier.background(sp.accent.copy(alpha = if (sp.dark) 0.16f else 0.08f)).border(1.5.dp, sp.accent, shape) else Modifier)
                    .clickable { onLesson(l) }
                    .padding(horizontal = 8.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(clockText(l.start), Modifier.width(46.dp), color = if (past) sp.text3 else sp.text2, fontWeight = FontWeight.Medium, fontSize = 14.sp)
                Box(Modifier.width(4.dp).height(38.dp).clip(CircleShape).background(if (cancelled) sp.cancelled else if (current) sp.accent else tint.stripe))
                Column(Modifier.weight(1f)) {
                    Text(
                        l.longName.ifBlank { l.subject },
                        fontWeight = FontWeight.SemiBold,
                        color = if (past || cancelled) sp.text3 else sp.text1,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textDecoration = if (cancelled) TextDecoration.LineThrough else null,
                    )
                    val sub = listOf(l.subject.takeIf { l.longName.isNotBlank() && it != l.longName }, l.room, l.teacher).filter { !it.isNullOrBlank() }.joinToString(" · ")
                    if (sub.isNotEmpty()) Text(sub, style = MaterialTheme.typography.bodySmall, color = sp.text3, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (cancelled) StatusPill(text("Entfall", "Cancelled"), sp.cancelled)
                else if (l.status == "changed") StatusPill(text("Vertretung", "Changed"), sp.substitution)
            }
        }
    }
}
