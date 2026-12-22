package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.json.JSONObject
import org.json.JSONTokener
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

private fun json(value: String): Any = JSONTokener(value).nextValue()
private fun shortDay(day: LocalDate, text: Copy) = day.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(text.locale))

/** Sprechstunden der Lehrkräfte einer Klasse, nur zum Ansehen. */
@Composable
internal fun OfficeHoursScreen(session: SchoolSession, text: Copy, refreshKey: Int) {
    val context = LocalContext.current
    val classes = rememberLoaded(session.store, session.scope, UntisResource.officeClasses.key) { UntisExtras.officeClasses(json(it)) }
    var chosen by remember(session) { mutableStateOf<Long?>(null) }
    var picking by remember { mutableStateOf(false) }
    var week by remember { mutableStateOf(mondayOf(LocalDate.now())) }
    var refresh by remember { mutableIntStateOf(0) }
    val own = remember(session, classes.value) { session.ownClass()?.toLong()?.takeIf { id -> classes.value.orEmpty().any { it.id == id } } }
    val current = classes.value.orEmpty().let { all -> all.firstOrNull { it.id == (chosen ?: own) } ?: all.firstOrNull() }
    val firstRefresh = remember { refreshKey }
    val force = refresh > 0 || refreshKey != firstRefresh
    LaunchedEffect(session, refresh, refreshKey) { session.untisResource(UntisResource.officeClasses, force) }
    val what = current?.let { UntisResource.officeHours(it.id, week.format(DateTimeFormatter.BASIC_ISO_DATE)) }
    LaunchedEffect(session, what?.key, refresh, refreshKey) { what?.let { session.untisResource(it, force) } }
    val hours = what?.let { rememberLoaded(session.store, session.scope, it.key) { json -> UntisExtras.officeHours(json(json)) } }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(text("Sprechstunden", "Office hours"), standText(hours?.at ?: classes.at, text)) {
            IconButton({ refresh++ }) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = sp.onHeader) }
        }
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            val hint = classes.hint(text)
            if (hint != null) item { Text(hint, color = sp.text2) }
            else item {
                Row(Modifier.horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SoftButton(text("Klasse ", "Class ") + current?.name.orEmpty(), { picking = true }, icon = Ico.group, enabled = current != null)
                    IconButton({ week = week.minusWeeks(1) }) { Icon(Ico.back, text("Vorige Woche", "Previous week"), tint = sp.text1) }
                    Text(text("Woche ab ", "Week of ") + shortDay(week, text), color = sp.text1)
                    IconButton({ week = week.plusWeeks(1) }) { Icon(Ico.next, text("Nächste Woche", "Next week"), tint = sp.text1) }
                }
            }
            if (hint == null && hours != null) {
                hours.hint(text)?.let { item { Text(it, color = sp.text2) } }
                if (hours.entry.failure == LoadFailure.NETWORK && hours.value != null) item { Banner(text("Aktualisierung fehlgeschlagen.", "Refresh failed."), error = true) }
                if (hours.value?.isEmpty() == true) item { EmptyStateCard(Ico.schedule, text("Keine Sprechstunden in dieser Woche", "No office hours this week")) }
                items(hours.value.takeUnless { hours.forbidden }.orEmpty()) { row ->
                    SpCard(Modifier.fillMaxWidth()) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Column(Modifier.weight(1f)) {
                                Text(row.teacher, style = MaterialTheme.typography.titleMedium, color = sp.text1)
                                val time = row.start + if (row.end.isNotEmpty()) "–${row.end}" else ""
                                Text(listOf(row.whenText, time, row.room).filter(String::isNotBlank).joinToString(" · "), color = sp.text2)
                            }
                            if (row.email.isNotBlank()) IconButton({
                                runCatching { context.startActivity(android.content.Intent(android.content.Intent.ACTION_SENDTO, android.net.Uri.fromParts("mailto", row.email, null))) }
                            }) { Icon(Ico.send, text("E-Mail an ${row.teacher}", "Email ${row.teacher}"), tint = sp.accent) }
                        }
                    }
                }
            }
        }
    }
    if (picking) SpDialog({ picking = false }, { Text(text("Klasse wählen", "Choose class")) }, {
        LazyColumn(Modifier.heightIn(max = 420.dp)) {
            items(classes.value.orEmpty(), key = { it.id }) { row ->
                TextButton({ chosen = row.id; picking = false }) { Text(row.name, color = if (row.id == current?.id) sp.accent else sp.text1, fontWeight = if (row.id == current?.id) FontWeight.Bold else null) }
            }
        }
    }, { TextButton({ picking = false }) { Text(text("Schließen", "Close"), color = sp.accent) } })
}

/** Klassendienste und Befreiungen; ein gesperrter Teil fehlt einfach. */
@Composable
internal fun ServicesScreen(session: SchoolSession, text: Copy, refreshKey: Int) {
    val scope = rememberCoroutineScope()
    val firstRefresh = remember { refreshKey }
    LaunchedEffect(session, refreshKey) { session.loadServices(force = refreshKey != firstRefresh) }
    val parts = listOf("classServices" to text("Klassendienste", "Class services"), "exemptions" to text("Befreiungen", "Exemptions"))
        .map { (key, title) -> title to rememberLoaded(session.store, session.scope, key) { UntisExtras.dateRows(json(it)) } }
    Column(Modifier.fillMaxSize()) {
        ScreenHeader(text("Dienste", "Services"), standText(parts.mapNotNull { it.second.at }.minOrNull(), text)) {
            IconButton({ scope.launch { session.loadServices(force = true) } }) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = sp.onHeader) }
        }
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (parts.all { it.second.forbidden }) item { Text(loadHint(LoadState.FORBIDDEN, text).orEmpty(), color = sp.text2) }
            parts.filterNot { it.second.forbidden }.forEach { (title, rows) ->
                item { SectionLabel(title) }
                rows.hint(text)?.let { item { Text(it, color = sp.text2) } }
                if (rows.value?.isEmpty() == true) item { Text(text("Keine Einträge in den nächsten vier Wochen.", "No entries in the next four weeks."), color = sp.text2) }
                items(rows.value.orEmpty()) { row ->
                    SpCard(Modifier.fillMaxWidth()) {
                        Text(row.title, fontWeight = FontWeight.SemiBold, color = sp.text1)
                        Text(listOfNotNull(shortDay(row.from, text), row.to?.let { shortDay(it, text) }).joinToString(" – "), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                        if (row.text.isNotEmpty()) Text(row.text, color = sp.text1)
                    }
                }
            }
        }
    }
}

/** Sitzung für Stellen tief im Baum, die etwas nachladen; null ohne Anmeldung. */
internal val LocalSchoolSession = staticCompositionLocalOf<SchoolSession?> { null }

/** Lehrstoff, Hausübung, Notizen und Anhänge einer Stunde; gibt es nichts oder ist es gesperrt, steht hier nichts. */
@Composable
internal fun LessonExtras(l: Lesson, text: Copy) {
    val session = LocalSchoolSession.current ?: return
    // Der Schlüssel hängt nur an der Stunde, darum steht der gespeicherte Stand schon vor der Anmeldung.
    val key = remember(l) { UntisResource.lesson(l, SchoolRepository.Person(0, 0)).key }
    LaunchedEffect(session, key) {
        if (session.forbidden(key)) return@LaunchedEffect
        val person = try { session.repository.person() } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled } catch (_: Exception) { return@LaunchedEffect }
        session.untisResource(UntisResource.lesson(l, person))
    }
    val info = rememberLoaded(session.store, session.scope, key) { UntisExtras.lessonInfo(json(it)) }.takeUnless { it.forbidden }?.value ?: return
    if (info.empty) return
    Spacer(Modifier.height(8.dp))
    listOf(text("Lehrstoff", "Topic") to info.topic, text("Hausübung", "Homework") to info.homework.joinToString("\n") { "• $it" }, text("Notizen", "Notes") to info.notes, text("Anhänge", "Attachments") to info.files.joinToString("\n") { "• $it" })
        .filter { it.second.isNotEmpty() }.forEach { (title, value) ->
            Text(title, Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleSmall, color = sp.text1)
            Text(value, color = sp.text1, style = MaterialTheme.typography.bodyMedium)
        }
}
