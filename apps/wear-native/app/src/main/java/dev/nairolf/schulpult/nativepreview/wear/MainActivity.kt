package dev.nairolf.schulpult.nativepreview.wear

import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.wear.compose.material.MaterialTheme
import androidx.wear.compose.material.Text
import androidx.wear.compose.material.Colors
import androidx.wear.compose.foundation.lazy.ScalingLazyColumn
import androidx.wear.compose.foundation.lazy.items
import kotlinx.coroutines.delay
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
    DisposableEffect(context) {
        val prefs = context.getSharedPreferences(WearPayload.PREFS, Context.MODE_PRIVATE)
        val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
            if (key == WearPayload.KEY) payload = WearPayload.load(context)
        }
        prefs.registerOnSharedPreferenceChangeListener(listener)
        onDispose { prefs.unregisterOnSharedPreferenceChangeListener(listener) }
    }
    LaunchedEffect(Unit) { while (true) { now = System.currentTimeMillis(); delay(20_000) } }
    val language = payload?.language ?: if (Locale.getDefault().language == "de") "de" else "en"
    val texts = WearTexts(language)
    val state = payload?.at(now)
    val lessons = payload?.lessons?.filter { it.end > now } ?: emptyList()
    ScalingLazyColumn(
        modifier = Modifier.fillMaxSize().background(Color.Black),
        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 22.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        item { Text("Schulpult", color = Color.White, fontWeight = FontWeight.Bold, fontSize = 14.sp) }
        if (payload == null) {
            item { Text(texts.openPhone, textAlign = TextAlign.Center, color = Color.LightGray, fontSize = 12.sp) }
        } else {
            item {
                val current = state?.current
                val next = state?.next
                Column(Modifier.fillMaxWidth().background(DeepBlue, RoundedCornerShape(18.dp)).padding(10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(if (current != null) texts.now else if (next != null) texts.next else texts.free, color = Color.White, fontSize = 11.sp)
                    val featured = current ?: next
                    Text(featured?.label ?: texts.noLessons, color = Color.White, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center, fontSize = 15.sp)
                    if (featured != null) Text(listOf(featured.room, if (current != null) texts.until(payload!!.time(featured.end)) else texts.from(payload!!.time(featured.start))).filter { it.isNotEmpty() }.joinToString(" · "), color = Color.White, fontSize = 11.sp, textAlign = TextAlign.Center)
                }
            }
            if (lessons.isEmpty()) item { Text(texts.noLessons, color = Color.LightGray, fontSize = 12.sp) }
            items(lessons) { lesson ->
                Column(Modifier.fillMaxWidth().background(Surface, RoundedCornerShape(14.dp)).padding(9.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(texts.dayLabel(payload!!.day(lesson.start), payload!!.day(now)), color = Color(0xFF80CBC4), fontSize = 10.sp)
                    Text(lesson.label, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 13.sp, textAlign = TextAlign.Center)
                    val status = when (lesson.state) {
                        "cancelled" -> if (language == "de") "Entfall" else "Cancelled"
                        "changed" -> if (language == "de") "Änderung" else "Changed"
                        "exam" -> if (language == "de") "Prüfung" else "Exam"
                        "extra" -> if (language == "de") "Zusatzstunde" else "Extra lesson"
                        else -> ""
                    }
                    Text(listOf("${payload!!.time(lesson.start)}–${payload!!.time(lesson.end)}", lesson.room, status).filter { it.isNotEmpty() }.joinToString(" · "), color = Color.LightGray, fontSize = 10.sp, textAlign = TextAlign.Center)
                }
            }
        }
    }
}
