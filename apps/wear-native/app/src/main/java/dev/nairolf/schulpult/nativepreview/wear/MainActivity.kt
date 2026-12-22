package dev.nairolf.schulpult.nativepreview.wear

import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.ScalingLazyColumnDefaults
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.foundation.lazy.rememberScalingLazyListState
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.Colors
import androidx.wear.compose.material.CompactChip
import androidx.wear.compose.material.Icon
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.PositionIndicator
import androidx.wear.compose.material.Text
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.util.Locale
import kotlin.math.ceil

// Schulpult Wear OS palette (matches apps/wear/lib/src/theme.dart — zero purple/violet).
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

private val TabularStyle = TextStyle(fontFeatureSettings = "tnum")

/** Bar/status color for a lesson row in the timeline list. */
private fun lessonColor(l: WearLesson): Color = when (l.state) {
    "cancelled" -> Cancelled
    "exam" -> ExamColor
    "changed" -> Changed
    "extra" -> Extra
    else -> l.color?.let(::Color) ?: Color(WearPayload.subjectColor(l.subject))
}

/** Accent color for the Hero card: signature blue for normal lessons, status color for highlights. */
private fun heroColor(l: WearLesson?): Color = when (l?.state) {
    "cancelled" -> Cancelled
    "exam" -> ExamColor
    "changed" -> Changed
    "extra" -> Extra
    else -> Accent
}

class MainActivity : ComponentActivity() {
    private val resumeTick = mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme(
                colors = Colors(
                    primary = Accent,
                    primaryVariant = Brand,
                    secondary = Brand,
                    secondaryVariant = Brand,
                    background = Color.Black,
                    surface = Surface,
                    error = Cancelled,
                    onPrimary = Color.Black,
                    onSecondary = Color.White,
                    onBackground = TextPrimary,
                    onSurface = TextPrimary,
                    onSurfaceVariant = TextSecondary,
                    onError = Color.Black,
                ),
            ) {
                Timetable(this, resumeTick.intValue)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        resumeTick.intValue += 1
    }
}

@Composable
private fun Timetable(context: Context, resumeTick: Int) {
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
    LaunchedEffect(resumeTick) {
        now = System.currentTimeMillis()
        payload = WearPayload.load(context)
        phone = WearPayload.phoneConnected(context)
        PayloadListenerService.refreshLink(context)
    }
    LaunchedEffect(Unit) {
        while (true) {
            delay(20_000)
            now = System.currentTimeMillis()
            PayloadListenerService.refreshLink(context)
        }
    }
    var refresh by remember { mutableStateOf(WearRefresh.IDLE) }
    LaunchedEffect(payload?.generatedAt) { refresh = WearRefresh.IDLE } // neuer Stand ist da
    LaunchedEffect(refresh) {
        if (refresh == WearRefresh.WAITING) { delay(30_000); refresh = WearRefresh.NO_ANSWER }
    }
    val requestRefresh = {
        if (refresh != WearRefresh.WAITING) {
            refresh = WearRefresh.WAITING
            PayloadListenerService.requestRefresh(context) { sent -> if (!sent) refresh = WearRefresh.NO_PHONE }
        }
    }
    val snapshot = payload
    val language = snapshot?.language ?: if (Locale.getDefault().language == "en") "en" else "de"
    val texts = WearTexts(language)
    val config = LocalConfiguration.current
    val isRound = config.isScreenRound
    val sidePad = if (isRound) (config.screenWidthDp * 0.085f).dp.coerceAtLeast(12.dp) else 10.dp
    val topPad = if (isRound) (config.screenHeightDp * 0.16f).dp.coerceAtLeast(32.dp) else 30.dp
    val bottomPad = if (isRound) (config.screenHeightDp * 0.22f).dp.coerceAtLeast(38.dp) else 18.dp
    val listState = rememberScalingLazyListState(initialCenterItemIndex = 0)
    val focus = remember { FocusRequester() }
    val scope = rememberCoroutineScope()
    LaunchedEffect(focus) { focus.requestFocus() }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        if (snapshot == null || snapshot.isCleared || snapshot.transferOff) {
            EmptyState(
                body = if (snapshot?.transferOff == true) texts.transferOff else texts.openPhone,
                horizontalPad = sidePad + 6.dp,
                // Bei ausgeschalteter Übertragung antwortet das Handy nicht.
                action = if (snapshot?.transferOff == true) null else { { RefreshButton(texts, refresh, requestRefresh) } },
            )
        } else {
            val state = snapshot.at(now)
            val today = snapshot.day(now)
            val status = snapshot.status(now, phone)
            val days = snapshot.lessons.filter { it.end > now }.groupBy { snapshot.day(it.start) }.entries.take(4)
            ScalingLazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .onRotaryScrollEvent { event ->
                        scope.launch { listState.scrollBy(event.verticalScrollPixels) }
                        true
                    }
                    .focusRequester(focus)
                    .focusable(),
                state = listState,
                autoCentering = null,
                scalingParams = if (isRound) {
                    ScalingLazyColumnDefaults.scalingParams(edgeScale = 0.72f, edgeAlpha = 0.5f)
                } else {
                    ScalingLazyColumnDefaults.scalingParams(edgeScale = 1f, edgeAlpha = 1f)
                },
                contentPadding = PaddingValues(start = sidePad, end = sidePad, top = topPad, bottom = bottomPad),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                item { Hero(snapshot, state, texts, now, today) }
                for ((day, rows) in days) {
                    item {
                        Text(
                            texts.dayLabel(day, today),
                            color = Accent,
                            fontWeight = FontWeight.Bold,
                            fontSize = 14.sp,
                            modifier = Modifier.padding(top = 12.dp, bottom = 4.dp),
                        )
                    }
                    items(rows) { LessonRow(it, snapshot, texts, now) }
                }
                val exam = snapshot.exam?.takeUnless { it.day.isBefore(today) }
                val due = snapshot.deadline?.takeUnless { it.day.isBefore(today) }
                if (exam != null || due != null || snapshot.absence != null) {
                    item { Spacer(Modifier.height(6.dp)) }
                }
                if (exam != null) {
                    item {
                        InfoTile(
                            iconRes = R.drawable.ic_star,
                            color = ExamColor,
                            title = texts.nextExam,
                            value = "${exam.subject.ifEmpty { exam.title }} · ${texts.dayLabel(exam.day, today)}",
                        )
                    }
                }
                if (due != null) {
                    item {
                        InfoTile(
                            iconRes = R.drawable.ic_assignment,
                            color = Changed,
                            title = texts.nextDeadline,
                            value = "${due.subject.ifEmpty { due.title }} · ${texts.dayLabel(due.day, today)}",
                        )
                    }
                }
                snapshot.absence?.let { a ->
                    val ratio = if (a.threshold > 0) a.hours.toFloat() / a.threshold else 0f
                    val color = when {
                        ratio < .5f -> Ok
                        ratio < .75f -> Changed
                        ratio < 1f -> Warning
                        else -> Cancelled
                    }
                    item {
                        InfoTile(
                            iconRes = if (ratio >= 1f) R.drawable.ic_warning else R.drawable.ic_event_busy,
                            color = color,
                            title = texts.absenceShort,
                            value = "${a.hours} / ${a.threshold} h",
                        )
                    }
                }
                item { RefreshButton(texts, refresh, requestRefresh) }
                item {
                    Footer(snapshot = snapshot, status = status, texts = texts, now = now)
                }
            }
            PositionIndicator(scalingLazyListState = listState)
        }
        // Clock at top; scrolled content fades smoothly beneath it (matches Flutter Wear app).
        Box(
            Modifier
                .fillMaxWidth()
                .height((topPad * 0.92f).coerceAtLeast(28.dp))
                .background(Brush.verticalGradient(listOf(Color.Black, Color.Black.copy(alpha = 0.85f), Color.Transparent))),
            contentAlignment = Alignment.TopCenter,
        ) {
            Text(
                WearPayload.clock(now, language),
                color = TextPrimary,
                fontWeight = FontWeight.SemiBold,
                fontSize = 13.sp,
                style = TabularStyle,
                modifier = Modifier.padding(top = if (isRound) 8.dp else 6.dp),
            )
        }
    }
}

@Composable
private fun RefreshButton(texts: WearTexts, state: WearRefresh, onClick: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        CompactChip(
            onClick = onClick,
            label = { Text(texts.refresh, fontSize = 12.sp, maxLines = 1) },
            colors = ChipDefaults.secondaryChipColors(backgroundColor = SurfaceHigh, contentColor = TextPrimary),
        )
        texts.refreshNote(state)?.let {
            Text(it, color = TextSecondary, fontSize = 11.sp, lineHeight = 14.sp, textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun EmptyState(body: String, horizontalPad: androidx.compose.ui.unit.Dp, action: (@Composable () -> Unit)? = null) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
        modifier = Modifier.fillMaxSize().padding(horizontal = horizontalPad, vertical = 28.dp),
    ) {
        Box(
            Modifier
                .size(34.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(Brand.copy(alpha = 0.22f))
                .border(1.dp, Accent.copy(alpha = 0.4f), RoundedCornerShape(10.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                painter = painterResource(R.drawable.ic_complication_units),
                contentDescription = null,
                tint = Accent,
                modifier = Modifier.size(18.dp),
            )
        }
        Spacer(Modifier.height(8.dp))
        Text("Schulpult", color = TextPrimary, fontWeight = FontWeight.Bold, fontSize = 16.sp)
        Text(
            body,
            color = TextSecondary,
            fontSize = 12.sp,
            lineHeight = 15.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 4.dp),
        )
        action?.invoke()
    }
}

@Composable
private fun Hero(snapshot: WearPayload, state: WearNow, texts: WearTexts, now: Long, today: LocalDate) {
    val current = state.current
    val next = state.next
    val featured = current ?: next
    val allCancelled = snapshot.allCancelledToday(now)
    val compact = LocalConfiguration.current.screenWidthDp < 200
    val label = when {
        current != null -> texts.now
        next == null -> texts.today.uppercase()
        snapshot.isToday(next.start, now) -> texts.next
        else -> texts.dayLabel(snapshot.day(next.start), today).uppercase()
    }
    val color = if (current == null && allCancelled) Cancelled else heroColor(featured)
    val timing = when {
        current != null -> texts.minutesLeft(ceil((current.end - now) / 60_000.0).toInt().coerceAtLeast(1))
        next != null && snapshot.isToday(next.start, now) ->
            texts.inMinutes(ceil((next.start - now) / 60_000.0).toInt().coerceAtLeast(1))
        next != null -> texts.from(snapshot.time(next.start))
        else -> ""
    }
    val title = featured?.subject?.ifEmpty { featured.label } ?: snapshot.emptyDayMessage(now)
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(22.dp))
            .background(Surface)
            .border(1.dp, color.copy(alpha = 0.38f), RoundedCornerShape(22.dp))
            .padding(start = 12.dp, end = 12.dp, top = 9.dp, bottom = 11.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            label,
            color = color,
            fontWeight = FontWeight.Bold,
            fontSize = 10.sp,
            letterSpacing = 1.1.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            title,
            color = TextPrimary,
            fontWeight = FontWeight.ExtraBold,
            fontSize = if (featured != null) (if (compact) 27.sp else 32.sp) else 16.sp,
            lineHeight = if (featured != null) (if (compact) 30.sp else 35.sp) else 20.sp,
            textAlign = TextAlign.Center,
            maxLines = if (featured != null) 1 else 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = if (featured != null) 2.dp else 4.dp),
        )
        if (featured != null) {
            val place = listOf(featured.room, featured.teacher).filter(String::isNotEmpty).joinToString(" · ")
            if (place.isNotEmpty()) {
                Text(
                    place,
                    color = TextSecondary,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (current != null) {
            val progress = current.progressAt(now)
            Box(
                Modifier
                    .padding(top = 8.dp)
                    .fillMaxWidth()
                    .height(6.dp)
                    .clip(RoundedCornerShape(6.dp))
                    .background(SurfaceHigh)
                    .semantics { progressBarRangeInfo = ProgressBarRangeInfo(progress, 0f..1f) },
            ) {
                Box(Modifier.fillMaxWidth(progress).fillMaxHeight().background(color))
            }
        }
        if (timing.isNotEmpty()) {
            Text(
                timing,
                color = TextPrimary.copy(alpha = 0.88f),
                fontWeight = FontWeight.SemiBold,
                fontSize = 12.sp,
                style = TabularStyle,
                modifier = Modifier.padding(top = 5.dp),
            )
        }
        if (current == null && next != null && allCancelled) {
            Text(
                "${texts.today}: ${texts.allCancelled}",
                color = Cancelled,
                fontWeight = FontWeight.SemiBold,
                fontSize = 10.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 2.dp),
            )
        }
        if (current != null && next != null) {
            Text(
                texts.thenLine(snapshot.nextSummary(next, now)),
                color = TextTertiary,
                fontSize = 10.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = 2.dp),
            )
        }
    }
}

@Composable
private fun LessonRow(lesson: WearLesson, snapshot: WearPayload, texts: WearTexts, now: Long) {
    val color = lessonColor(lesson)
    val cancelled = lesson.cancelled
    val running = !cancelled && lesson.start <= now && lesson.end > now
    val status = when (lesson.state) {
        "cancelled" -> texts.cancelled
        "exam" -> texts.exam
        "changed" -> texts.changed
        "extra" -> texts.extra
        else -> ""
    }
    val second = listOf(status, if (cancelled) "" else lesson.room)
        .filter(String::isNotEmpty)
        .joinToString(" · ")
        .ifEmpty { listOf(lesson.room, lesson.teacher).filter(String::isNotEmpty).joinToString(" · ") }
    val shape = RoundedCornerShape(16.dp)
    Row(
        Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(if (running) SurfaceHigh else Surface)
            .then(if (running) Modifier.border(1.dp, color.copy(alpha = 0.45f), shape) else Modifier)
            .padding(horizontal = 10.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.width(38.dp)) {
            Text(
                snapshot.time(lesson.start),
                color = if (cancelled) TextSecondary else TextPrimary,
                fontWeight = FontWeight.SemiBold,
                fontSize = 11.sp,
                style = TabularStyle,
            )
            Text(
                snapshot.time(lesson.end),
                color = TextTertiary,
                fontSize = 10.sp,
                style = TabularStyle,
            )
        }
        Box(
            Modifier
                .padding(end = 7.dp)
                .width(3.5.dp)
                .height(28.dp)
                .clip(RoundedCornerShape(2.dp))
                .background(color),
        )
        Column(Modifier.weight(1f)) {
            Text(
                lesson.subject.ifEmpty { lesson.label },
                color = if (cancelled) TextTertiary else TextPrimary,
                fontWeight = FontWeight.Bold,
                fontSize = 14.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                textDecoration = if (cancelled) TextDecoration.LineThrough else null,
            )
            if (second.isNotEmpty()) {
                Text(
                    second,
                    color = if (cancelled) Cancelled else color,
                    fontSize = 11.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (cancelled) {
            Icon(
                painter = painterResource(R.drawable.ic_cancelled),
                contentDescription = texts.cancelled,
                tint = Cancelled,
                modifier = Modifier.padding(start = 4.dp).size(14.dp),
            )
        }
    }
}

@Composable
private fun InfoTile(iconRes: Int, color: Color, title: String, value: String) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(18.dp))
            .background(Surface)
            .padding(horizontal = 12.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(
            painter = painterResource(iconRes),
            contentDescription = null,
            tint = color,
            modifier = Modifier.padding(end = 9.dp).size(18.dp),
        )
        Column(Modifier.weight(1f)) {
            Text(title, color = TextTertiary, fontSize = 10.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(value, color = color, fontWeight = FontWeight.Bold, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun Footer(snapshot: WearPayload, status: WearStatus, texts: WearTexts, now: Long) {
    val note = texts.note(status)
    val updated = snapshot.updatedLabel(now)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
    ) {
        if (snapshot.profile.isNotEmpty()) {
            Text(
                snapshot.profile,
                color = TextTertiary,
                fontSize = 10.sp,
                textAlign = TextAlign.Center,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        when {
            note != null -> Text(
                note,
                color = Changed,
                fontSize = 10.sp,
                textAlign = TextAlign.Center,
            )
            updated != null -> Text(
                texts.fromPhone(updated),
                color = TextTertiary,
                fontSize = 10.sp,
                textAlign = TextAlign.Center,
                style = TabularStyle,
            )
        }
    }
}
