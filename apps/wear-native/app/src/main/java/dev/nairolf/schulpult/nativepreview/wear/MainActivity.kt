package dev.nairolf.schulpult.nativepreview.wear

import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.border
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import androidx.wear.compose.material.Colors
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.foundation.lazy.rememberScalingLazyListState
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.Locale

// Farben wie apps/wear/lib/src/theme.dart (Flutter-Uhr): schwarzer Grund, dunkle Karten.
private val Brand = Color(0xFF2563EB)
private val Accent = Color(0xFF93C5FD)
private val Surface = Color(0xFF161A26)
private val SurfaceHigh = Color(0xFF222839)
private val TextPrimary = Color(0xFFF2F3F8)
private val TextSecondary = Color(0xFFA2A8BA)
private val TextTertiary = Color(0xFF6E7488)
private val Cancelled = Color(0xFFF87171)
private val Changed = Color(0xFFFBBF24)
private val ExamColor = Color(0xFFF472B6)
private val Extra = Color(0xFFFACC15)
private val Ok = Color(0xFF4ADE80)
private val Warning = Color(0xFFFB923C)

private fun lessonColor(l: WearLesson): Color = when (l.state) {
    "cancelled" -> Cancelled
    "exam" -> ExamColor
    "changed" -> Changed
    "extra" -> Extra
    else -> l.color?.let { Color(it) } ?: Accent
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme(colors = Colors(primary = Accent, primaryVariant = Brand, secondary = Brand, secondaryVariant = Brand, background = Color.Black, surface = Surface, onSurface = TextPrimary, onBackground = TextPrimary)) {
                Timetable(this)
            }
        }
    }
}

@Composable
private fun Timetable(context: Context) {
    var payload by remember { mutableStateOf(WearPayload.load(context)) }
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var phone by remember { mutableStateOf(WearPayload.phoneConnected(context)) }
    DisposableEffect(context) {
        val prefs = context.getSharedPreferences(WearPayload.PREFS, Context.MODE_PRIVATE)
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == WearPayload.KEY) payload = WearPayload.load(context)
            if (key == WearPayload.LINK) phone = WearPayload.phoneConnected(context)
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        onDispose { prefs.unregisterOnSharedPreferenceChangeListener(listener) }
    }
    LaunchedEffect(Unit) { while (true) { now = System.currentTimeMillis(); PayloadListenerService.refreshLink(context); delay(20_000) } }
    val snapshot = payload
    val language = snapshot?.language ?: if (Locale.getDefault().language == "en") "en" else "de"
    val texts = WearTexts(language)
    val listState = rememberScalingLazyListState()
    val focus = remember { FocusRequester() }
    val scope = rememberCoroutineScope()
    LaunchedEffect(focus) { focus.requestFocus() }
    Box(Modifier.fillMaxSize().background(Color.Black)) {
        ScalingLazyColumn(
            modifier = Modifier.fillMaxSize()
                .onRotaryScrollEvent { event ->
                    scope.launch { listState.scrollBy(event.verticalScrollPixels) }
                    true
                }.focusRequester(focus).focusable(),
            state = listState,
            contentPadding = PaddingValues(start = 14.dp, end = 14.dp, top = 34.dp, bottom = 40.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            if (snapshot == null || snapshot.isCleared || snapshot.transferOff) {
                item { EmptyState(if (snapshot?.transferOff == true) texts.transferOff else texts.openPhone) }
            } else {
                val state = snapshot.at(now)
                val today = snapshot.day(now)
                val lessons = snapshot.lessons.filter { it.end > now }.groupBy { snapshot.day(it.start) }
                item { Hero(snapshot, state, texts, now, today) }
                for ((day, rows) in lessons) {
                    item { Text(texts.dayLabel(day, today), color = Accent, fontWeight = FontWeight.Bold, fontSize = 12.sp, modifier = Modifier.padding(top = 10.dp, bottom = 2.dp)) }
                    items(rows) { LessonRow(it, snapshot, texts, now) }
                }
                item { Spacer(Modifier.height(6.dp)) }
                for ((label, icon, appointment) in listOf(Triple(texts.nextExam, "\u2605", snapshot.exam), Triple(texts.nextDeadline, "\u2713", snapshot.deadline))) {
                    if (appointment != null && !appointment.day.isBefore(today)) item {
                        val color = if (icon == "\u2605") ExamColor else Changed
                        InfoTile(icon, color, label, "${appointment.subject.ifEmpty { appointment.title }} · ${texts.dayLabel(appointment.day, today)}")
                    }
                }
                snapshot.absence?.let { a ->
                    val ratio = a.hours.toFloat() / a.threshold
                    val color = when { ratio < .5f -> Ok; ratio < .75f -> Changed; ratio < 1f -> Warning; else -> Cancelled }
                    item { InfoTile(if (ratio >= 1f) "!" else "\u00D7", color, texts.absenceShort, "${a.hours} / ${a.threshold} h") }
                }
                texts.note(snapshot.status(now, phone))?.let { note ->
                    item { Text(note, color = TextTertiary, fontSize = 10.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 8.dp)) }
                }
            }
        }
        // Uhrzeit oben, Inhalt blendet darunter aus (wie in der Flutter-Uhr).
        Box(Modifier.fillMaxWidth().height(34.dp).background(androidx.compose.ui.graphics.Brush.verticalGradient(listOf(Color.Black, Color.Transparent))),
            contentAlignment = Alignment.TopCenter) {
            Text(WearPayload.clock(now, language), color = TextPrimary, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, modifier = Modifier.padding(top = 8.dp))
        }
    }
}

@Composable
private fun EmptyState(body: String) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(top = 20.dp)) {
        Text("Schulpult", color = TextPrimary, fontWeight = FontWeight.Bold, fontSize = 16.sp)
        Text(body, color = TextSecondary, fontSize = 12.sp, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp))
    }
}

@Composable
private fun Hero(snapshot: WearPayload, state: WearNow, texts: WearTexts, now: Long, today: java.time.LocalDate) {
    val current = state.current
    val next = state.next
    val featured = current ?: next
    val label = when {
        current != null -> texts.now
        next == null -> texts.today.uppercase()
        snapshot.isToday(next.start, now) -> texts.next
        else -> texts.dayLabel(snapshot.day(next.start), today).uppercase()
    }
    val color = featured?.let(::lessonColor) ?: Accent
    val timing = when {
        current != null -> texts.minutesLeft(((current.end - now) / 60_000.0).let { kotlin.math.ceil(it).toInt() })
        next != null && snapshot.isToday(next.start, now) -> texts.inMinutes(kotlin.math.ceil((next.start - now) / 60_000.0).toInt())
        next != null -> texts.from(snapshot.time(next.start))
        else -> ""
    }
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(Surface).border(1.dp, color.copy(alpha = .35f), RoundedCornerShape(22.dp))
            .padding(start = 12.dp, end = 12.dp, top = 9.dp, bottom = 11.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(label, color = color, fontWeight = FontWeight.Bold, fontSize = 10.sp, letterSpacing = 1.1.sp)
        Text(featured?.subject?.ifEmpty { featured.label } ?: texts.noLessons, color = TextPrimary, fontWeight = FontWeight.ExtraBold, fontSize = 22.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (featured != null) {
            val place = listOf(featured.room, featured.teacher).filter(String::isNotEmpty).joinToString(" · ")
            if (place.isNotEmpty()) Text(place, color = TextSecondary, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (current != null) {
            val progress = current.progressAt(now)
            Box(Modifier.padding(top = 7.dp).fillMaxWidth().height(5.dp).clip(RoundedCornerShape(4.dp)).background(SurfaceHigh)
                .semantics { progressBarRangeInfo = ProgressBarRangeInfo(progress, 0f..1f) }) {
                Box(Modifier.fillMaxWidth(progress).fillMaxHeight().background(color))
            }
        }
        if (timing.isNotEmpty()) Text(timing, color = TextSecondary, fontWeight = FontWeight.SemiBold, fontSize = 11.sp, modifier = Modifier.padding(top = 4.dp))
    }
}

@Composable
private fun LessonRow(lesson: WearLesson, snapshot: WearPayload, texts: WearTexts, now: Long) {
    val color = lessonColor(lesson)
    val cancelled = lesson.cancelled
    val running = !cancelled && lesson.start <= now && lesson.end > now
    val status = when (lesson.state) { "cancelled" -> texts.cancelled; "exam" -> texts.exam; "changed" -> texts.changed; "extra" -> texts.extra; else -> "" }
    val second = listOf(status, if (cancelled) "" else lesson.room).filter(String::isNotEmpty).joinToString(" · ")
        .ifEmpty { listOf(lesson.room, lesson.teacher).filter(String::isNotEmpty).joinToString(" · ") }
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(if (running) SurfaceHigh else Surface).padding(horizontal = 8.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.width(38.dp)) {
            Text(snapshot.time(lesson.start), color = TextPrimary, fontWeight = FontWeight.SemiBold, fontSize = 11.sp)
            Text(snapshot.time(lesson.end), color = TextTertiary, fontSize = 10.sp)
        }
        Box(Modifier.padding(end = 7.dp).width(3.dp).height(26.dp).clip(RoundedCornerShape(2.dp)).background(color))
        Column(Modifier.weight(1f)) {
            Text(lesson.subject.ifEmpty { lesson.label }, color = if (cancelled) TextTertiary else TextPrimary, fontWeight = FontWeight.Bold, fontSize = 14.sp,
                maxLines = 1, overflow = TextOverflow.Ellipsis, textDecoration = if (cancelled) TextDecoration.LineThrough else null)
            if (second.isNotEmpty()) Text(second, color = if (status.isNotEmpty()) color else TextSecondary, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun InfoTile(icon: String, color: Color, title: String, value: String) {
    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(Surface).padding(horizontal = 10.dp, vertical = 7.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(icon, color = color, fontSize = 16.sp, modifier = Modifier.width(24.dp))
        Column(Modifier.weight(1f)) {
            Text(title, color = TextTertiary, fontSize = 10.sp)
            Text(value, color = color, fontWeight = FontWeight.Bold, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}
