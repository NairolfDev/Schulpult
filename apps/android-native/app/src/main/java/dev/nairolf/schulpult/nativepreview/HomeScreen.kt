package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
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

/** Start: Kopf mit Gruß und Jetzt, Heute-Liste und die übrigen Startkarten; breit in zwei Spalten. */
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
    val all = lessons.distinctBy { listOf(it.id, it.date, it.start) }
    val state = nowState(all, now)
    val today = all.filter { it.date == now.toLocalDate().format(DateTimeFormatter.BASIC_ISO_DATE).toInt() }.sortedBy { it.start }

    val card: @Composable (String) -> Unit = { id ->
        // „Keine …“ erst, wenn der Teil wirklich geladen wurde.
        val hint = states[id]?.let { loadHint(it, text) }
        when (id) {
            "now" -> NowBlock(state, text, hint)
            "day" -> TodayCard(text, today, now, hint, hasNote) { detail = it }
            else -> SecondaryHomeCard(id, title(id), icon(id), cardAccent(id), target(id), if (hint == null) content[id].orEmpty() else listOf(hint), text, onOpen)
        }
    }
    val questionCard: @Composable () -> Unit = {
        if (questions > 0) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(sp.surface, sp.cardShape)
                    .border(2.dp, sp.accent, sp.cardShape)
                    .padding(horizontal = 16.dp, vertical = 16.dp),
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
                    modifier = Modifier.align(Alignment.End),
                )
            }
        }
    }

    // Linie und Farbblock tragen „Jetzt“ im Kopf, solange es die erste Karte ist. Sonst steht der Block an seinem gewählten Platz.
    val merged = sp.look != Look.HEFT && visible.firstOrNull() == "now"
    val (fill, on) = if (merged) nowColors(sp, state) else sp.header to sp.onHeader
    val scroll = rememberScrollState()
    val barHeight = WindowInsets.statusBars.getTop(LocalDensity.current)
    // Der Kopf scrollt mit; danach deckt ein Streifen den Inhalt hinter der Uhrzeit ab.
    var headerHeight by remember { mutableIntStateOf(Int.MAX_VALUE) }
    val covered by remember(barHeight) { derivedStateOf { scroll.value > headerHeight - barHeight } }
    SystemBars(status = if (covered) sp.canvas else fill)
    Box(Modifier.fillMaxSize()) {
    Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(bottom = 28.dp)) {
        Column(
            Modifier.onSizeChanged { headerHeight = it.height }.fillMaxWidth().then(if (merged) Modifier.background(fill).then(if (sp.look == Look.BLOCK) Modifier.elapsedFill(state, fill, on) else Modifier) else Modifier)
                .headerArea(if (merged) Color.Transparent else fill).padding(start = if (sp.look == Look.HEFT) 42.dp else 20.dp, end = 12.dp, top = 12.dp, bottom = if (merged) 18.dp else 12.dp),
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    val name = firstNameOf(username)
                    // Trägt der Kopf die große Zahl, tritt der Gruß zurück.
                    Text(
                        greeting(now.hour, text) + if (name.isNotBlank()) ", $name" else "",
                        style = if (merged) MaterialTheme.typography.titleMedium else MaterialTheme.typography.headlineSmall,
                        color = on, maxLines = 3, overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        now.toLocalDate().format(DateTimeFormatter.ofPattern("EEEE, d. MMMM", text.locale)) + if (stand.isNotBlank()) " · $stand" else "",
                        style = MaterialTheme.typography.bodyMedium, color = if (sp.look == Look.HEFT) sp.text2 else on, maxLines = 3, overflow = TextOverflow.Ellipsis,
                    )
                }
                IconButton(onSearch) { Icon(Ico.search, text("Suche", "Search"), tint = on) }
                IconButton(onRefresh) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = on) }
                Box(Modifier.size(48.dp).clip(CircleShape).clickable(onClickLabel = text("Profil", "Profile"), onClick = onProfile), contentAlignment = Alignment.Center) {
                    if (sp.look == Look.HEFT) Avatar(initialsOf(username), 40.dp) else Avatar(initialsOf(username), 40.dp, fill = on, on = fill)
                }
            }
            if (merged) NowBlock(state, text, states["now"]?.let { loadHint(it, text) }, Modifier.padding(top = if (sp.look == Look.BLOCK) 28.dp else 12.dp, end = 8.dp), bare = true)
        }
        // Das Heft liegt über dem roten Rand, die Farbbänder gehen bis an die Kante.
        @Composable fun place(id: String) = Box(
            when {
                id == "now" && sp.look == Look.HEFT -> Modifier.padding(start = 16.dp, end = 12.dp)
                id == "day" && sp.look == Look.BLOCK && !wide -> Modifier
                else -> Modifier.padding(start = sp.sideStart, end = 16.dp)
            },
        ) { card(id) }
        Column(Modifier.padding(top = if (sp.look == Look.HEFT) 4.dp else 16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            if (questions > 0) Box(Modifier.padding(start = sp.sideStart, end = 16.dp)) { questionCard() }
            val rest = if (merged) visible - "now" else visible
            if (wide) {
                val left = rest.filter { it == "now" || it == "day" }
                val right = rest - left.toSet()
                Row(verticalAlignment = Alignment.Top) {
                    if (left.isNotEmpty()) Column(Modifier.weight(1.15f), verticalArrangement = Arrangement.spacedBy(16.dp)) { left.forEach { place(it) } }
                    if (right.isNotEmpty()) Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(16.dp)) { right.forEach { place(it) } }
                }
            } else rest.forEach { place(it) }
            Box(Modifier.fillMaxWidth().padding(top = 6.dp), contentAlignment = Alignment.Center) {
                Row(
                    Modifier
                        .clip(sp.controlShape)
                        .background(sp.surface)
                        .border(1.dp, sp.border, sp.controlShape)
                        .clickable { customize = true }
                        .heightIn(min = 48.dp)
                        .padding(horizontal = 16.dp, vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Icon(Ico.tune, null, Modifier.size(16.dp), tint = sp.text2)
                    Text(text("Startkarten anpassen", "Customize home cards"), color = sp.text2, style = MaterialTheme.typography.labelLarge)
                }
            }
        }
    }
    if (covered) Spacer(Modifier.fillMaxWidth().background(sp.canvas).statusBarsPadding())
    }
    detail?.let { l ->
        LessonDetail(text, l, wide, hasNote(l), onNote?.let { n -> { detail = null; n(l) } }, { detail = null; onCalendar(l) }, { detail = null })
    }
    if (customize) SpDialog(onDismissRequest = { customize = false }, title = { Text(text("Startkarten anpassen", "Customize home cards")) }, text = {
        Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            order.forEachIndexed { index, id ->
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                    Switch(checked = id !in hidden, onCheckedChange = { on -> cards.setHidden(if (on) hidden - id else hidden + id); local++; onChanged() }, colors = spSwitchColors())
                    Text(title(id), Modifier.weight(1f).padding(start = 10.dp), color = sp.text1)
                    IconButton(onClick = { cards.move(id, -1); local++; onChanged() }, enabled = index > 0, modifier = Modifier.size(48.dp)) {
                        Icon(Ico.expand, text("Nach oben", "Move up"), tint = if (index > 0) sp.text1 else sp.text2)
                    }
                    IconButton(onClick = { cards.move(id, 1); local++; onChanged() }, enabled = index < order.lastIndex, modifier = Modifier.size(48.dp)) {
                        Icon(Ico.chevronDown, text("Nach unten", "Move down"), tint = if (index < order.lastIndex) sp.text1 else sp.text2)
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
                        .clip(sp.controlShape)
                        .clickable { onOpen(target) }
                        .heightIn(min = 48.dp)
                        .padding(horizontal = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Text(text("Öffnen", "Open"), color = sp.accent, style = MaterialTheme.typography.labelLarge)
                    Icon(Ico.next, null, Modifier.size(18.dp), tint = sp.accent)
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
            Text(emptyHint, style = MaterialTheme.typography.bodySmall, color = sp.text2, modifier = Modifier.padding(vertical = 2.dp))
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
                                Text(parts.first(), color = sp.text2, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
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
                                Text(parts.first(), color = sp.text2, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                    } else if (id == "absences") {
                        Row(
                            Modifier.fillMaxWidth().clip(sp.controlShape).background(sp.nested).padding(horizontal = 12.dp, vertical = 10.dp),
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
                                Text(course, color = sp.text2, style = MaterialTheme.typography.bodySmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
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

/** Überschrift „Heute“ und darunter die Stunden im Aufbau des Looks. */
@Composable
private fun TodayCard(text: Copy, today: List<Lesson>, now: LocalDateTime, hint: String?, hasNote: (Lesson) -> Boolean, onLesson: (Lesson) -> Unit) {
    Column(Modifier.fillMaxWidth()) {
        Row(Modifier.padding(horizontal = if (sp.look == Look.BLOCK) 20.dp else 0.dp).padding(bottom = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(text("Heute", "Today"), Modifier.weight(1f), style = MaterialTheme.typography.titleLarge, color = sp.text1)
            if (hint == null) Text(if (today.size == 1) text("1 Stunde", "1 lesson") else text("${today.size} Stunden", "${today.size} lessons"), color = sp.text2, style = MaterialTheme.typography.bodyMedium)
        }
        if (today.isEmpty()) Text(hint ?: text("Heute kein Unterricht.", "No lessons today."), color = sp.text2, modifier = Modifier.padding(horizontal = if (sp.look == Look.BLOCK) 20.dp else 0.dp).padding(vertical = 8.dp))
        else DayList(text, today, now, hasNote, onLesson)
    }
}
