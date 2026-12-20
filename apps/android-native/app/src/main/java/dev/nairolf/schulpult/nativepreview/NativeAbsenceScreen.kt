package dev.nairolf.schulpult.nativepreview

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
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
    val text = Copy(english)
    fun t(de: String, en: String) = text(de, en)
    val format = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(text.locale)
    val dayHeaderFmt = DateTimeFormatter.ofPattern(if (english) "EEE, d MMM" else "EE., d. MMM", text.locale)
    val cached = remember(credentials) { ModuleSnapshots.load(context, "absence_ledger") }
    var rows by remember(credentials) { mutableStateOf(cached?.optJSONArray("items")) }
    var basis by remember(credentials) { mutableStateOf(ModuleSnapshots.load(context, "absence_calendar")?.optJSONArray("items")?.optJSONObject(0)) }
    var fromCache by remember(credentials) { mutableStateOf(rows != null) }
    var loading by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var refresh by remember { mutableIntStateOf(0) }
    var filter by remember { mutableStateOf<NativeAbsenceStats.Status?>(NativeAbsenceStats.Status.OPEN) }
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
        NativeAbsenceStats.Status.UNKNOWN -> t("Unbekannt", "Unknown")
    }
    @Composable fun statusColor(status: NativeAbsenceStats.Status) = when (status) {
        NativeAbsenceStats.Status.OPEN -> sp.substitution
        NativeAbsenceStats.Status.EXCUSED -> sp.success
        NativeAbsenceStats.Status.UNKNOWN -> sp.roomChange
    }

    val schoolYearLabel = t("Schuljahr ${calendar.start.year}/${calendar.end.year}", "School year ${calendar.start.year}/${calendar.end.year}")
    Column(Modifier.fillMaxSize()) {
        ScreenHeader(t("Fehlzeiten", "Absences"), schoolYearLabel) {
            IconButton(onClick = { showSettings = true }) { Icon(Ico.tune, t("Grenze und Frist", "Limit and deadline"), tint = sp.text1) }
            if (rows != null) IconButton(onClick = { showExport = true }) { Icon(Ico.print, t("Drucken / Export", "Print / Export"), tint = sp.text1) }
            if (loading) CircularProgressIndicator(Modifier.padding(12.dp).size(22.dp), strokeWidth = 2.dp, color = sp.accent)
            else IconButton(onClick = { refresh++ }, enabled = online) { Icon(Ico.refresh, t("Aktualisieren", "Refresh"), tint = sp.text1) }
        }
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (fromCache || rows == null || failed) item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (fromCache) Banner(t("Gespeicherter Stand", "Saved snapshot"))
                    if (rows == null || failed) Banner(t("Fehlzeiten sind derzeit nicht verfügbar.", "Absences are currently unavailable."), error = true)
                }
            }
            if (rows != null) {
                item {
                    val open = displayed.filter { it.first.status == NativeAbsenceStats.Status.OPEN }.sumOf { it.second }
                    val excused = displayed.filter { it.first.status == NativeAbsenceStats.Status.EXCUSED }.sumOf { it.second }
                    val unknown = displayed.filter { it.first.status == NativeAbsenceStats.Status.UNKNOWN }.sumOf { it.second }
                    val openEntries = displayed.count { it.first.status == NativeAbsenceStats.Status.OPEN }
                    val overdue = displayed.count { (e, _) -> e.status == NativeAbsenceStats.Status.OPEN && NativeAbsenceStats.daysLeft(e.deadline ?: e.end.plusDays(deadlineDays.toLong()), today) < 0 }
                    val level = NativeAbsenceStats.severity(open, limit)
                    val warn = level >= 3
                    val tint = Color(NativeAbsenceStats.severityColor(open, limit))

                    SpCard(Modifier.fillMaxWidth(), border = if (warn) tint.copy(alpha = 0.55f) else sp.border) {
                        Column(Modifier.fillMaxWidth().padding(vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                            AbsenceRing(open, limit, tint)
                            Spacer(Modifier.height(10.dp))
                            Text(
                                when (level) {
                                    0 -> t("Alles entschuldigt", "All excused")
                                    4 -> t("Grenze erreicht", "Limit reached")
                                    else -> t("Unentschuldigt", "Unexcused")
                                },
                                style = MaterialTheme.typography.titleLarge,
                                fontWeight = FontWeight.Bold,
                                color = if (warn) tint else sp.text1,
                                textAlign = TextAlign.Center,
                            )
                            Spacer(Modifier.height(6.dp))
                            Text(
                                when (level) {
                                    0 -> t("Alles entschuldigt – super!", "Everything excused – great!")
                                    1 -> t("Noch im grünen Bereich.", "Still in the green.")
                                    2 -> t("Behalte das im Auge und entschuldige bald.", "Keep an eye on it and excuse soon.")
                                    3 -> t("Nur noch ${(limit - open).coerceAtLeast(0)} Std. bis zur Grenze!", "Only ${(limit - open).coerceAtLeast(0)} periods left before limit!")
                                    else -> t("$limit Stunden erreicht! Sofort entschuldigen.", "$limit periods reached! Excuse immediately.")
                                },
                                style = MaterialTheme.typography.bodyMedium,
                                color = if (warn) tint else sp.text2,
                                textAlign = TextAlign.Center,
                            )
                            Spacer(Modifier.height(20.dp))
                            // 3-spaltige Kennzahlen wie in de-5-absences.png.
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
                                AbsenceStatColumn("$open", t("Unentschuldigt", "Unexcused"), Modifier.weight(1f))
                                AbsenceStatColumn("$excused", t("Entschuldigt", "Excused"), Modifier.weight(1f))
                                AbsenceStatColumn("$openEntries", t("Offen", "Open"), Modifier.weight(1f))
                            }
                            if (unknown > 0 || overdue > 0) {
                                Spacer(Modifier.height(12.dp))
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    if (unknown > 0) StatusPill(t("Unbekannt: $unknown", "Unknown: $unknown"), sp.roomChange)
                                    if (overdue > 0) StatusPill(if (overdue == 1) t("1 überfällig", "1 overdue") else t("$overdue überfällig", "$overdue overdue"), sp.cancelled)
                                }
                            }
                            if (calendar.yearFallback || calendar.slots.isEmpty() || calendar.holidaysMissing) {
                                Spacer(Modifier.height(10.dp))
                                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    if (calendar.yearFallback) Text(t("Geschätztes Schuljahr", "Estimated school year"), style = MaterialTheme.typography.bodySmall, color = sp.text3, textAlign = TextAlign.Center)
                                    if (calendar.slots.isEmpty()) Text(t("Fehlstunden geschätzt: 50 Min. zwischen 8 und 17 Uhr.", "Periods estimated in 50-min units between 08:00 and 17:00."), style = MaterialTheme.typography.bodySmall, color = sp.text3, textAlign = TextAlign.Center)
                                    if (calendar.holidaysMissing) Text(t("Ferientermine fehlen beim Berechnen.", "School holidays are unavailable for this calculation."), style = MaterialTheme.typography.bodySmall, color = sp.text3, textAlign = TextAlign.Center)
                                }
                            }
                            Spacer(Modifier.height(20.dp))
                            PrimaryButton(
                                t("Jetzt entschuldigen", "Excuse now"),
                                { showExport = true },
                                modifier = Modifier.fillMaxWidth(),
                                icon = Ico.print,
                            )
                            if (online) {
                                Spacer(Modifier.height(8.dp))
                                SoftButton(
                                    t("Abwesenheit melden", "Report absence"),
                                    { showReport = true },
                                    modifier = Modifier.fillMaxWidth(),
                                    enabled = !loading,
                                )
                            }
                            Spacer(Modifier.height(10.dp))
                            Text(
                                t("Grenze und Frist änderst du in den Einstellungen.", "Change limit and deadline in settings."),
                                style = MaterialTheme.typography.bodySmall,
                                color = sp.text3,
                                textAlign = TextAlign.Center,
                            )
                        }
                    }
                }
                item {
                    val filterOptions = listOf(NativeAbsenceStats.Status.OPEN, NativeAbsenceStats.Status.EXCUSED, null)
                    SegmentedPill(
                        options = listOf(t("Offen", "Open"), t("Entschuldigt", "Excused"), t("Alle", "All")),
                        selectedIndex = filterOptions.indexOf(filter).coerceAtLeast(0),
                        onSelect = { filter = filterOptions[it] },
                        modifier = Modifier.fillMaxWidth(),
                        expand = true,
                    )
                }
                val filtered = displayed.filter { filter == null || it.first.status == filter }
                if (filtered.isEmpty()) item {
                    EmptyStateCard(
                        Ico.checkCircle,
                        if (filter == NativeAbsenceStats.Status.OPEN) t("Alles entschuldigt", "All excused") else t("Keine Einträge", "No entries"),
                        if (filter == NativeAbsenceStats.Status.OPEN) t("Keine offenen Fehlzeiten.", "No open absences.") else null,
                    )
                }
                items(NativeAbsenceStats.groupByDay(filtered.map { it.first }, calendar)) { day ->
                    val badgeColor = if (day.allExcused) sp.success else if (day.anyOpen) sp.substitution else sp.roomChange
                    SpCard(Modifier.fillMaxWidth()) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Box(
                                Modifier
                                    .size(48.dp)
                                    .clip(RoundedCornerShape(14.dp))
                                    .background(badgeColor.copy(alpha = 0.14f)),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text("${day.date.dayOfMonth}", fontSize = 19.sp, fontWeight = FontWeight.Bold, color = badgeColor)
                            }
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Text(day.date.format(dayHeaderFmt), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = sp.text1)
                                    StatusPill(
                                        if (day.allExcused) t("entschuldigt", "excused") else if (day.anyOpen) t("offen", "open") else t("unbekannt", "unknown"),
                                        badgeColor,
                                    )
                                }
                                Text(
                                    listOfNotNull(t("${day.units} Std.", "${day.units} periods"), day.reason.takeIf { it.isNotBlank() }).joinToString(" · "),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = sp.text2,
                                )
                            }
                            if (day.anyOpen) IconButton(onClick = { printDay = day }) {
                                Icon(Ico.print, t("Drucken", "Print"), tint = sp.accent)
                            }
                        }
                        if (day.items.isNotEmpty()) {
                            HorizontalDivider(Modifier.padding(vertical = 10.dp), color = sp.border)
                            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                day.items.forEach { entry ->
                                    val units = NativeAbsenceStats.units(entry, calendar)
                                    val range = if (entry.start == entry.end) "%02d:%02d–%02d:%02d".format(Locale.ROOT, entry.from / 60, entry.from % 60, entry.until / 60 % 24, entry.until % 60)
                                    else "${entry.start.format(format)} – ${entry.end.format(format)}"
                                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(sp.nested).padding(10.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                            Text(range, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                            StatusPill("${label(entry.status)} · $units", statusColor(entry.status))
                                        }
                                        if (entry.reason.isNotBlank()) Text(entry.reason, style = MaterialTheme.typography.bodySmall, color = sp.text1)
                                        if (entry.note.isNotBlank()) Text(entry.note, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                        if (entry.status == NativeAbsenceStats.Status.OPEN) {
                                            val until = entry.deadline ?: entry.end.plusDays(deadlineDays.toLong())
                                            val prefix = if (entry.deadline == null) t("Geschätzte Frist", "Estimated deadline") else t("Frist", "Deadline")
                                            val left = NativeAbsenceStats.daysLeft(until, today)
                                            val countdown = when {
                                                left < 0 -> t("abgelaufen am ${until.format(format)}", "passed on ${until.format(format)}")
                                                left == 0 -> t("läuft heute ab", "due today")
                                                left == 1 -> t("noch 1 Tag", "1 day left")
                                                else -> t("noch $left Tage", "$left days left")
                                            }
                                            Text("$prefix · ${until.format(format)} · $countdown", style = MaterialTheme.typography.bodySmall, color = if (left < 0) sp.cancelled else sp.text2, fontWeight = if (left <= 1) FontWeight.SemiBold else FontWeight.Normal)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                item {
                    EmptyStateCard(
                        Ico.absences,
                        t("Keine Fehlzeitendaten", "No absence data"),
                        t("Melde eine Abwesenheit oder aktualisiere die Daten online.", "Report an absence or refresh while online."),
                        action = {
                            SoftButton(t("Abwesenheit melden", "Report absence"), { showReport = true }, enabled = online && !loading)
                        },
                    )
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
        SpDialog(onDismissRequest = { showSettings = false }, title = { Text(t("Grenze und Frist", "Limit and deadline")) }, text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SpField(proposedLimit, { proposedLimit = it }, t("Fehlstundengrenze (1–500)", "Class period limit (1–500)"), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
                SpField(proposedDays, { proposedDays = it }, t("Entschuldigungsfrist (1–60 Tage)", "Excuse deadline (1–60 days)"), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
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
            }) { Text(t("Speichern", "Save"), color = if (hours != null && days != null) sp.accent else sp.text3) }
        }, dismissButton = { TextButton(onClick = { showSettings = false }) { Text(t("Abbrechen", "Cancel"), color = sp.text2) } })
    }
}

@Composable
private fun AbsenceStatColumn(value: String, label: String, modifier: Modifier = Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(value, fontSize = 24.sp, fontWeight = FontWeight.Bold, color = sp.text1)
        Text(label, fontSize = 12.sp, color = sp.text2, maxLines = 1)
    }
}

/** Zentrierter 270°-Verlaufsring „X / Grenze“ wie in de-5-absences.png. */
@Composable
private fun AbsenceRing(hours: Int, limit: Int, tint: Color) {
    val track = sp.nested
    val ratio = if (limit <= 0) 0f else (hours.toFloat() / limit).coerceIn(0f, 1f)
    Box(Modifier.size(182.dp), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val strokePx = 15.dp.toPx()
            val stroke = Stroke(width = strokePx, cap = StrokeCap.Round)
            val inset = strokePx / 2f + 2.dp.toPx()
            val box = Size(size.width - 2 * inset, size.height - 2 * inset)
            drawArc(track, 135f, 270f, false, Offset(inset, inset), box, style = stroke)
            if (ratio > 0f) {
                val sweepBrush = Brush.sweepGradient(
                    0.0f to Color(0xFF16A34A),
                    0.30f to Color(0xFFEAB308),
                    0.56f to Color(0xFFF97316),
                    0.75f to Color(0xFFDC2626),
                    1.0f to Color(0xFFDC2626),
                    center = Offset(size.width / 2f, size.height / 2f),
                )
                rotate(degrees = 135f, pivot = Offset(size.width / 2f, size.height / 2f)) {
                    drawArc(sweepBrush, 0f, 270f * ratio, false, Offset(inset, inset), box, style = stroke)
                }
            }
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                "$hours",
                fontSize = 46.sp,
                fontWeight = FontWeight.Bold,
                color = tint,
                lineHeight = 48.sp,
            )
            Text(
                "/ $limit",
                fontSize = 20.sp,
                fontWeight = FontWeight.SemiBold,
                color = sp.text3,
            )
        }
    }
}
