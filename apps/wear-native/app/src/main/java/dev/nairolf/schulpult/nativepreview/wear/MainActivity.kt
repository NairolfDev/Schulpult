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
import androidx.compose.foundation.shape.RoundedCornerShape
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

private val Blue = Color(0xFF2563EB)
private val Teal = Color(0xFF0D9488)
private val DeepBlue = Color(0xFF1D4ED8)
private val Surface = Color(0xFF101B29)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme(colors = Colors(primary = Blue, primaryVariant = DeepBlue, secondary = Teal, secondaryVariant = Teal, background = Color.Black, surface = Surface)) {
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
    ScalingLazyColumn(
        modifier = Modifier.fillMaxSize().background(Color.Black)
            .onRotaryScrollEvent { event ->
                scope.launch { listState.scrollBy(event.verticalScrollPixels) }
                true
            }.focusRequester(focus).focusable(),
        state = listState,
        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 22.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        item { Text("Schulpult", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp) }
        if (snapshot == null || snapshot.isCleared) {
            item { Text(texts.openPhone, textAlign = TextAlign.Center, color = Color.LightGray, fontSize = 12.sp) }
        } else if (snapshot.transferOff) {
            item { Text(texts.transferOff, textAlign = TextAlign.Center, color = Color.LightGray, fontSize = 12.sp) }
        } else {
            val state = snapshot.at(now)
            val today = snapshot.day(now)
            val lessons = snapshot.lessons.filter { it.end > now }.groupBy { snapshot.day(it.start) }
            item {
                val current = state.current
                val next = state.next
                Column(Modifier.fillMaxWidth().background(DeepBlue, RoundedCornerShape(18.dp)).padding(10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    val heading = when {
                        current != null -> texts.now
                        next == null -> texts.free
                        snapshot.isToday(next.start, now) -> texts.next
                        else -> texts.dayLabel(snapshot.day(next.start), today)
                    }
                    Text(heading, color = Color.White, fontSize = 11.sp)
                    val featured = current ?: next
                    Text(featured?.label ?: texts.noLessons, color = Color.White, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center, fontSize = 15.sp)
                    if (featured != null) {
                        val timing = if (current != null) texts.until(snapshot.time(featured.end)) else texts.from(snapshot.time(featured.start))
                        Text(listOf(featured.room, timing).filter(String::isNotEmpty).joinToString(" · "),
                            color = Color.White, fontSize = 11.sp, textAlign = TextAlign.Center)
                    }
                    if (current != null) {
                        val progress = current.progressAt(now)
                        Box(Modifier.padding(top = 5.dp).fillMaxWidth().height(4.dp)
                            .background(Color.White.copy(alpha = 0.3f), RoundedCornerShape(2.dp))
                            .semantics { progressBarRangeInfo = ProgressBarRangeInfo(progress, 0f..1f) }) {
                            Box(Modifier.fillMaxWidth(progress).fillMaxHeight().background(Color.White, RoundedCornerShape(2.dp)))
                        }
                        if (next != null) {
                            val day = snapshot.day(next.start)
                            val timing = if (day == today) snapshot.time(next.start) else texts.dayLabel(day, today)
                            Text("${texts.then} · ${next.label} · $timing", color = Color.White, fontSize = 10.sp, textAlign = TextAlign.Center)
                        }
                    }
                }
            }
            for ((day, rows) in lessons) {
                item { Text(texts.dayLabel(day, today), color = Color(0xFF80CBC4), fontSize = 11.sp) }
                items(rows) { lesson ->
                    val status = when (lesson.state) {
                        "cancelled" -> if (language == "de") "Entfall" else "Cancelled"
                        "changed" -> if (language == "de") "Änderung" else "Changed"
                        "exam" -> if (language == "de") "Prüfung" else "Exam"
                        "extra" -> if (language == "de") "Zusatzstunde" else "Extra lesson"
                        else -> ""
                    }
                    WearInfo(lesson.label, listOf("${snapshot.time(lesson.start)}–${snapshot.time(lesson.end)}",
                        lesson.room, lesson.teacher, status).filter(String::isNotEmpty).joinToString(" · "))
                }
            }
            for ((label, appointment) in listOf(texts.nextExam to snapshot.exam, texts.nextDeadline to snapshot.deadline)) {
                if (appointment != null && !appointment.day.isBefore(today)) item {
                    WearInfo(label, listOf(appointment.subject, appointment.title.takeUnless { it == appointment.subject }.orEmpty(),
                        texts.dayLabel(appointment.day, today)).filter(String::isNotEmpty).joinToString(" · "))
                }
            }
            snapshot.absence?.let { absence -> item { WearInfo(texts.absences, "${absence.hours} / ${absence.threshold}") } }
            texts.note(snapshot.status(now, phone))?.let { note -> item { Text(note, color = Color.LightGray, fontSize = 10.sp, textAlign = TextAlign.Center) } }
        }
    }
}

@Composable
private fun WearInfo(title: String, detail: String) {
    Column(Modifier.fillMaxWidth().background(Surface, RoundedCornerShape(14.dp)).padding(9.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(title, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, textAlign = TextAlign.Center)
        Text(detail, color = Color.LightGray, fontSize = 10.sp, textAlign = TextAlign.Center)
    }
}
