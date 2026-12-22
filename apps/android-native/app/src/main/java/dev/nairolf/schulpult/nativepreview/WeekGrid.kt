package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.LocalDate
import java.time.LocalDateTime

@Composable
private fun DayHeaderCell(day: LocalDate, today: Boolean, text: Copy, modifier: Modifier = Modifier) {
    val c = sp
    val label = day.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, text.locale).removeSuffix(".").take(2)
    val (fill, on) = if (!today) Color.Transparent to c.text1 else if (c.look == Look.HEFT) c.ruler to c.onRuler else c.text1 to c.canvas
    val shape = RoundedCornerShape(if (c.look == Look.BLOCK) 10.dp else 4.dp)
    Box(modifier.heightIn(min = 34.dp).padding(horizontal = 1.dp).background(fill, shape).padding(vertical = 6.dp), contentAlignment = Alignment.Center) {
        Text("$label ${day.dayOfMonth}.", fontSize = 15.sp, lineHeight = 19.sp, fontWeight = FontWeight.Bold, color = on, textAlign = TextAlign.Center, maxLines = 2)
    }
}

/** Wochenraster: eine Spalte je Tag, gleichzeitige Stunden nebeneinander. Linie und Kachel je Look anders. */
@Composable
internal fun WeekGrid(text: Copy, dates: List<LocalDate>, lessons: List<Lesson>, now: LocalDateTime, wide: Boolean, hasNote: (Lesson) -> Boolean, onLesson: (Lesson) -> Unit, modifier: Modifier) {
    val c = sp
    val rows = remember(lessons) { WeekLayout.rows(lessons) }
    // Zeilen wachsen mit der Systemschrift, damit drei Textzeilen immer in eine Stunde passen.
    val scale = LocalDensity.current.fontScale.coerceAtLeast(1f)
    val rowH = ((if (wide) 76f else 64f) + if (lessons.any(::longKey)) 16f else 0f) * scale
    // Linien und Farbflächen stoßen aneinander, nur die Hefte liegen mit Abstand auf dem Karo.
    val gap = if (c.look == Look.HEFT) 6f else 0f
    val inset = if (c.look == Look.HEFT) 2.dp else 0.dp
    val timeW = (if (wide) 52.dp else 44.dp) * scale
    val total = WeekLayout.total(rows, rowH, gap)
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().padding(start = timeW, end = 6.dp, top = 6.dp, bottom = 6.dp)) {
            dates.forEach { DayHeaderCell(it, it == now.toLocalDate(), text, Modifier.weight(1f)) }
        }
        Row(Modifier.fillMaxWidth().weight(1f).verticalScroll(rememberScrollState()).padding(top = 10.dp, bottom = 12.dp)) {
            Box(Modifier.width(timeW).height(total.dp)) {
                rows.forEachIndexed { i, r ->
                    val top = WeekLayout.top(rows, i, rowH, gap)
                    // Im Linienplan steht die Zeit auf Höhe der Station.
                    val lift = if (c.look == Look.LINIE) 0.dp else 4.dp
                    Text(clockText(r.start / 60 * 100 + r.start % 60), Modifier.offset(y = top.dp + lift).padding(start = 4.dp).background(if (c.look == Look.HEFT) c.canvas else Color.Transparent), fontSize = 13.sp, lineHeight = 17.sp, color = c.text2, maxLines = 1, softWrap = false)
                }
            }
            BoxWithConstraints(Modifier.weight(1f).padding(end = 6.dp).height(total.dp)) {
                val colW = maxWidth / dates.size
                if (c.look == Look.LINIE) rows.indices.forEach { i -> Box(Modifier.offset(y = WeekLayout.top(rows, i, rowH, gap).dp + LINE_TOP).fillMaxWidth().height(1.dp).background(c.border)) }
                val todayIndex = dates.indexOf(now.toLocalDate())
                val nowLineY = if (todayIndex >= 0) WeekLayout.nowY(rows, now.hour * 60 + now.minute, rowH, gap)?.dp?.plus(if (c.look == Look.LINIE) LINE_TOP else 0.dp) else null
                dates.forEachIndexed { di, date ->
                    val day = lessons.filter { lessonDay(it) == date }
                    val placements = WeekLayout.layoutDay(day, rows)
                    placements.forEach { p ->
                        val top = WeekLayout.top(rows, p.span.first, rowH, gap)
                        val h = WeekLayout.height(rows, p.span, rowH, gap)
                        val slotW = colW / p.columns
                        // Folgt direkt etwas, läuft die Linie bis zur nächsten Station durch.
                        val continues = placements.any { it.span.first == p.span.last + 1 }
                        LessonTile(
                            text, p.lesson, now, hasNote(p.lesson), slotW < 52.dp, continues, { onLesson(p.lesson) },
                            Modifier.offset(x = colW * di + slotW * p.column + inset, y = top.dp).size(slotW - inset * 2, h.dp),
                        )
                    }
                }
                // Uhrzeit-Linie: schmal am Rand der Spalte, damit sie keinen Text durchstreicht.
                if (nowLineY != null) {
                    Box(Modifier.offset(x = colW * todayIndex - 5.dp, y = nowLineY - 5.dp).size(10.dp).clip(CircleShape).background(c.canvas).padding(1.dp).clip(CircleShape).background(c.cancelled))
                    if (c.look != Look.LINIE) Box(Modifier.offset(x = colW * todayIndex, y = nowLineY - 1.dp).width(colW).height(2.dp).background(c.cancelled))
                }
            }
        }
    }
}

/** Mitte der Station unter der Oberkante der Zeile. */
private val LINE_TOP = 9.dp

@Composable
private fun LessonTile(text: Copy, l: Lesson, now: LocalDateTime, hasNote: Boolean, compact: Boolean, continues: Boolean, onClick: () -> Unit, modifier: Modifier) {
    val c = sp
    val fill = subjectPair(c.look, c.dark, subjectKey(l), UiPrefs.subjectColor(subjectKey(l)))
    when (c.look) {
        Look.LINIE -> LineTile(text, l, now, hasNote, compact, continues, fill.first, modifier.clickable(onClick = onClick))
        Look.HEFT -> BookTile(text, l, now, hasNote, compact, fill, modifier, onClick)
        Look.BLOCK -> BlockTile(text, l, now, hasNote, compact, fill, modifier.clickable(onClick = onClick))
    }
}

/** Solche Kürzel brechen in der Kachel um, die Zeilen werden dafür höher. */
private fun longKey(l: Lesson) = subjectKey(l).length > 4

@Composable
private fun TileText(l: Lesson, on: Color, compact: Boolean, title: FontFamily?, weight: FontWeight, size: Int, showRoom: Boolean = true) {
    val cancelled = l.status == "cancelled"
    // Kurze Kürzel werden eher kleiner (nie unter 13 dp), lange brechen um; in halben Kacheln bricht auch der Raum um.
    val long = longKey(l)
    val largest = if (compact) 13 else if (long) 15 else size
    Text(
        subjectKey(l), color = on, fontFamily = title, fontWeight = weight, lineHeight = (largest + 3).sp,
        autoSize = TextAutoSize.StepBased(with(LocalDensity.current) { 13.dp.toSp() }, (largest + 0.1f).sp, 0.25.sp),
        maxLines = if (long) 2 else 1, softWrap = long, overflow = TextOverflow.Ellipsis, textDecoration = if (cancelled) TextDecoration.LineThrough else null,
    )
    if (showRoom && l.room.isNotBlank()) SmallText(l.room, on, lines = if (compact) 2 else 1)
}

/** Raum, Lehrkraft und Status: bei großer Systemschrift eher wieder 13 dp als abgeschnitten. */
@Composable
private fun SmallText(value: String, color: Color, weight: FontWeight? = null, lines: Int = 1) =
    Text(value, color = color, fontWeight = weight, lineHeight = 16.sp, autoSize = TextAutoSize.StepBased(with(LocalDensity.current) { 13.dp.toSp() }, 13.1.sp, 0.25.sp), maxLines = lines, softWrap = lines > 1, overflow = TextOverflow.Ellipsis)

/** Station am Stundenbeginn, Linie bis zur nächsten, Kürzel und Raum rechts daneben. */
@Composable
private fun LineTile(text: Copy, l: Lesson, now: LocalDateTime, hasNote: Boolean, compact: Boolean, continues: Boolean, fill: Color, modifier: Modifier) {
    val c = sp
    val cancelled = l.status == "cancelled"
    val past = isPast(l, now)
    val word = shortWord(l, text) ?: if (isCurrent(l, now)) text("jetzt", "now") else null
    val on = if (past) c.text2 else c.text1
    Column(
        modifier.drawBehind {
            val x = 11.dp.toPx(); val y = LINE_TOP.toPx(); val end = size.height + if (continues) y else -5.dp.toPx()
            val width = if (cancelled) 6.dp else if (compact) 8.dp else 12.dp
            drawLine(if (cancelled) c.cancelled else if (past) c.past else fill, Offset(x, y), Offset(x, end), width.toPx(), pathEffect = if (cancelled) PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 5.dp.toPx())) else null)
            val r = (if (compact) 6.dp else if (word != null) 9.dp else 7.dp).toPx()
            drawCircle(if (cancelled) c.cancelled else if (word != null) c.now else c.canvas, r, Offset(x, y))
            drawCircle(if (cancelled || word == null) c.text1 else c.onNow, r, Offset(x, y), style = Stroke((if (compact) 2.dp else 3.dp).toPx()))
        }.padding(start = if (compact) 1.dp else 23.dp, top = if (compact) 20.dp else 0.dp).clipToBounds(),
    ) {
        // In halben Kacheln ist neben der Linie kein Platz: Der Text steht als Schild unter der Station.
        Column(if (compact) Modifier.background(c.canvas).padding(bottom = 1.dp) else Modifier) {
            TileText(l, on, compact, null, c.look.strong, 15, showRoom = !(compact && word != null))
            if (word != null) SmallText(if (compact && cancelled) text("entf.", "off") else word, if (cancelled) c.cancelled else c.text1, FontWeight.SemiBold)
            else if (!compact && l.teacher.isNotBlank()) SmallText(l.teacher, c.text2)
        }
        if (hasNote) Icon(Ico.note, text("Notiz", "Note"), Modifier.size(14.dp), tint = c.homework)
    }
}

/** Gefülltes Heft mit dunklerem Rücken, Status als gelber Zettel unten. */
@Composable
private fun BookTile(text: Copy, l: Lesson, now: LocalDateTime, hasNote: Boolean, compact: Boolean, pair: Pair<Color, Color>, modifier: Modifier, onClick: () -> Unit) {
    val c = sp
    val cancelled = l.status == "cancelled"
    val past = isPast(l, now)
    val (fill, on) = if (cancelled) c.surface to c.cancelled else if (past) c.past to readableOn(c.past) else pair
    val shape = RoundedCornerShape(topStart = 2.dp, topEnd = c.look.tile.dp, bottomEnd = c.look.tile.dp, bottomStart = 2.dp)
    val word = shortWord(l, text)
    Box(
        modifier.then(if (isCurrent(l, now)) Modifier.border(3.dp, c.ruler, shape).padding(3.dp) else Modifier).clip(shape).background(fill).clickable(onClick = onClick).drawBehind {
            if (cancelled) drawRoundRect(c.cancelled, cornerRadius = CornerRadius(4.dp.toPx()), style = Stroke(3.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))))
            else drawRect(darker(fill, 0.24f), size = Size(4.dp.toPx(), size.height))
        },
    ) {
        Column(Modifier.padding(start = if (compact) 5.dp else 8.dp, top = 4.dp, end = if (compact) 0.dp else 3.dp)) {
            TileText(l, on, compact, if (compact) null else c.look.titleFont, FontWeight.Bold, 15, showRoom = !cancelled)
            if (cancelled) SmallText(if (compact) text("entf.", "off") else word.orEmpty(), on)
            else if (word == null && !compact && l.teacher.isNotBlank()) SmallText(l.teacher, on)
        }
        if (word != null && !cancelled) Text(word, Modifier.align(Alignment.BottomStart).fillMaxWidth().background(c.note).padding(horizontal = if (compact) 3.dp else 6.dp), color = c.onNote, fontSize = 13.sp, lineHeight = 18.sp, fontWeight = FontWeight.Bold, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis)
        if (hasNote) Icon(Ico.note, text("Notiz", "Note"), Modifier.align(Alignment.TopEnd).padding(2.dp).size(14.dp), tint = on)
    }
}

/** Volle Farbe ohne Radius, Status als dunkle Pille, jetzt mit breitem Innenrand. */
@Composable
private fun BlockTile(text: Copy, l: Lesson, now: LocalDateTime, hasNote: Boolean, compact: Boolean, pair: Pair<Color, Color>, modifier: Modifier) {
    val c = sp
    val cancelled = l.status == "cancelled"
    val (fill, on) = if (cancelled) c.canvas to c.cancelled else if (isPast(l, now)) c.past to c.text2 else pair
    val word = shortWord(l, text)
    Box(
        modifier.background(fill).then(if (cancelled) Modifier.border(2.dp, c.cancelled) else if (isCurrent(l, now)) Modifier.border(4.dp, on) else Modifier),
    ) {
        Column(Modifier.padding(start = if (compact) 4.dp else 7.dp, top = if (word != null && !cancelled) 2.dp else 6.dp, end = if (compact) 0.dp else 3.dp)) {
            TileText(l, on, compact, null, c.look.strong, 17, showRoom = !cancelled)
            if (cancelled) SmallText(if (compact) text("entf.", "off") else word.orEmpty(), on)
            else if (word == null && !compact && l.teacher.isNotBlank()) SmallText(l.teacher, on)
        }
        if (word != null && !cancelled) DarkPill(word, Modifier.align(Alignment.BottomStart).padding(start = 4.dp, bottom = 4.dp, end = 2.dp))
        if (hasNote) Icon(Ico.note, text("Notiz", "Note"), Modifier.align(Alignment.TopEnd).padding(3.dp).size(14.dp), tint = on)
    }
}
