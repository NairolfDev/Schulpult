package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp

/** Farbe hinter dem Jetzt-Block und Text darauf: in den Farbblöcken die Fachfarbe, sonst die Rolle `now`. */
internal fun nowColors(c: SpColors, state: NowState): Pair<Color, Color> {
    val lesson = state.shown
    return if (c.look != Look.LINIE && lesson != null) subjectPair(c.look, c.dark, subjectKey(lesson), UiPrefs.subjectColor(subjectKey(lesson))) else c.now to c.onNow
}

/** Abgedunkelter Anteil der laufenden Stunde, von links. */
internal fun Modifier.elapsedFill(state: NowState, fill: Color, on: Color): Modifier =
    if (state.running == null) this else drawBehind { drawRect(elapsedShade(fill, on), size = Size(size.width * state.elapsed, size.height)) }

/**
 * Jetzt: je Look ein eigener Aufbau. [bare] = der Kopf des Screens zeichnet die Fläche schon, sonst bringt der Block sie selbst mit.
 * [hint] ersetzt „Frei“, solange noch nie ein Plan geladen wurde.
 */
@Composable
internal fun NowBlock(state: NowState, text: Copy, hint: String?, modifier: Modifier = Modifier, bare: Boolean = false) {
    val c = sp
    if (c.look == Look.HEFT) { NowBook(state, text, hint, modifier); return }
    val (fill, on) = nowColors(c, state)
    val surface = if (bare) Modifier else Modifier.background(fill, c.cardShape)
        .then(if (c.look == Look.BLOCK) Modifier.elapsedFill(state, fill, on) else Modifier).padding(horizontal = 20.dp, vertical = 16.dp)
    Column(modifier.fillMaxWidth().then(surface)) {
        if (c.look == Look.BLOCK) NowColour(state, text, hint, on) else NowLine(state, text, hint, on)
    }
}

/** Einzeiliger Text, der sich verkleinert, statt abgeschnitten zu werden. */
@Composable
private fun FitText(value: String, max: Dp, min: Dp, color: Color, look: Look, modifier: Modifier = Modifier) {
    val d = LocalDensity.current
    // Höchstens so groß wie die Systemschrift es will, aber nie über das 1,3-Fache: Die Zahl ist schon groß.
    val top = with(d) { (max * fontScale.coerceIn(1f, 1.3f)).toSp() }
    Text(
        value, modifier, color = color, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis,
        autoSize = TextAutoSize.StepBased(minFontSize = with(d) { min.toSp() }, maxFontSize = top),
        style = TextStyle(fontFamily = look.titleFont, fontWeight = look.titleWeight, lineHeight = 1.em),
    )
}

// ---- Linienplan: riesige Zahl, darunter das Ziel

@Composable
private fun NowLine(s: NowState, text: Copy, hint: String?, on: Color) {
    val (number, unit) = nowNumber(s, text)
    val waiting = s.free && s.nextDay == null && hint != null
    if (waiting) { Text(hint, color = on, style = MaterialTheme.typography.titleLarge); return }
    FitText("$number $unit".trim(), 56.dp, 26.dp, on, Look.LINIE, Modifier.fillMaxWidth())
    val target = nowTarget(s, text)
    if (target.isNotEmpty()) Text(target, Modifier.padding(top = 4.dp), color = on, fontSize = 17.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold, maxLines = 3, overflow = TextOverflow.Ellipsis)
    s.running?.let { l ->
        Text(listOf(text("Jetzt: ", "Now: ") + lessonName(l), l.room, l.teacher).filter { it.isNotBlank() }.joinToString(", "), Modifier.padding(top = 4.dp), color = on, style = MaterialTheme.typography.bodyMedium, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

// ---- Farbblöcke: Kürzel riesig, Rest darunter

@Composable
private fun NowColour(s: NowState, text: Copy, hint: String?, on: Color) {
    val l = s.shown
    if (l == null) {
        if (s.nextDay == null && hint != null) { Text(hint, color = on, style = MaterialTheme.typography.titleLarge); return }
        FitText(nowNumber(s, text).first, 96.dp, 40.dp, on, Look.BLOCK, Modifier.fillMaxWidth())
        val target = nowTarget(s, text)
        if (target.isNotEmpty()) Text(target, Modifier.padding(top = 8.dp), color = on, fontSize = 18.sp, lineHeight = 24.sp, fontWeight = FontWeight.SemiBold, maxLines = 3, overflow = TextOverflow.Ellipsis)
        return
    }
    FitText(subjectKey(l), 126.dp, 30.dp, on, Look.BLOCK, Modifier.fillMaxWidth())
    if (l.longName.isNotBlank() && l.longName != subjectKey(l)) Text(l.longName, Modifier.padding(top = 8.dp), color = on, fontSize = 26.sp, lineHeight = 30.sp, fontWeight = Look.BLOCK.strong, maxLines = 3, overflow = TextOverflow.Ellipsis)
    val where = listOf(l.room.takeIf { it.isNotBlank() }?.let { text("Raum ", "Room ") + it }.orEmpty(), l.teacher.takeIf { it.isNotBlank() }?.let { text("bei ", "with ") + it }.orEmpty()).filter { it.isNotEmpty() }.joinToString(" ")
    if (where.isNotEmpty()) Text(where, Modifier.padding(top = 6.dp), color = on, fontSize = 18.sp, lineHeight = 24.sp, fontWeight = FontWeight.SemiBold, maxLines = 2, overflow = TextOverflow.Ellipsis)
    val number = nowNumber(s, text)
    val short = if (number.second.startsWith("Min") || number.second.startsWith("min")) "min" else "h"
    val time = if (s.running != null) text("noch ${number.first} $short", "${number.first} $short left") else "in ${number.first} $short"
    Row(Modifier.fillMaxWidth().padding(top = 24.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        FitText(time, 30.dp, 18.dp, on, Look.BLOCK, Modifier.weight(1f))
        Text(if (s.running != null) text("bis ", "until ") + clockText(l.end) else text("ab ", "from ") + clockText(l.start), color = on, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}

// ---- Schulheft: Heft mit Etikett, darunter das Lineal

@Composable
private fun NowBook(s: NowState, text: Copy, hint: String?, modifier: Modifier) {
    val c = sp
    val (fill, on) = nowColors(c, s)
    val l = s.shown
    val waiting = s.free && s.nextDay == null && hint != null
    Column(
        modifier.fillMaxWidth().padding(end = 5.dp, bottom = 5.dp).drawBehind {
            val edge = 5.dp.toPx(); val r = CornerRadius(12.dp.toPx()); val spine = 20.dp.toPx()
            drawRoundRect(darker(fill, 0.40f), Offset(edge, edge), size, r)
            drawRoundRect(fill, cornerRadius = r)
            // Der Rücken ist links fast eckig.
            drawRoundRect(darker(fill, 0.24f), size = Size(spine, size.height), cornerRadius = CornerRadius(3.dp.toPx()))
        }.padding(start = 40.dp, end = 20.dp, top = 20.dp, bottom = 16.dp),
    ) {
        Column(Modifier.fillMaxWidth().background(c.surface, RoundedCornerShape(6.dp)).border(2.dp, c.text1, RoundedCornerShape(6.dp)).padding(horizontal = 16.dp, vertical = 14.dp)) {
            Text(
                when { l != null -> lessonName(l); waiting -> hint; else -> nowNumber(s, text).first },
                color = c.text1, style = MaterialTheme.typography.headlineSmall, fontSize = 24.sp, lineHeight = 30.sp, maxLines = 3, overflow = TextOverflow.Ellipsis,
            )
            if (l != null) {
                Spacer(Modifier.height(8.dp))
                LabelRow(text("Raum", "Room"), l.room); LabelRow(text("Bei", "With"), l.teacher)
                if (s.running == null) LabelRow(text("Ab", "From"), clockText(l.start))
            } else if (!waiting) nowTarget(s, text).takeIf { it.isNotEmpty() }?.let { Text(it, Modifier.padding(top = 6.dp), color = c.text1, style = MaterialTheme.typography.bodyLarge, maxLines = 4, overflow = TextOverflow.Ellipsis) }
        }
        if (l != null) {
            val (number, unit) = nowNumber(s, text)
            val time = if (s.running != null) text("noch $number $unit", "$number $unit left") else "in $number $unit"
            FitText(time, 27.dp, 16.dp, on, Look.HEFT, Modifier.fillMaxWidth().padding(top = 14.dp))
            if (s.running != null) Ruler(s, text, Modifier.padding(top = 12.dp))
        }
    }
}

@Composable
private fun LabelRow(label: String, value: String) {
    if (value.isBlank()) return
    Box(Modifier.fillMaxWidth().height(1.dp).background(sp.border))
    Row(Modifier.padding(vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(label, Modifier.widthIn(min = 50.dp), color = sp.text2, style = MaterialTheme.typography.bodyLarge)
        Text(value, color = sp.text1, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
}

/** Lineal von 0 bis zur Stundenlänge: vergangener Teil dunkler, rote Marke bei jetzt. */
@Composable
internal fun Ruler(s: NowState, text: Copy, modifier: Modifier = Modifier) {
    val c = sp
    val red = lookTokens(Look.HEFT, dark = false, amoled = false).cancelled
    val measurer = rememberTextMeasurer()
    val style = MaterialTheme.typography.labelSmall.copy(color = c.onRuler)
    val digits = measurer.measure("00", style).size
    val height = with(LocalDensity.current) { 26.dp + digits.height.toDp() }
    val spoken = text("${s.passed} von ${s.length} Minuten vorbei", "${s.passed} of ${s.length} minutes passed")
    Canvas(modifier.fillMaxWidth().height(height).semantics { contentDescription = spoken }) {
        val r = CornerRadius(3.dp.toPx())
        drawRoundRect(c.ruler, cornerRadius = r)
        drawRoundRect(c.rulerPast, size = Size(size.width * s.elapsed, size.height), cornerRadius = r)
        if (s.length <= 0) return@Canvas
        val side = 6.dp.toPx(); val perMinute = (size.width - 2 * side) / s.length
        val every = if (perMinute >= 3.dp.toPx()) 1 else 5
        val label = listOf(10, 20, 30, 60).firstOrNull { it * perMinute >= digits.width * 1.5f } ?: s.length
        for (m in 0..s.length step every) {
            val x = side + m * perMinute
            val h = (if (m % 10 == 0) 18.dp else if (m % 5 == 0) 13.dp else 8.dp).toPx()
            drawRect(c.onRuler, Offset(x, 0f), Size(1.dp.toPx(), h))
            if (m % label == 0) {
                val number = measurer.measure(m.toString(), style)
                drawText(number, topLeft = Offset((x - number.size.width / 2f).coerceIn(0f, size.width - number.size.width), 19.dp.toPx()))
            }
        }
        val mark = side + s.passed.coerceIn(0, s.length) * perMinute
        drawRect(red, Offset(mark - 1.5f.dp.toPx(), 0f), Size(3.dp.toPx(), size.height))
    }
}
