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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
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
private fun subjectKey(l: Lesson) = l.subject.ifBlank { l.longName }

@Composable
private fun rememberNow(): LocalDateTime {
    val state = produceState(LocalDateTime.now()) { while (true) { delay(30_000); value = LocalDateTime.now() } }
    return state.value
}

private fun isPast(l: Lesson, now: LocalDateTime): Boolean {
    val day = lessonDay(l) ?: return false
    return day.isBefore(now.toLocalDate()) || (day == now.toLocalDate() && l.end <= now.hour * 100 + now.minute)
}

private fun isCurrent(l: Lesson, now: LocalDateTime): Boolean =
    lessonDay(l) == now.toLocalDate() && l.status != "cancelled" && l.start <= now.hour * 100 + now.minute && now.hour * 100 + now.minute < l.end

private class StatusBadge(val icon: ImageVector, val color: Color)

@Composable
private fun badgeOf(l: Lesson): StatusBadge? = when (l.status) {
    "cancelled" -> StatusBadge(Ico.cancelled, sp.cancelled)
    "changed" -> StatusBadge(Ico.swap, sp.substitution)
    "roomChange" -> StatusBadge(Ico.room, sp.roomChange)
    "exam" -> StatusBadge(Ico.star, sp.exam)
    "extra" -> StatusBadge(Ico.star, sp.special)
    else -> null
}

@Composable
private fun BadgeDot(b: StatusBadge, size: Dp = 18.dp, modifier: Modifier = Modifier) {
    Box(modifier.size(size).clip(CircleShape).background(b.color), contentAlignment = Alignment.Center) { Icon(b.icon, null, Modifier.size(size * 0.66f), tint = Color.White) }
}

@Composable
private fun LessonTile(l: Lesson, now: LocalDateTime, hasNote: Boolean, compact: Boolean, onClick: () -> Unit, modifier: Modifier) {
    val tint = subjectTint(subjectKey(l), sp.dark)
    val cancelled = l.status == "cancelled"
    val current = isCurrent(l, now)
    val shape = RoundedCornerShape(12.dp)
    val bg = if (cancelled) sp.cancelled.copy(alpha = 0.10f) else if (current) sp.accent.copy(alpha = 0.16f) else tint.surface
    val border = if (cancelled) Modifier.border(1.5.dp, sp.cancelled.copy(alpha = 0.65f), shape) else if (current) Modifier.border(2.dp, sp.accent, shape) else Modifier
    val badge = badgeOf(l)
    Box(modifier.alpha(if (isPast(l, now) && !cancelled) sp.pastAlpha else 1f).clip(shape).background(sp.surface).background(bg).then(border).clickable(onClick = onClick)) {
        Box(Modifier.align(Alignment.CenterStart).width(3.dp).fillMaxHeight().background(if (cancelled) sp.cancelled else tint.stripe))
        Column(Modifier.fillMaxWidth().padding(start = 8.dp, top = 5.dp, end = 4.dp, bottom = 4.dp)) {
            Text(
                subjectKey(l),
                modifier = Modifier.padding(end = if (badge != null) 20.dp else 0.dp),
                fontWeight = FontWeight.Bold,
                fontSize = if (compact) 13.sp else 15.sp,
                color = if (cancelled) sp.text1 else tint.text,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                textDecoration = if (cancelled) TextDecoration.LineThrough else null,
            )
            if (l.room.isNotBlank()) {
                Text(
                    l.room,
                    fontSize = if (compact) 11.sp else 12.sp,
                    color = if (l.status == "changed" || l.status == "roomChange") sp.substitution else sp.text2,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    fontWeight = if (l.status == "changed" || l.status == "roomChange") FontWeight.Bold else FontWeight.Normal,
                )
            }
            if (l.teacher.isNotBlank()) {
                Text(
                    l.teacher,
                    modifier = Modifier.padding(end = if (hasNote) 16.dp else 0.dp),
                    fontSize = if (compact) 10.sp else 12.sp,
                    color = sp.text3,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (badge != null) BadgeDot(badge, 17.dp, Modifier.align(Alignment.TopEnd).padding(4.dp))
        if (hasNote) Box(Modifier.align(Alignment.BottomEnd).padding(4.dp).size(16.dp).clip(CircleShape).background(sp.homework), contentAlignment = Alignment.Center) {
            Icon(Ico.note, null, Modifier.size(11.dp), tint = Color.White)
        }
    }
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
    text: Copy, wide: Boolean, week: LocalDate, lessons: List<Lesson>, busy: Boolean, cacheTime: Instant?, loadFailed: Boolean,
    onWeek: (LocalDate) -> Unit, onToday: () -> Unit, onRetry: () -> Unit, onExportWeek: () -> Unit, onCalendar: (Lesson) -> Unit,
    hasNote: (Lesson) -> Boolean, onNote: ((Lesson) -> Unit)?,
) {
    val now = rememberNow()
    var dayMode by rememberSaveable { mutableStateOf(false) }
    var selectedDate by rememberSaveable { mutableStateOf(LocalDate.now().toString()) }
    var detail by remember { mutableStateOf<Lesson?>(null) }
    var menu by remember { mutableStateOf(false) }
    val today = now.toLocalDate()
    val weekLessons = lessons.filter { l -> lessonDay(l)?.let { !it.isBefore(week) && !it.isAfter(week.plusDays(6)) } == true }
    val dayCount = if (weekLessons.any { lessonDay(it)?.dayOfWeek?.value ?: 0 >= 6 }) 7 else 5
    val dates = (0 until dayCount).map { week.plusDays(it.toLong()) }
    val day = runCatching { LocalDate.parse(selectedDate) }.getOrNull()?.takeIf { it in dates } ?: dates.firstOrNull { it == today } ?: dates.first()
    val end = week.plusDays((dayCount - 1).toLong())

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(text("Stundenplan", "Timetable"), "${text("KW", "CW")} ${weekNumber(week)} · ${weekRange(week, end, text)}") {
            IconButton({ onWeek(week.minusWeeks(1)) }, enabled = !busy) { Icon(Ico.back, text("Vorherige Woche", "Previous week"), tint = sp.text1) }
            IconButton({ onWeek(week.plusWeeks(1)) }, enabled = !busy) { Icon(Ico.next, text("Nächste Woche", "Next week"), tint = sp.text1) }
            if (wide) SegmentedPill(
                options = listOf(text("Woche", "Week"), text("Tag", "Day")),
                selectedIndex = if (dayMode) 1 else 0,
                onSelect = { dayMode = it == 1 },
                modifier = Modifier.padding(horizontal = 6.dp),
            ) else IconButton({ dayMode = !dayMode }) { Icon(if (dayMode) Ico.plan else Ico.dayList, text("Woche/Tag", "Week/day"), tint = sp.text1) }
            Box {
                IconButton({ menu = true }) { Icon(Ico.more3, text("Mehr", "More"), tint = sp.text1) }
                DropdownMenu(menu, { menu = false }, containerColor = sp.surface) {
                    DropdownMenuItem({ Text(text("Heute", "Today"), color = sp.text1) }, { menu = false; onToday(); selectedDate = LocalDate.now().toString() }, enabled = !busy)
                    DropdownMenuItem({ Text(text("Woche als Kalenderdatei speichern", "Save week as calendar file"), color = sp.text1) }, { menu = false; onExportWeek() }, enabled = !busy && weekLessons.any { it.status != "cancelled" })
                }
            }
        }
        if (busy) LinearProgressIndicator(Modifier.fillMaxWidth().padding(horizontal = 20.dp), color = sp.accent, trackColor = sp.nested)
        cacheTime?.let { at ->
            val stamp = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.SHORT).withLocale(text.locale).withZone(ZoneId.systemDefault()).format(at)
            Banner(text("Gespeicherter Stand vom $stamp", "Saved snapshot from $stamp"), modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
        }
        if (loadFailed) Banner(
            if (cacheTime != null) text("Aktualisierung fehlgeschlagen.", "Refresh failed.") else text("Aktualisierung fehlgeschlagen. Für diese Woche gibt es keinen gespeicherten Stand.", "Refresh failed. There is no saved snapshot for this week."),
            error = true, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp),
        ) { TextButton(onRetry, enabled = !busy) { Text(text("Erneut versuchen", "Try again"), color = sp.accent) } }

        if (!busy && weekLessons.isEmpty() && !loadFailed) {
            Box(Modifier.fillMaxWidth().weight(1f).padding(16.dp), contentAlignment = Alignment.Center) {
                EmptyStateCard(Ico.plan, text("Keine Stunden in dieser Woche", "No lessons this week"))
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
    detail?.let { l -> LessonDetail(text, l, wide, hasNote(l), onNote?.let { n -> { detail = null; n(l) } }, { detail = null; onCalendar(l) }, { detail = null }) }
}

@Composable
private fun DayHeaderCell(day: LocalDate, today: Boolean, text: Copy, modifier: Modifier = Modifier) {
    val label = day.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, text.locale).removeSuffix(".").uppercase(text.locale).take(2)
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(label, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = if (today) sp.accent else sp.text3)
        Spacer(Modifier.height(4.dp))
        Box(Modifier.clip(CircleShape).background(if (today) sp.accent else Color.Transparent).padding(horizontal = 10.dp, vertical = 4.dp)) {
            Text("${day.dayOfMonth}.${day.monthValue}.", fontSize = 13.sp, fontWeight = FontWeight.Bold, color = if (today) sp.onAccent else sp.text1, maxLines = 1)
        }
    }
}

@Composable
internal fun WeekGrid(text: Copy, dates: List<LocalDate>, lessons: List<Lesson>, now: LocalDateTime, wide: Boolean, hasNote: (Lesson) -> Boolean, onLesson: (Lesson) -> Unit, modifier: Modifier) {
    val rows = remember(lessons) { WeekLayout.rows(lessons) }
    val rowH = if (wide) 76f else 64f
    val gap = 8f
    val timeW = if (wide) 52.dp else 44.dp
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().padding(start = timeW, end = 4.dp, bottom = 6.dp)) {
            dates.forEach { DayHeaderCell(it, it == now.toLocalDate(), text, Modifier.weight(1f)) }
        }
        HorizontalDivider(color = sp.border, thickness = 1.dp)
        Row(Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()).padding(top = 6.dp, bottom = 12.dp)) {
            Box(Modifier.width(timeW).height(WeekLayout.total(rows, rowH).dp)) {
                rows.forEachIndexed { i, r ->
                    val top = WeekLayout.top(rows, i, rowH, gap)
                    Text(clockText(r.start / 60 * 100 + r.start % 60), Modifier.offset(y = top.dp).padding(start = 6.dp), fontSize = 11.sp, color = sp.text3, maxLines = 1)
                    val nextStart = rows.getOrNull(i + 1)?.start
                    if (nextStart == null || nextStart > r.end) {
                        Text(clockText(r.end / 60 * 100 + r.end % 60), Modifier.offset(y = (top + rowH - 14).dp).padding(start = 6.dp), fontSize = 10.sp, color = sp.text3, maxLines = 1)
                    }
                }
            }
            BoxWithConstraints(Modifier.weight(1f).padding(end = 6.dp).height(WeekLayout.total(rows, rowH).dp)) {
                val colW = maxWidth / dates.size
                val slotShape = RoundedCornerShape(12.dp)
                val emptyFill = sp.nested.copy(alpha = if (sp.dark) 0.42f else 0.55f)
                // Dezente Platzhalter für freie Stunden wie im Flutter-Wochenplan.
                dates.indices.forEach { di ->
                    rows.indices.forEach { ri ->
                        val top = WeekLayout.top(rows, ri, rowH, gap)
                        Box(
                            Modifier
                                .offset(x = colW * di + 2.dp, y = top.dp + 1.dp)
                                .size(colW - 4.dp, (rowH - 2f).dp)
                                .clip(slotShape)
                                .background(emptyFill),
                        )
                    }
                }
                val todayIndex = dates.indexOf(now.toLocalDate())
                val nowLineY = if (todayIndex >= 0) WeekLayout.nowY(rows, now.hour * 60 + now.minute, rowH, gap) else null
                // Rote Zeitlinie dezent hinter den Kacheln, damit Fachtexte sauber lesbar bleiben.
                if (nowLineY != null) {
                    Box(Modifier.offset(x = colW * todayIndex, y = nowLineY.dp - 0.75.dp).width(colW).height(1.5.dp).background(sp.cancelled.copy(alpha = 0.7f)))
                }
                dates.forEachIndexed { di, date ->
                    val placements = WeekLayout.layoutDay(lessons.filter { lessonDay(it) == date }, rows)
                    placements.forEach { p ->
                        val top = WeekLayout.top(rows, p.span.first, rowH, gap)
                        val h = WeekLayout.height(rows, p.span, rowH, gap)
                        val slotW = colW / p.columns
                        val xOff = colW * di + slotW * p.column + 2.dp
                        val tileW = (slotW - if (p.columns > 1) 3.dp else 4.dp).coerceAtLeast(18.dp)
                        LessonTile(
                            p.lesson, now, hasNote(p.lesson), !wide || p.columns > 1,
                            { onLesson(p.lesson) },
                            Modifier.offset(x = xOff, y = top.dp + 1.dp).size(tileW, (h - 2f).dp),
                        )
                    }
                }
                if (nowLineY != null) {
                    Box(Modifier.offset(x = colW * todayIndex - 3.dp, y = nowLineY.dp - 4.dp).size(8.dp).clip(CircleShape).background(sp.cancelled))
                }
            }
        }
    }
}

@Composable
private fun DayView(text: Copy, dates: List<LocalDate>, day: LocalDate, lessons: List<Lesson>, now: LocalDateTime, hasNote: (Lesson) -> Boolean, onDay: (LocalDate) -> Unit, onLesson: (Lesson) -> Unit, modifier: Modifier) {
    val items = lessons.filter { lessonDay(it) == day }.sortedBy { it.start }
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            dates.forEach { d ->
                Pill(d.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, text.locale).removeSuffix("."), d == day, { onDay(d) }, Modifier.weight(1f), sub = "${d.dayOfMonth}.${d.monthValue}.")
            }
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(16.dp).widthIn(max = 760.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (items.isEmpty()) EmptyStateCard(Ico.plan, text("Kein Unterricht an diesem Tag", "No lessons on this day"))
            items.forEach { l -> DayLessonRow(text, l, now, hasNote(l)) { onLesson(l) } }
        }
    }
}

@Composable
internal fun DayLessonRow(text: Copy, l: Lesson, now: LocalDateTime, hasNote: Boolean = false, onClick: () -> Unit) {
    val tint = subjectTint(subjectKey(l), sp.dark)
    val cancelled = l.status == "cancelled"
    val current = isCurrent(l, now)
    val past = isPast(l, now) && !cancelled
    val shape = RoundedCornerShape(18.dp)
    Row(
        Modifier.fillMaxWidth().alpha(if (past) sp.pastAlpha else 1f).clip(shape).background(if (cancelled) sp.cancelled.copy(alpha = 0.08f) else sp.surface)
            .border(if (current) 2.dp else 1.dp, if (current) sp.accent else if (cancelled) sp.cancelled.copy(alpha = 0.6f) else sp.border, shape).clickable(onClick = onClick).padding(14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.width(48.dp)) {
            Text(clockText(l.start), fontWeight = FontWeight.SemiBold, color = sp.text1, fontSize = 15.sp)
            Text(clockText(l.end), color = sp.text3, fontSize = 12.sp)
        }
        Box(Modifier.width(4.dp).height(40.dp).clip(CircleShape).background(if (cancelled) sp.cancelled else tint.stripe))
        Column(Modifier.weight(1f)) {
            Text(l.longName.ifBlank { l.subject }, fontWeight = FontWeight.SemiBold, color = sp.text1, maxLines = 2, overflow = TextOverflow.Ellipsis, textDecoration = if (cancelled) TextDecoration.LineThrough else null)
            val sub = listOf(l.subject.takeIf { l.longName.isNotBlank() && it != l.longName }, l.room, l.teacher).filter { !it.isNullOrBlank() }.joinToString(" · ")
            if (sub.isNotEmpty()) Text(sub, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (hasNote) Icon(Ico.note, null, Modifier.size(18.dp), tint = sp.homework)
        badgeOf(l)?.let { BadgeDot(it, 22.dp) }
    }
}

@Composable
private fun LegendEntry(label: String, color: Color, icon: ImageVector?) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(Modifier.size(width = 28.dp, height = 22.dp).clip(RoundedCornerShape(6.dp)).background(color.copy(alpha = 0.14f)), contentAlignment = Alignment.CenterStart) {
            Box(Modifier.width(3.dp).fillMaxHeight().background(color))
            if (icon != null) Icon(icon, null, Modifier.align(Alignment.Center).padding(start = 2.dp).size(13.dp), tint = color)
        }
        Text(label, color = sp.text1, fontSize = 14.sp)
    }
}

@Composable
private fun LegendContent(text: Copy, lessons: List<Lesson>) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(text("Legende", "Legend"), style = MaterialTheme.typography.titleMedium, color = sp.text1)
        Text(text("Status", "Status"), fontWeight = FontWeight.SemiBold, fontSize = 13.sp, color = sp.text2)
        LegendEntry(text("Entfall", "Cancelled"), sp.cancelled, Ico.cancelled)
        LegendEntry(text("Vertretung", "Substitution"), sp.substitution, Ico.swap)
        LegendEntry(text("Raumänderung", "Room change"), sp.roomChange, Ico.room)
        LegendEntry(text("Prüfung", "Exam"), sp.exam, Ico.star)
        LegendEntry(text("Zusatzstunde", "Extra lesson"), sp.special, Ico.star)
        LegendEntry(text("Hausübung fällig", "Homework due"), sp.homework, Ico.note)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.size(width = 28.dp, height = 22.dp).clip(RoundedCornerShape(6.dp)).border(2.dp, sp.accent, RoundedCornerShape(6.dp)))
            Text(text("Aktuelle Stunde", "Current lesson"), color = sp.text1, fontSize = 14.sp)
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Box(Modifier.size(width = 28.dp, height = 22.dp), contentAlignment = Alignment.Center) { Box(Modifier.fillMaxWidth().height(2.dp).background(sp.cancelled)) }
            Text(text("Aktuelle Uhrzeit", "Current time"), color = sp.text1, fontSize = 14.sp)
        }
        val subjects = lessons.filter { subjectKey(it).isNotBlank() }.distinctBy { subjectKey(it).uppercase() }.sortedBy { subjectKey(it).lowercase() }
        if (subjects.isNotEmpty()) Text(text("Fächer diese Woche", "Subjects this week"), Modifier.padding(top = 6.dp), fontWeight = FontWeight.SemiBold, fontSize = 13.sp, color = sp.text2)
        subjects.forEach { l ->
            val t = subjectTint(subjectKey(l), sp.dark)
            Row(Modifier.clip(RoundedCornerShape(10.dp)).background(t.surface).height(IntrinsicSize.Min), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.width(3.dp).fillMaxHeight().background(t.stripe))
                Text(subjectKey(l), Modifier.padding(start = 8.dp, top = 5.dp, bottom = 5.dp), fontWeight = FontWeight.Bold, color = t.text, fontSize = 14.sp)
                if (l.longName.isNotBlank() && l.longName != subjectKey(l)) Text(l.longName, Modifier.padding(start = 8.dp, end = 8.dp), color = t.text, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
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
            Text(text("Legende", "Legend"), Modifier.weight(1f).padding(start = 8.dp), fontWeight = FontWeight.SemiBold, fontSize = 14.sp, color = sp.text1)
            Icon(if (open) Icons.Outlined.ExpandMore else Ico.expand, null, tint = sp.text2)
        }
        if (open) Box(Modifier.heightIn(max = 280.dp).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 12.dp)) { LegendContent(text, lessons) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun LessonDetail(text: Copy, l: Lesson, wide: Boolean, hasNote: Boolean, onNote: (() -> Unit)?, onCalendar: () -> Unit, onDismiss: () -> Unit) {
    val body: @Composable ColumnScope.() -> Unit = {
        val tint = subjectTint(subjectKey(l), sp.dark)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Box(Modifier.width(5.dp).height(46.dp).clip(CircleShape).background(if (l.status == "cancelled") sp.cancelled else tint.stripe))
            Column(Modifier.weight(1f)) {
                Text(l.longName.ifBlank { l.subject }, style = MaterialTheme.typography.titleLarge, color = sp.text1)
                Text(listOfNotNull(lessonDay(l)?.format(DateTimeFormatter.ofPattern("EEEE, d. MMMM", text.locale)), "${clockText(l.start)}–${clockText(l.end)}").joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = sp.text2)
            }
            badgeOf(l)?.let { BadgeDot(it, 28.dp) }
        }
        Spacer(Modifier.height(14.dp))
        val status = when (l.status) { "cancelled" -> text("Entfällt", "Cancelled"); "changed" -> text("Vertretung / Änderung", "Substitution / change"); "roomChange" -> text("Raumänderung", "Room change"); "exam" -> text("Prüfung", "Exam"); "extra" -> text("Zusatzstunde", "Extra lesson"); else -> null }
        if (status != null) { Banner(status, error = l.status == "cancelled"); Spacer(Modifier.height(8.dp)) }
        listOf(text("Raum", "Room") to l.room, text("Lehrkraft", "Teacher") to l.teacher, text("Fach", "Subject") to l.subject).filter { it.second.isNotBlank() }.forEach { (k, v) ->
            Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(k, Modifier.width(100.dp), color = sp.text2, fontSize = 14.sp)
                Text(v, color = sp.text1, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
            }
        }
        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (l.status != "cancelled") SoftButton(text("In Kalender öffnen", "Open in calendar"), onCalendar, icon = Ico.calendar)
            if (onNote != null && l.subject.isNotBlank()) SoftButton(text("Notiz", "Note") + if (hasNote) " ✓" else "", onNote, icon = Ico.note)
        }
    }
    if (wide) AlertDialog(onDismissRequest = onDismiss, containerColor = sp.surface, shape = RoundedCornerShape(24.dp), confirmButton = { TextButton(onDismiss) { Text(text("Schließen", "Close"), color = sp.accent) } }, text = { Column(content = body) })
    else ModalBottomSheet(onDismissRequest = onDismiss, containerColor = sp.surface, shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp)) { Column(Modifier.padding(horizontal = 24.dp).padding(bottom = 32.dp), content = body) }
}
