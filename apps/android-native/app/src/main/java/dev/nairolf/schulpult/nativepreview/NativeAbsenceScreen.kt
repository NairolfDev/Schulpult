package dev.nairolf.schulpult.nativepreview

import android.content.Context
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import org.json.JSONArray
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

@Composable
internal fun NativeAbsenceScreen(repository: SchoolRepository, credentials: Credentials, online: Boolean, english: Boolean, openExport: Boolean = false, onExportOpened: () -> Unit = {}, onChanged: () -> Unit) {
    val context = LocalContext.current
    val today = LocalDate.now()
    val preferences = remember(context) { context.getSharedPreferences("native_settings", Context.MODE_PRIVATE) }
    val profile = remember(credentials) { NativeProfileSync.profileId(credentials.server, credentials.school, credentials.username) }
    fun t(de: String, en: String) = if (english) en else de
    val format = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(if (english) Locale.UK else Locale.GERMANY)
    val cached = remember(credentials) { ModuleSnapshots.load(context, "absence_ledger") }
    var rows by remember(credentials) { mutableStateOf(cached?.optJSONArray("items")) }
    var basis by remember(credentials) { mutableStateOf(ModuleSnapshots.load(context, "absence_calendar")?.optJSONArray("items")?.optJSONObject(0)) }
    var fromCache by remember(credentials) { mutableStateOf(rows != null) }
    var loading by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var refresh by remember { mutableIntStateOf(0) }
    var filter by remember { mutableStateOf<NativeAbsenceStats.Status?>(null) }
    var limit by remember(profile) { mutableIntStateOf(preferences.getInt("absenceThresholdHours:$profile", 32)) }
    var deadlineDays by remember(profile) { mutableIntStateOf(preferences.getInt("excuseDeadlineDays:$profile", 7)) }
    var showSettings by remember { mutableStateOf(false) }
    var showExport by remember { mutableStateOf(false) }
    var showReport by remember { mutableStateOf(false) }
    var printDay by remember { mutableStateOf<NativeAbsenceStats.Day?>(null) }
    // Widget shortcut "Print / Export": open the export dialog as soon as the saved entries are there.
    LaunchedEffect(openExport, rows != null) { if (openExport && rows != null) { showExport = true; onExportOpened() } }

    LaunchedEffect(credentials, online, refresh) {
        if (!online) return@LaunchedEffect
        loading = true
        failed = false
        try {
            val result = repository.modules(today, absenceOnly = true)
            val records = result["absence_ledger"]
            if (records == null) {
                failed = true
                fromCache = rows != null
                return@LaunchedEffect
            }
            ModuleSnapshots.save(context, credentials, result)
            rows = records
            basis = result["absence_calendar"]?.optJSONObject(0)
            fromCache = false
            onChanged()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            failed = true
            fromCache = rows != null
        } finally { loading = false }
    }

    val calendar = NativeAbsenceStats.calendar(today, basis?.optJSONObject("year"), basis?.optJSONArray("grid"), basis?.optJSONArray("holidays"))
    LaunchedEffect(rows, basis, limit) {
        PlatformHooks.updateWearExtras(context, "abs", WearExtras.absenceJson(rows, basis, limit, today))
    }
    val displayed = NativeAbsenceStats.entries(rows ?: JSONArray()).filter { it.start in calendar.start..calendar.end }
        .map { it to NativeAbsenceStats.units(it, calendar) }
    fun label(status: NativeAbsenceStats.Status) = when (status) {
        NativeAbsenceStats.Status.OPEN -> t("Offen", "Open")
        NativeAbsenceStats.Status.EXCUSED -> t("Entschuldigt", "Excused")
        NativeAbsenceStats.Status.UNKNOWN -> t("Status unbekannt", "Unknown status")
    }

    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        item {
            Text(t("Fehlzeiten", "Absences"), style = MaterialTheme.typography.headlineSmall)
            Text("${calendar.start.format(format)} – ${calendar.end.format(format)}")
            if (loading) LinearProgressIndicator(Modifier.fillMaxWidth())
            if (fromCache) Text(t("Gespeicherter Stand", "Saved snapshot"))
            if (rows == null || failed) Text(t("Fehlzeiten sind derzeit nicht verfügbar.", "Absences are currently unavailable."))
            Row {
                TextButton(onClick = { refresh++ }, enabled = online && !loading) { Text(t("Aktualisieren", "Refresh")) }
                TextButton(onClick = { showSettings = true }) { Text(t("Grenze und Frist", "Limit and deadline")) }
            }
            if (rows != null) TextButton(onClick = { showExport = true }) { Text(t("Exportieren", "Export")) }
            TextButton(onClick = { showReport = true }, enabled = online && !loading) { Text(t("Abwesenheit melden", "Report absence")) }
        }
        if (rows != null) {
            item {
                val open = displayed.filter { it.first.status == NativeAbsenceStats.Status.OPEN }.sumOf { it.second }
                val excused = displayed.filter { it.first.status == NativeAbsenceStats.Status.EXCUSED }.sumOf { it.second }
                val unknown = displayed.filter { it.first.status == NativeAbsenceStats.Status.UNKNOWN }.sumOf { it.second }
                val level = NativeAbsenceStats.severity(open, limit)
                val warn = level >= 3
                val tint = androidx.compose.ui.graphics.Color(NativeAbsenceStats.severityColor(open, limit))
                Text(t("Unentschuldigte Fehlstunden", "Unexcused class periods") + " · $open / $limit", color = if (warn) tint else MaterialTheme.colorScheme.onSurface)
                AbsenceRing(open, limit, tint)
                Text(when (level) {
                    0 -> t("Alles entschuldigt – super!", "Everything excused – great!")
                    1 -> t("Noch im grünen Bereich.", "Still in the green.")
                    2 -> t("Behalte das im Auge und entschuldige bald.", "Keep an eye on it and excuse soon.")
                    3 -> t("Achtung: nur noch ${(limit - open).coerceAtLeast(0)} Stunden bis zur Grenze! Bitte jetzt entschuldigen.", "Careful: only ${(limit - open).coerceAtLeast(0)} periods left before the limit! Please excuse now.")
                    else -> t("$limit unentschuldigte Stunden erreicht! Entschuldige SOFORT – sonst droht die Abmeldung vom Schulbesuch.", "$limit unexcused periods reached! Excuse IMMEDIATELY – otherwise you risk being deregistered from school.")
                }, color = if (warn) tint else MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
                val openEntries = displayed.count { it.first.status == NativeAbsenceStats.Status.OPEN }
                val overdue = displayed.count { (e, _) -> e.status == NativeAbsenceStats.Status.OPEN && NativeAbsenceStats.daysLeft(e.deadline ?: e.end.plusDays(deadlineDays.toLong()), today) < 0 }
                Text(t("Offene Einträge", "Open entries") + " · $openEntries")
                if (overdue > 0) Text(t(if (overdue == 1) "1 Eintrag ist älter als die Frist" else "$overdue Einträge sind älter als die Frist", if (overdue == 1) "1 entry is past the deadline" else "$overdue entries are past the deadline"), color = MaterialTheme.colorScheme.error)
                Text(t("Entschuldigte Fehlstunden", "Excused class periods") + " · $excused")
                if (unknown > 0) Text(t("Fehlstunden mit unbekanntem Status", "Class periods with unknown status") + " · $unknown")
                if (calendar.yearFallback) Text(t("Geschätztes Schuljahr", "Estimated school year"), style = MaterialTheme.typography.bodySmall)
                if (calendar.slots.isEmpty()) Text(t("Fehlstunden geschätzt: 50 Minuten zwischen 8 und 17 Uhr.", "Class periods estimated in 50-minute units between 08:00 and 17:00."), style = MaterialTheme.typography.bodySmall)
                if (calendar.holidaysMissing) Text(t("Ferientermine fehlen beim Berechnen.", "School holidays are unavailable for this calculation."), style = MaterialTheme.typography.bodySmall)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    for (status in listOf(null, NativeAbsenceStats.Status.OPEN, NativeAbsenceStats.Status.EXCUSED)) {
                        FilterChip(selected = status == filter, onClick = { filter = status }, label = { Text(status?.let(::label) ?: t("Alle", "All")) })
                    }
                }
            }
            val filtered = displayed.filter { filter == null || it.first.status == filter }
            if (filtered.isEmpty()) item { Text(t("Keine Einträge", "No entries")) }
            items(NativeAbsenceStats.groupByDay(filtered.map { it.first }, calendar)) { day ->
              ElevatedCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp)) {
                    Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(day.date.format(format), style = MaterialTheme.typography.titleMedium)
                            Text(t("${day.units} Fehlstunden", "${day.units} class periods") + " · " + if (day.allExcused) t("Entschuldigt", "Excused") else if (day.anyOpen) t("Offen", "Open") else t("Status unbekannt", "Unknown status"))
                            if (day.reason.isNotBlank()) Text(day.reason, style = MaterialTheme.typography.bodySmall)
                        }
                        if (day.anyOpen) TextButton(onClick = { printDay = day }) { Text(t("Drucken", "Print")) }
                    }
                    day.items.forEach { entry -> val units = NativeAbsenceStats.units(entry, calendar)
                    Column(Modifier.padding(top = 8.dp)) {
                        val range = if (entry.start == entry.end) "%02d:%02d–%02d:%02d".format(entry.from / 60, entry.from % 60, entry.until / 60 % 24, entry.until % 60) else "${entry.start.format(format)} – ${entry.end.format(format)}"
                        Text(range, style = MaterialTheme.typography.titleSmall)
                        Text("${label(entry.status)} · $units")
                        if (entry.reason.isNotBlank()) Text(entry.reason)
                        if (entry.note.isNotBlank()) Text(entry.note)
                        if (entry.status == NativeAbsenceStats.Status.OPEN) {
                            val until = entry.deadline ?: entry.end.plusDays(deadlineDays.toLong())
                            val prefix = if (entry.deadline == null) t("Geschätzte Frist", "Estimated deadline") else t("Frist", "Deadline")
                            val left = NativeAbsenceStats.daysLeft(until, today)
                            val countdown = when {
                                left < 0 -> t("Frist abgelaufen am ${until.format(format)}", "Deadline passed on ${until.format(format)}")
                                left == 0 -> t("Frist läuft heute ab", "deadline is today")
                                left == 1 -> t("noch 1 Tag Frist", "1 day left")
                                else -> t("noch $left Tage Frist", "$left days left")
                            }
                            Text("$prefix · ${until.format(format)} · $countdown", color = if (left < 0) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurface)
                        }
                    }
                    }
                }
              }
            }
        }
    }
    if (showExport) NativeAbsenceExportDialog(displayed.map { it.first }, calendar, english, NativeProfileDetails.from(basis?.optJSONObject("appData"), basis?.optJSONObject("pageConfig")), profile, credentials.school) { showExport = false }
    printDay?.let { day ->
        NativeAbsenceExportDialog(day.items, calendar, english, NativeProfileDetails.from(basis?.optJSONObject("appData"), basis?.optJSONObject("pageConfig")), profile, credentials.school) { printDay = null }
    }
    if (showReport) NativeAbsenceReportDialog(repository, credentials, english) { sent ->
        showReport = false
        if (sent) refresh++
    }
    if (showSettings) {
        var proposedLimit by remember { mutableStateOf(limit.toString()) }
        var proposedDays by remember { mutableStateOf(deadlineDays.toString()) }
        val hours = proposedLimit.toIntOrNull()?.takeIf { it in 1..500 }
        val days = proposedDays.toIntOrNull()?.takeIf { it in 1..60 }
        AlertDialog(onDismissRequest = { showSettings = false }, title = { Text(t("Grenze und Frist", "Limit and deadline")) }, text = {
            Column {
                OutlinedTextField(proposedLimit, { proposedLimit = it }, label = { Text(t("Fehlstundengrenze (1–500)", "Class period limit (1–500)")) }, singleLine = true)
                OutlinedTextField(proposedDays, { proposedDays = it }, label = { Text(t("Entschuldigungsfrist (1–60 Tage)", "Excuse deadline (1–60 days)")) }, singleLine = true)
            }
        }, confirmButton = {
            TextButton(enabled = hours != null && days != null, onClick = {
                if (hours != null && days != null) {
                    limit = hours; deadlineDays = days
                    preferences.edit().putInt("absenceThresholdHours:$profile", limit).putInt("excuseDeadlineDays:$profile", deadlineDays).apply()
                    onChanged()
                    PlatformHooks.refreshWidgets(context)
                    showSettings = false
                }
            }) { Text(t("Speichern", "Save")) }
        }, dismissButton = { TextButton(onClick = { showSettings = false }) { Text(t("Abbrechen", "Cancel")) } })
    }
}

/** Ring „X / Grenze“ in der Warnfarbe, wie AbsenceGauge in Flutter. */
@Composable
private fun AbsenceRing(hours: Int, limit: Int, tint: androidx.compose.ui.graphics.Color) {
    val track = MaterialTheme.colorScheme.surfaceVariant
    val ratio = if (limit <= 0) 0f else (hours.toFloat() / limit).coerceIn(0f, 1f)
    Box(Modifier.fillMaxWidth().height(130.dp), contentAlignment = androidx.compose.ui.Alignment.Center) {
        androidx.compose.foundation.Canvas(Modifier.size(120.dp)) {
            val stroke = androidx.compose.ui.graphics.drawscope.Stroke(width = 14.dp.toPx(), cap = androidx.compose.ui.graphics.StrokeCap.Round)
            val inset = 7.dp.toPx()
            val box = androidx.compose.ui.geometry.Size(size.width - 2 * inset, size.height - 2 * inset)
            drawArc(track, 0f, 360f, false, androidx.compose.ui.geometry.Offset(inset, inset), box, style = stroke)
            if (ratio > 0f) drawArc(tint, -90f, 360f * ratio, false, androidx.compose.ui.geometry.Offset(inset, inset), box, style = stroke)
        }
        Text("$hours / $limit", style = MaterialTheme.typography.titleLarge, color = tint)
    }
}
