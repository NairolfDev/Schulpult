package dev.nairolf.schulpult.nativepreview.wear

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material.Text

/** Was gerade ist, je Look eigen gebaut: gelbe Tafel mit großer Zahl, Heft mit Etikett und Lineal oder Fläche in der Fachfarbe. */
@Composable
internal fun WatchNow(snapshot: WearPayload, now: Long) {
    val c = colors
    val texts = snapshot.texts
    val state = snapshot.at(now)
    // Eine Stunde an einem anderen Tag ist nicht „gleich“: Dann steht „Frei“ und darunter, wann es weitergeht.
    val lesson = state.current ?: state.next?.takeIf { snapshot.isToday(it.start, now) }
    val (fill, on) = nowPair(c, lesson)
    val running = state.current
    val number = snapshot.headline(now)
    val timed = when { running != null -> texts.left(number); lesson != null -> texts.away(number); else -> number }
    val subject = lesson?.let { it.subject.ifEmpty { it.label } }.orEmpty()
    val place = lesson?.let { listOf(it.room, it.teacher).filter(String::isNotEmpty).joinToString(" · ") }.orEmpty()
    val change = lesson?.let { texts.state(it.state) }.orEmpty()
    val progress = running?.progressAt(now)
    val spoken = if (progress == null) Modifier else Modifier.semantics { progressBarRangeInfo = ProgressBarRangeInfo(progress, 0f..1f) }

    when {
        lesson != null && c.look == Look.HEFT -> Column(
            Modifier.fillMaxWidth().then(spoken).drawBehind {
                val r = CornerRadius(10.dp.toPx())
                drawRoundRect(fill, cornerRadius = r)
                drawRoundRect(darker(fill, 0.24f), size = Size(12.dp.toPx(), size.height), cornerRadius = CornerRadius(3.dp.toPx()))
            }.padding(start = 20.dp, end = 10.dp, top = 10.dp, bottom = 10.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.fillMaxWidth().background(c.surface, RoundedCornerShape(5.dp)).border(1.5.dp, c.text1, RoundedCornerShape(5.dp)).padding(horizontal = 8.dp, vertical = 5.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                BigText(subject, c.text1, 26)
                Line(place, c.text2); Line(change, c.text1)
            }
            BigText(timed, on, 20, Modifier.padding(top = 6.dp))
            progress?.let { Ruler(it, Modifier.padding(top = 5.dp)) }
        }
        lesson != null && c.look == Look.BLOCK -> Column(
            Modifier.fillMaxWidth().background(fill).then(spoken)
                .drawBehind { progress?.let { drawRect(elapsedShade(fill, on), size = Size(size.width * it, size.height)) } }
                .padding(horizontal = 12.dp, vertical = 10.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            BigText(subject, on, 52)
            Line(place, on); Line(change, on)
            BigText(timed, on, 20, Modifier.padding(top = 4.dp))
        }
        else -> Column(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(c.look.card.dp)).background(fill).then(spoken).padding(horizontal = 12.dp, vertical = 9.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            BigText(number, on, 40)
            if (lesson == null) Line(snapshot.freeLine(now), on, lines = 3)
            else {
                Line(if (running != null) texts.nowLine(subject) else texts.untilLesson(subject), on, bold = true, lines = 2)
                Line(place, on); Line(change, on)
            }
        }
    }
    val next = state.next?.takeIf { running != null }
    if (next != null) Line(texts.thenLine(snapshot.nextSummary(next, now)), c.text2, Modifier.padding(top = 5.dp), lines = 2)
    if (running == null && state.next != null && snapshot.allCancelledToday(now)) Line("${texts.today}: ${texts.allCancelled}", c.cancelled, Modifier.padding(top = 5.dp), bold = true)
}

@Composable
private fun Line(value: String, color: Color, modifier: Modifier = Modifier, bold: Boolean = false, lines: Int = 1) {
    if (value.isEmpty()) return
    Text(value, modifier.fillMaxWidth(), color = color, fontSize = 13.sp, lineHeight = 16.sp, fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal, textAlign = TextAlign.Center, maxLines = lines, overflow = TextOverflow.Ellipsis, style = TabularStyle)
}

/** Lineal ohne Ziffern: vergangener Teil dunkler, rote Marke bei jetzt. */
@Composable
private fun Ruler(progress: Float, modifier: Modifier) {
    val c = colors
    val red = lookTokens(Look.HEFT, dark = false, amoled = false).cancelled
    Box(modifier.fillMaxWidth().height(14.dp).drawBehind {
        val r = CornerRadius(2.dp.toPx())
        drawRoundRect(c.ruler, cornerRadius = r)
        drawRoundRect(c.rulerPast, size = Size(size.width * progress, size.height), cornerRadius = r)
        for (i in 1 until 20) drawRect(c.onRuler, Offset(size.width * i / 20, 0f), Size(1.dp.toPx(), (if (i % 5 == 0) 9 else 5).dp.toPx()))
        drawRect(red, Offset((size.width * progress - 1.dp.toPx()).coerceAtLeast(0f), 0f), Size(2.dp.toPx(), size.height))
    })
}
