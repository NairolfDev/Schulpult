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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.ScalingLazyColumnDefaults
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.foundation.lazy.rememberScalingLazyListState
import androidx.wear.compose.material.ChipDefaults
import androidx.wear.compose.material.CompactChip
import androidx.wear.compose.material.Icon
import androidx.wear.compose.material.PositionIndicator
import androidx.wear.compose.material.Text
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.Locale

class MainActivity : ComponentActivity() {
    private val resumeTick = mutableIntStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            Timetable(this, resumeTick.intValue)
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

    WatchTheme(snapshot?.look ?: Look.LINIE) { Box(Modifier.fillMaxSize().background(colors.canvas)) {
        if (snapshot == null || snapshot.isCleared || snapshot.transferOff) {
            EmptyState(
                body = if (snapshot?.transferOff == true) texts.transferOff else texts.openPhone,
                horizontalPad = sidePad + 6.dp,
                // Bei ausgeschalteter Übertragung antwortet das Handy nicht.
                action = if (snapshot?.transferOff == true) null else { { RefreshButton(texts, refresh, requestRefresh) } },
            )
        } else {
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
                item { Column(horizontalAlignment = Alignment.CenterHorizontally) { WatchNow(snapshot, now) } }
                for ((day, rows) in days) {
                    item {
                        Text(
                            texts.dayLabel(day, today),
                            color = colors.text1,
                            fontFamily = colors.look.titleFont,
                            fontWeight = FontWeight.Bold,
                            fontSize = 16.sp,
                            modifier = Modifier.padding(top = 12.dp, bottom = 4.dp),
                        )
                    }
                    items(rows) { WatchLesson(it, snapshot, now) }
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
                            color = colors.exam,
                            title = texts.nextExam,
                            value = "${exam.subject.ifEmpty { exam.title }} · ${texts.dayLabel(exam.day, today)}",
                        )
                    }
                }
                if (due != null) {
                    item {
                        InfoTile(
                            iconRes = R.drawable.ic_assignment,
                            color = colors.homework,
                            title = texts.nextDeadline,
                            value = "${due.subject.ifEmpty { due.title }} · ${texts.dayLabel(due.day, today)}",
                        )
                    }
                }
                snapshot.absence?.let { a ->
                    val ratio = if (a.threshold > 0) a.hours.toFloat() / a.threshold else 0f
                    item {
                        val color = when {
                            ratio < .5f -> colors.success
                            ratio < .75f -> colors.roomChange
                            ratio < 1f -> colors.substitution
                            else -> colors.cancelled
                        }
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
                .background(Brush.verticalGradient(listOf(colors.canvas, colors.canvas.copy(alpha = 0.85f), colors.canvas.copy(alpha = 0f)))),
            contentAlignment = Alignment.TopCenter,
        ) {
            Text(
                WearPayload.clock(now, language),
                color = colors.text1,
                fontWeight = FontWeight.SemiBold,
                fontSize = 13.sp,
                style = TabularStyle,
                modifier = Modifier.padding(top = if (isRound) 8.dp else 6.dp),
            )
        }
    } }
}

@Composable
private fun RefreshButton(texts: WearTexts, state: WearRefresh, onClick: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(top = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        CompactChip(
            onClick = onClick,
            shape = RoundedCornerShape(colors.look.control.dp),
            label = { Text(texts.refresh, fontSize = 13.sp, maxLines = 1) },
            colors = ChipDefaults.secondaryChipColors(backgroundColor = colors.nested, contentColor = colors.text1),
        )
        texts.refreshNote(state)?.let {
            Text(it, color = colors.text2, fontSize = 13.sp, lineHeight = 16.sp, textAlign = TextAlign.Center)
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
                .clip(RoundedCornerShape(colors.look.card.dp))
                .background(colors.now),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                painter = painterResource(R.drawable.ic_complication_units),
                contentDescription = null,
                tint = colors.onNow,
                modifier = Modifier.size(18.dp),
            )
        }
        Spacer(Modifier.height(8.dp))
        Text("Schulpult", color = colors.text1, fontWeight = FontWeight.Bold, fontSize = 16.sp)
        Text(
            body,
            color = colors.text2,
            fontSize = 13.sp,
            lineHeight = 16.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 4.dp),
        )
        action?.invoke()
    }
}

@Composable
private fun InfoTile(iconRes: Int, color: Color, title: String, value: String) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(colors.look.card.dp))
            .background(colors.surface)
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
            Text(title, color = colors.text2, fontSize = 13.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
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
                color = colors.text2,
                fontSize = 13.sp,
                textAlign = TextAlign.Center,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        when {
            note != null -> Text(
                note,
                color = colors.substitution,
                fontSize = 13.sp,
                textAlign = TextAlign.Center,
            )
            updated != null -> Text(
                texts.fromPhone(updated),
                color = colors.text2,
                fontSize = 13.sp,
                textAlign = TextAlign.Center,
                style = TabularStyle,
            )
        }
    }
}
