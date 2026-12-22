package dev.nairolf.schulpult.nativepreview.wear

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material.Text

/** Farbe eines Status auf dem Grund der Liste; das Wort steht immer daneben. */
private fun stateColor(c: SpColors, state: String): Color = when (state) {
    "cancelled" -> c.cancelled
    "exam" -> c.exam
    "changed" -> c.substitution
    "extra" -> c.special
    else -> c.text2
}

/** Eine Stunde der Tagesliste: Haltestelle an der Linie, Heft im Stapel oder Farbband. */
@Composable
internal fun WatchLesson(lesson: WearLesson, snapshot: WearPayload, now: Long) {
    val c = colors
    val texts = snapshot.texts
    val (fill, on) = lessonPair(c.look, lesson)
    val cancelled = lesson.cancelled
    val running = !cancelled && lesson.start <= now && lesson.end > now
    val word = texts.state(lesson.state)
    val name = lesson.subject.ifEmpty { lesson.label }
    val place = listOf(lesson.room, if (word.isEmpty()) lesson.teacher else "").filter(String::isNotEmpty).joinToString(" · ")
    val time = snapshot.time(lesson.start)

    when (c.look) {
        Look.LINIE -> Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
            Time(time, c.text1, running)
            Box(Modifier.padding(horizontal = 6.dp).width(16.dp).fillMaxHeight().drawBehind {
                val x = size.width / 2; val y = size.height / 2; val w = 6.dp.toPx()
                if (cancelled) {
                    // Entfall: Die Linie ist hier unterbrochen, die Haltestelle leer.
                    drawCircle(c.cancelled, 5.dp.toPx(), Offset(x, y), style = Stroke(2.dp.toPx()))
                } else {
                    // Etwas über den Rand, damit die Linie zwischen den Zeilen nicht abreißt.
                    drawRect(fill, Offset(x - w / 2, -3.dp.toPx()), Size(w, size.height + 6.dp.toPx()))
                    drawCircle(c.text1, (if (running) 8 else 6).dp.toPx(), Offset(x, y))
                    drawCircle(if (running) c.now else c.canvas, (if (running) 6 else 3.5f).toFloat().dp.toPx(), Offset(x, y))
                }
            })
            Words(name, place, word, cancelled, c.text1, c.text2, stateColor(c, lesson.state))
        }
        Look.HEFT -> Row(
            Modifier.fillMaxWidth().background(c.surface, RoundedCornerShape(c.look.tile.dp)).then(if (running) Modifier.border(2.dp, c.text1, RoundedCornerShape(c.look.tile.dp)) else Modifier)
                .height(IntrinsicSize.Min).heightIn(min = 48.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // Heftrücken in der Einbandfarbe; bei Entfall nur der Umriss.
            Box(Modifier.width(14.dp).fillMaxHeight().then(RoundedCornerShape(topStart = 6.dp, bottomStart = 6.dp).let { if (cancelled) Modifier.border(2.dp, c.cancelled, it) else Modifier.background(fill, it) }))
            Time(time, c.text1, running, Modifier.padding(start = 6.dp, end = 6.dp))
            Words(name, place, word, cancelled, c.text1, c.text2, stateColor(c, lesson.state))
        }
        Look.BLOCK -> Row(
            Modifier.fillMaxWidth().then(if (cancelled) Modifier.border(2.dp, c.cancelled) else Modifier.background(fill)).heightIn(min = if (running) 60.dp else 48.dp).padding(horizontal = 10.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val text = if (cancelled) c.text1 else on
            Time(time, text, running, Modifier.padding(end = 8.dp))
            Words(name, place, word, cancelled, text, text, if (cancelled) c.cancelled else on)
        }
    }
}

@Composable
private fun Time(value: String, color: Color, bold: Boolean, modifier: Modifier = Modifier) =
    Text(value, modifier, color = color, fontSize = 13.sp, fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, maxLines = 1, style = TabularStyle)

@Composable
private fun RowScope.Words(name: String, place: String, word: String, cancelled: Boolean, main: Color, second: Color, status: Color) = Column(Modifier.weight(1f).padding(vertical = 4.dp)) {
    Text(name, color = main, fontSize = 16.sp, lineHeight = 18.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis, textDecoration = if (cancelled) TextDecoration.LineThrough else null)
    if (word.isNotEmpty()) Text(word, color = status, fontSize = 13.sp, lineHeight = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
    if (place.isNotEmpty()) Text(place, color = second, fontSize = 13.sp, lineHeight = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
}
