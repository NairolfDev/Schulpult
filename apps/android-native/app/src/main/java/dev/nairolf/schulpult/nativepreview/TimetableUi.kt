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
import androidx.compose.material.icons.outlined.ExpandMore
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.IsoFields
import java.util.Locale

private val dayFormat = DateTimeFormatter.BASIC_ISO_DATE
internal fun lessonDay(l: Lesson): LocalDate? = runCatching { LocalDate.parse(l.date.toString(), dayFormat) }.getOrNull()
internal fun clockText(value: Int) = "%02d:%02d".format(Locale.ROOT, value / 100, value % 100)
internal fun subjectKey(l: Lesson) = l.subject.ifBlank { l.longName }

@Composable
private fun rememberNow(): LocalDateTime {
    val state = produceState(LocalDateTime.now()) { while (true) { delay(30_000); value = LocalDateTime.now() } }
    return state.value
}

internal fun isPast(l: Lesson, now: LocalDateTime): Boolean {
    val day = lessonDay(l) ?: return false
    return day.isBefore(now.toLocalDate()) || (day == now.toLocalDate() && l.end <= now.hour * 100 + now.minute)
}

internal fun isCurrent(l: Lesson, now: LocalDateTime): Boolean =
    lessonDay(l) == now.toLocalDate() && l.status != "cancelled" && l.start <= now.hour * 100 + now.minute && now.hour * 100 + now.minute < l.end

/** Farbe des Status; steht nie allein, immer mit dem Wort. */
@Composable
@ReadOnlyComposable
internal fun statusColor(l: Lesson): Color = when (l.status) {
    "cancelled" -> sp.cancelled
    "changed" -> sp.substitution
    "roomChange" -> sp.roomChange
    "exam" -> sp.exam
    "extra" -> sp.special
    else -> sp.text2
}

/** Statuswort für Listen; null bei einer normalen Stunde. */
internal fun statusWord(l: Lesson, text: Copy): String? = when (l.status) {
    "cancelled" -> text("entfällt", "cancelled")
    "changed" -> text("Vertretung", "Substitution")
    "roomChange" -> text("Raum neu", "New room")
    "exam" -> text("Prüfung", "Exam")
    "extra" -> text("Zusatz", "Extra")
    else -> null
}

/** Dasselbe so kurz, dass es in eine Kachel passt. */
internal fun shortWord(l: Lesson, text: Copy): String? = shortWord(l.status, text)
internal fun shortWord(status: String, text: Copy): String? = when (status) {
    "cancelled" -> text("entfällt", "off")
    "changed" -> text("Suppl.", "Subst.")
    "roomChange" -> text("neu", "room")
    "exam" -> text("Test", "Exam")
    "extra" -> text("Zusatz", "Extra")
    else -> null
}

private fun weekNumber(week: LocalDate) = week.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR)
private fun weekRange(week: LocalDate, end: LocalDate, text: Copy): String {
    val month = DateTimeFormatter.ofPattern("MMM", text.locale)
    return if (text.english) {
        if (week.month == end.month) "${week.dayOfMonth}–${end.dayOfMonth} ${end.format(month)}"
        else "${week.dayOfMonth} ${week.format(month)} – ${end.dayOfMonth} ${end.format(month)}"
    } else {
        if (week.month == end.month) "${week.dayOfMonth}.–${end.dayOfMonth}. ${end.format(month)}"
        else "${week.dayOfMonth}. ${week.format(month)} – ${end.dayOfMonth}. ${end.format(month)}"
    }
}

@Composable
internal fun TimetableScreen(
    text: Copy, wide: Boolean, week: LocalDate, lessons: List<Lesson>, entry: SchoolStore.Entry,
    onWeek: (LocalDate) -> Unit, onToday: () -> Unit, onRetry: () -> Unit, onExportWeek: () -> Unit, onCalendar: (Lesson) -> Unit,
    hasNote: (Lesson) -> Boolean, onNote: ((Lesson) -> Unit)?,
) {
    val now = rememberNow()
    // null = selbst entscheiden: Tagesansicht, wenn die Woche nicht nebeneinander passt.
    var chosenMode by rememberSaveable { mutableStateOf<Boolean?>(null) }
    var selectedDate by rememberSaveable { mutableStateOf(LocalDate.now().toString()) }
    var detail by remember { mutableStateOf<Lesson?>(null) }
    var menu by remember { mutableStateOf(false) }
    val today = now.toLocalDate()
    val weekLessons = lessons.filter { l -> lessonDay(l)?.let { !it.isBefore(week) && !it.isAfter(week.plusDays(6)) } == true }
    val dayCount = if (weekLessons.any { lessonDay(it)?.dayOfWeek?.value ?: 0 >= 6 }) 7 else 5
    val dates = (0 until dayCount).map { week.plusDays(it.toLong()) }
    val day = runCatching { LocalDate.parse(selectedDate) }.getOrNull()?.takeIf { it in dates } ?: dates.firstOrNull { it == today } ?: dates.first()
    val end = week.plusDays((dayCount - 1).toLong())

    BoxWithConstraints(Modifier.fillMaxSize()) {
    val parallel = remember(weekLessons) { WeekLayout.rows(weekLessons).let { rows -> dates.maxOf { d -> WeekLayout.layoutDay(weekLessons.filter { lessonDay(it) == d }, rows).maxOfOrNull { it.columns } ?: 1 } } }
    val dayMode = chosenMode ?: !weekFits(sp.look, dates.size, parallel, maxWidth.value - if (wide) 312f else 0f, LocalDensity.current.fontScale)
    Column(Modifier.fillMaxSize()) {
        ScreenHeader(text("Stundenplan", "Timetable"), "${text("KW", "CW")} ${weekNumber(week)}, ${weekRange(week, end, text)}") {
            IconButton({ onWeek(week.minusWeeks(1)) }) { Icon(Ico.back, text("Vorherige Woche", "Previous week"), tint = sp.onHeader) }
            IconButton({ onWeek(week.plusWeeks(1)) }) { Icon(Ico.next, text("Nächste Woche", "Next week"), tint = sp.onHeader) }
            if (wide) SegmentedPill(
                options = listOf(text("Woche", "Week"), text("Tag", "Day")),
                selectedIndex = if (dayMode) 1 else 0,
                onSelect = { chosenMode = it == 1 },
                modifier = Modifier.padding(horizontal = 6.dp),
            ) else IconButton({ chosenMode = !dayMode }) { Icon(if (dayMode) Ico.plan else Ico.dayList, text("Woche/Tag", "Week/day"), tint = sp.onHeader) }
            Box {
                IconButton({ menu = true }) { Icon(Ico.more3, text("Mehr", "More"), tint = sp.onHeader) }
                DropdownMenu(menu, { menu = false }, containerColor = sp.surface) {
                    DropdownMenuItem({ Text(text("Heute", "Today"), color = sp.text1) }, { menu = false; onToday(); selectedDate = LocalDate.now().toString() })
                    DropdownMenuItem({ Text(text("Woche als Kalenderdatei speichern", "Save week as calendar file"), color = sp.text1) }, { menu = false; onExportWeek() }, enabled = weekLessons.any { it.status != "cancelled" })
                }
            }
        }
        standText(entry.snapshot?.at, text)?.let {
            Text(it, Modifier.padding(start = if (sp.look == Look.HEFT) 42.dp else 20.dp, end = 16.dp, top = 4.dp, bottom = 2.dp), style = MaterialTheme.typography.bodySmall, color = sp.text2)
        }
        val hint = loadHint(entry.state, text)
        if (entry.failure == LoadFailure.NETWORK) Banner(
            if (entry.snapshot != null) text("Aktualisierung fehlgeschlagen.", "Refresh failed.") else text("Diese Woche konnte nicht geladen werden.", "This week could not be loaded."),
            error = true, modifier = Modifier.padding(sp.page(top = 8.dp, bottom = 4.dp)),
        ) { TextButton(onRetry) { Text(text("Erneut versuchen", "Try again"), color = sp.accent) } }

        if (hint != null || weekLessons.isEmpty()) {
            Box(Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()).padding(16.dp), contentAlignment = Alignment.Center) {
                if (hint == null) EmptyStateCard(Ico.plan, text("Keine Stunden in dieser Woche", "No lessons this week"))
                else if (entry.failure != LoadFailure.NETWORK) Text(hint, color = sp.text2)
            }
        } else if (dayMode) {
            DayView(text, dates, day, weekLessons, now, hasNote, { selectedDate = it.toString() }, { detail = it }, Modifier.weight(1f))
        } else if (wide) {
            Row(Modifier.weight(1f).padding(end = 16.dp, bottom = 16.dp), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                WeekGrid(text, dates, weekLessons, now, true, hasNote, { detail = it }, Modifier.weight(1f))
                Column(Modifier.width(280.dp).verticalScroll(rememberScrollState())) { SpCard(Modifier.fillMaxWidth()) { LegendContent(text, weekLessons) } }
            }
        } else {
            WeekGrid(text, dates, weekLessons, now, false, hasNote, { detail = it }, Modifier.weight(1f))
            PhoneLegend(text, weekLessons)
        }
    }
    }
    detail?.let { l -> LessonDetail(text, l, wide, hasNote(l), onNote?.let { n -> { detail = null; n(l) } }, { detail = null; onCalendar(l) }, { detail = null }) }
}

@Composable
private fun DayView(text: Copy, dates: List<LocalDate>, day: LocalDate, lessons: List<Lesson>, now: LocalDateTime, hasNote: (Lesson) -> Boolean, onDay: (LocalDate) -> Unit, onLesson: (Lesson) -> Unit, modifier: Modifier) {
    val items = lessons.filter { lessonDay(it) == day }.sortedBy { it.start }
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            dates.forEach { d ->
                Pill(d.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, text.locale).removeSuffix("."), d == day, { onDay(d) }, Modifier.weight(1f), sub = "${d.dayOfMonth}.${d.monthValue}.")
            }
        }
        val side = if (sp.look == Look.BLOCK) PaddingValues(vertical = 8.dp) else sp.page(top = 12.dp, bottom = 16.dp)
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(side).widthIn(max = 760.dp)) {
            if (items.isEmpty()) EmptyStateCard(Ico.plan, text("Kein Unterricht an diesem Tag", "No lessons on this day"), modifier = if (sp.look == Look.BLOCK) Modifier.padding(16.dp) else Modifier)
            else DayList(text, items, now, hasNote, onLesson)
        }
    }
}

@Composable
private fun LegendEntry(label: String, color: Color, word: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(Modifier.widthIn(min = 72.dp)) { StatusPill(word, color) }
        Text(label, color = sp.text1, style = MaterialTheme.typography.bodyMedium)
    }
}

@Composable
private fun LegendContent(text: Copy, lessons: List<Lesson>) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(text("Legende", "Legend"), style = MaterialTheme.typography.titleMedium, color = sp.text1)
        Text(text("Status", "Status"), fontWeight = FontWeight.SemiBold, fontSize = 14.sp, color = sp.text2)
        LegendEntry(text("Entfall", "Cancelled"), sp.cancelled, shortWord("cancelled", text)!!)
        LegendEntry(text("Vertretung", "Substitution"), sp.substitution, shortWord("changed", text)!!)
        LegendEntry(text("Raumänderung", "Room change"), sp.roomChange, shortWord("roomChange", text)!!)
        LegendEntry(text("Prüfung", "Exam"), sp.exam, shortWord("exam", text)!!)
        LegendEntry(text("Zusatzstunde", "Extra lesson"), sp.special, shortWord("extra", text)!!)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.widthIn(min = 72.dp)) { Icon(Ico.note, null, Modifier.size(20.dp), tint = sp.homework) }
            Text(text("Hausübung fällig", "Homework due"), color = sp.text1, style = MaterialTheme.typography.bodyMedium)
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.widthIn(min = 72.dp)) {
                when (sp.look) {
                    Look.LINIE -> Box(Modifier.size(18.dp).clip(CircleShape).background(sp.now).border(3.dp, sp.onNow, CircleShape))
                    Look.HEFT -> Box(Modifier.size(28.dp, 22.dp).border(3.dp, sp.ruler, sp.tileShape))
                    Look.BLOCK -> Box(Modifier.size(28.dp, 22.dp).background(sp.now).border(4.dp, sp.onNow))
                }
            }
            Text(text("Aktuelle Stunde", "Current lesson"), color = sp.text1, style = MaterialTheme.typography.bodyMedium)
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.width(72.dp)) { Box(Modifier.size(10.dp).clip(CircleShape).background(sp.cancelled)) }
            Text(text("Aktuelle Uhrzeit", "Current time"), color = sp.text1, style = MaterialTheme.typography.bodyMedium)
        }
        val subjects = lessons.filter { subjectKey(it).isNotBlank() }.distinctBy { subjectKey(it).uppercase() }.sortedBy { subjectKey(it).lowercase() }
        if (subjects.isNotEmpty()) Text(text("Fächer diese Woche", "Subjects this week"), Modifier.padding(top = 6.dp), fontWeight = FontWeight.SemiBold, fontSize = 14.sp, color = sp.text2)
        subjects.forEach { l ->
            val (fill, on) = subjectPair(sp.look, sp.dark, subjectKey(l), UiPrefs.subjectColor(subjectKey(l)))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(subjectKey(l), Modifier.widthIn(min = 72.dp).background(fill, sp.tileShape).padding(horizontal = 8.dp, vertical = 4.dp), fontWeight = FontWeight.Bold, color = on, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (l.longName.isNotBlank() && l.longName != subjectKey(l)) Text(l.longName, color = sp.text1, style = MaterialTheme.typography.bodyMedium, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
private fun PhoneLegend(text: Copy, lessons: List<Lesson>) {
    var open by rememberSaveable { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().background(sp.surface)) {
        HorizontalDivider(color = sp.border, thickness = 1.dp)
        Row(Modifier.fillMaxWidth().clickable { open = !open }.padding(horizontal = 20.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            listOf(sp.cancelled, sp.substitution, sp.roomChange, sp.exam, sp.special, sp.homework).forEach { Box(Modifier.size(11.dp).clip(CircleShape).background(it)) }
            Text(text("Legende", "Legend"), Modifier.weight(1f).padding(start = 8.dp), fontWeight = FontWeight.SemiBold, fontSize = 15.sp, color = sp.text1)
            Icon(if (open) Icons.Outlined.ExpandMore else Ico.expand, null, tint = sp.text2)
        }
        if (open) Box(Modifier.heightIn(max = 280.dp).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 12.dp)) { LegendContent(text, lessons) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LessonDetail(text: Copy, l: Lesson, wide: Boolean, hasNote: Boolean, onNote: (() -> Unit)?, onCalendar: () -> Unit, onDismiss: () -> Unit) {
    val body: @Composable ColumnScope.() -> Unit = {
        val fill = subjectPair(sp.look, sp.dark, subjectKey(l), UiPrefs.subjectColor(subjectKey(l))).first
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.width(10.dp).height(48.dp).background(if (l.status == "cancelled") sp.cancelled else fill, sp.tileShape))
            Column(Modifier.weight(1f)) {
                Text(l.longName.ifBlank { l.subject }, style = MaterialTheme.typography.titleLarge, color = sp.text1)
                Text(listOfNotNull(lessonDay(l)?.format(DateTimeFormatter.ofPattern("EEEE, d. MMMM", text.locale)), "${clockText(l.start)}–${clockText(l.end)}").joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = sp.text2)
            }
        }
        Spacer(Modifier.height(14.dp))
        val status = when (l.status) { "cancelled" -> text("Entfällt", "Cancelled"); "changed" -> text("Vertretung / Änderung", "Substitution / change"); "roomChange" -> text("Raumänderung", "Room change"); "exam" -> text("Prüfung", "Exam"); "extra" -> text("Zusatzstunde", "Extra lesson"); else -> null }
        if (status != null) { Banner(status, error = l.status == "cancelled"); Spacer(Modifier.height(8.dp)) }
        listOf(text("Raum", "Room") to l.room, text("Lehrkraft", "Teacher") to l.teacher, text("Fach", "Subject") to l.subject).filter { it.second.isNotBlank() }.forEach { (k, v) ->
            Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(k, Modifier.width(100.dp), color = sp.text2, style = MaterialTheme.typography.bodyMedium)
                Text(v, color = sp.text1, fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.bodyMedium)
            }
        }
        LessonExtras(l, text)
        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (l.status != "cancelled") SoftButton(text("In Kalender öffnen", "Open in calendar"), onCalendar, icon = Ico.calendar)
            if (onNote != null && l.subject.isNotBlank()) SoftButton(text("Notiz", "Note") + if (hasNote) " ✓" else "", onNote, icon = Ico.note)
        }
    }
    if (wide) AlertDialog(onDismissRequest = onDismiss, containerColor = sp.surface, shape = sp.cardShape, confirmButton = { TextButton(onDismiss) { Text(text("Schließen", "Close"), color = sp.accent) } }, text = { Column(Modifier.verticalScroll(rememberScrollState()), content = body) })
    else ModalBottomSheet(onDismissRequest = onDismiss, containerColor = sp.surface, shape = RoundedCornerShape(topStart = sp.look.control.dp, topEnd = sp.look.control.dp)) { Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 24.dp).padding(bottom = 32.dp), content = body) }
}
