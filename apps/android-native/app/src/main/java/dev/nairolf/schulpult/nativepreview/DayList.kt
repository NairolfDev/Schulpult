package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.LocalDateTime

/** Alle Stunden eines Tages, je Look anders gebaut. [lessons] ist nach Beginn sortiert und nicht leer; [onLesson] null = nur ansehen. */
@Composable
internal fun DayList(text: Copy, lessons: List<Lesson>, now: LocalDateTime, hasNote: (Lesson) -> Boolean, onLesson: ((Lesson) -> Unit)?, modifier: Modifier = Modifier) {
    Column(modifier.fillMaxWidth()) {
        when (sp.look) {
            Look.LINIE -> LineDay(text, lessons, now, hasNote, onLesson)
            Look.HEFT -> lessons.forEach { BookRow(text, it, now, hasNote(it), onLesson?.let { open -> { open(it) } }) }
            Look.BLOCK -> lessons.forEach { ColourBand(text, it, now, hasNote(it), onLesson?.let { open -> { open(it) } }) }
        }
    }
}

private fun Modifier.tappable(onClick: (() -> Unit)?) = if (onClick != null) clickable(onClick = onClick) else this

private fun where(l: Lesson) = listOf(l.subject.takeIf { l.longName.isNotBlank() && it != l.longName }, l.room, l.teacher).filter { !it.isNullOrBlank() }.joinToString(", ")

/** Fester Platz für die Uhrzeit, der mit der Systemschrift wächst. */
@Composable
private fun ClockColumn(value: String, color: Color, bold: Boolean = true) =
    Text(value, Modifier.widthIn(min = 52.dp), color = color, fontSize = 16.sp, fontWeight = if (bold) FontWeight.SemiBold else FontWeight.Normal, maxLines = 1, softWrap = false)

@Composable
private fun NoteIcon(tint: Color) = Icon(Ico.note, null, Modifier.size(20.dp), tint = tint)

// ---- Linienplan

private val RAIL = 44.dp
private val STATION = 16.dp

/** Abschnitt der Linie; [dashed] für Entfall. */
private fun DrawScope.rail(color: Color, from: Float, to: Float, width: Dp, dashed: Boolean, x: Float) {
    if (to <= from) return
    val w = (if (dashed) width / 2 else width).toPx()
    drawLine(color, Offset(x, from), Offset(x, to), w, pathEffect = if (dashed) PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 6.dp.toPx())) else null)
}

private fun DrawScope.station(fill: Color, ring: Color, x: Float, y: Float, radius: Dp, stroke: Dp) {
    drawCircle(fill, radius.toPx(), Offset(x, y)); drawCircle(ring, radius.toPx(), Offset(x, y), style = Stroke(stroke.toPx()))
}

@Composable
private fun LineDay(text: Copy, lessons: List<Lesson>, now: LocalDateTime, hasNote: (Lesson) -> Boolean, onLesson: ((Lesson) -> Unit)?) {
    val c = sp
    val clock = now.hour * 100 + now.minute
    val isToday = lessons.firstOrNull()?.let(::lessonDay) == now.toLocalDate()
    // „Du bist hier“ steht bei der laufenden Stunde, in der Pause nach der letzten vergangenen, vor und nach der Schule gar nicht.
    val taking = lessons.filter { it.status != "cancelled" }
    val here = if (!isToday || taking.none { it.start <= clock } || taking.none { it.end > clock }) -1
        else lessons.indexOfFirst { isCurrent(it, now) }.takeIf { it >= 0 } ?: lessons.indexOfLast { it.status != "cancelled" && it.start <= clock }
    lessons.forEachIndexed { i, l ->
        val color = subjectPair(c.look, c.dark, subjectKey(l), null).first
        val before = lessons.getOrNull(i - 1)
        val beforeColor = before?.let { subjectPair(c.look, c.dark, subjectKey(it), null).first }
        val cancelled = l.status == "cancelled"
        val past = isPast(l, now)
        val main = if (past || cancelled) c.text2 else c.text1
        Column(
            Modifier.fillMaxWidth().tappable(onLesson?.let { open -> { open(l) } }).drawBehind {
                val x = 20.dp.toPx(); val y = STATION.toPx()
                if (before != null) rail(if (before.status == "cancelled") c.cancelled else beforeColor!!, 0f, y, 14.dp, before.status == "cancelled", x)
                rail(if (cancelled) c.cancelled else color, y, size.height, 14.dp, cancelled, x)
                station(c.canvas, if (cancelled) c.cancelled else c.text1, x, y, 11.dp, 4.dp)
            }.padding(bottom = 18.dp),
        ) {
            Row(Modifier.fillMaxWidth().padding(start = RAIL, top = 4.dp).heightIn(min = 44.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ClockColumn(clockText(l.start), main)
                Column(Modifier.weight(1f)) {
                    Text(
                        lessonName(l), color = main, fontWeight = c.look.strong, fontSize = if (i == here && !past) 24.sp else 18.sp, lineHeight = if (i == here && !past) 27.sp else 22.sp,
                        maxLines = 3, overflow = TextOverflow.Ellipsis, textDecoration = if (cancelled) TextDecoration.LineThrough else null,
                    )
                    val sub = where(l)
                    if (sub.isNotEmpty()) Text(sub, color = if (past || cancelled) c.text2 else c.text1, style = MaterialTheme.typography.bodyMedium, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    statusWord(l, text)?.let { Text(it, color = statusColor(l), style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Bold) }
                }
                if (hasNote(l)) NoteIcon(c.homework)
            }
            if (i == here) Row(
                Modifier.fillMaxWidth().padding(top = 8.dp).heightIn(min = 32.dp).drawBehind {
                    val at = Offset(20.dp.toPx(), size.height / 2)
                    drawCircle(c.now, 16.dp.toPx(), at); drawCircle(c.onNow, 11.dp.toPx(), at)
                }.padding(start = RAIL),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(text("Du bist hier, ", "You are here, ") + clockText(clock), Modifier.background(c.text1, RoundedCornerShape(4.dp)).padding(horizontal = 12.dp, vertical = 6.dp), color = c.canvas, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
    val last = lessons.last()
    val end = taking.maxOfOrNull { it.end } ?: return
    val lastColor = if (last.status == "cancelled") c.cancelled else subjectPair(c.look, c.dark, subjectKey(last), null).first
    Text(
        "${clockText(end)} ${text("Schulschluss", "School ends")}",
        Modifier.fillMaxWidth().drawBehind {
            val x = 20.dp.toPx(); val y = STATION.toPx()
            rail(lastColor, 0f, y, 14.dp, last.status == "cancelled", x)
            drawCircle(c.text1, 13.dp.toPx(), Offset(x, y))
        }.padding(start = RAIL, top = 4.dp, bottom = 8.dp),
        color = c.text1, fontSize = 17.sp, lineHeight = 24.sp, fontWeight = c.look.strong,
    )
}

// ---- Schulheft

@Composable
private fun BookRow(text: Copy, l: Lesson, now: LocalDateTime, hasNote: Boolean, onClick: (() -> Unit)?) {
    val c = sp
    val fill = subjectPair(c.look, c.dark, subjectKey(l), null).first
    val cancelled = l.status == "cancelled"
    val past = isPast(l, now)
    val main = if (past || cancelled) c.text2 else c.text1
    Row(Modifier.fillMaxWidth().tappable(onClick).heightIn(min = 48.dp).padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        ClockColumn(clockText(l.start), main, bold = isCurrent(l, now))
        val spine = RoundedCornerShape(topStart = 1.dp, topEnd = 4.dp, bottomEnd = 4.dp, bottomStart = 1.dp)
        Box(
            Modifier.size(18.dp, 26.dp).then(if (cancelled) Modifier.border(2.dp, c.cancelled, spine) else Modifier.background(if (past) c.past else fill, spine))
                .drawBehind { if (!cancelled) drawRect(darker(if (past) c.past else fill, 0.24f), size = size.copy(width = 4.dp.toPx())) },
        )
        Column(Modifier.weight(1f)) {
            Text(lessonName(l), color = main, fontWeight = FontWeight.Bold, fontSize = 17.sp, lineHeight = 21.sp, maxLines = 2, overflow = TextOverflow.Ellipsis, textDecoration = if (cancelled) TextDecoration.LineThrough else null)
            val sub = where(l)
            if (sub.isNotEmpty()) Text(sub, color = c.text2, style = MaterialTheme.typography.bodySmall, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        if (hasNote) NoteIcon(c.homework)
        // Status als gelber Zettel, Entfall als rotes Wort.
        statusWord(l, text)?.let { word ->
            if (cancelled) Text(word, color = c.cancelled, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            else Text(word, Modifier.background(c.note).padding(horizontal = 6.dp, vertical = 2.dp), color = c.onNote, fontSize = 14.sp, fontWeight = FontWeight.Bold)
        }
    }
}

// ---- Farbblöcke

@Composable
private fun ColourBand(text: Copy, l: Lesson, now: LocalDateTime, hasNote: Boolean, onClick: (() -> Unit)?) {
    val c = sp
    val cancelled = l.status == "cancelled"
    val pair = subjectPair(c.look, c.dark, subjectKey(l), null)
    val (fill, on) = if (cancelled) Color.Transparent to c.cancelled else if (isPast(l, now)) c.past to c.text2 else pair
    val current = isCurrent(l, now)
    Row(
        Modifier.fillMaxWidth().background(fill)
            .then(if (cancelled) Modifier.border(2.dp, c.cancelled) else if (current) Modifier.border(4.dp, on) else Modifier)
            .tappable(onClick).heightIn(min = 72.dp).padding(horizontal = 20.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        ClockColumn(clockText(l.start), on)
        Column(Modifier.weight(1f)) {
            Text(lessonName(l), color = on, fontWeight = c.look.strong, fontSize = 20.sp, lineHeight = 24.sp, maxLines = 2, overflow = TextOverflow.Ellipsis, textDecoration = if (cancelled) TextDecoration.LineThrough else null)
            val sub = where(l)
            if (sub.isNotEmpty()) Text(sub, color = on, style = MaterialTheme.typography.bodyMedium, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        if (hasNote) NoteIcon(on)
        statusWord(l, text)?.let { word ->
            if (cancelled) Text(word, color = on, fontSize = 15.sp, fontWeight = FontWeight.Bold) else DarkPill(word)
        }
    }
}

/** Dunkle Pille der Farbblöcke, auf jeder Fachfarbe lesbar. */
@Composable
internal fun DarkPill(word: String, modifier: Modifier = Modifier) {
    val dark = lookTokens(Look.BLOCK, dark = true, amoled = false)
    Text(word, modifier.background(dark.canvas, RoundedCornerShape(9.dp)).padding(horizontal = 6.dp, vertical = 1.dp), color = dark.text1, fontSize = 13.sp, lineHeight = 17.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
}
