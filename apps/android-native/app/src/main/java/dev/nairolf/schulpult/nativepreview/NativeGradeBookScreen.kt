package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.roundToInt

private fun categoryLabel(category: String, english: Boolean): String {
    val i = gradeCategories.indexOf(category).coerceAtLeast(0)
    return (if (english) listOf("Exam", "Test", "Oral", "Participation", "Homework", "Project", "Other") else listOf("Schularbeit", "Test", "Mündlich", "Mitarbeit", "Hausübung", "Projekt", "Sonstiges"))[i]
}
private fun parseGradeNumber(s: String) = s.trim().replace(',', '.').toDoubleOrNull()?.takeIf { it.isFinite() }
private fun formatGrade(n: Double, english: Boolean) = String.format(if (english) Locale.UK else Locale.GERMANY, "%.2f", n)
private fun gradeDate(raw: String, english: Boolean): String = runCatching {
    LocalDate.parse(raw.take(10)).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(if (english) Locale.UK else Locale.GERMANY))
}.getOrDefault(raw.take(10))

@Composable
private fun GradeBadge(grade: Double?, english: Boolean, size: Dp = 56.dp) {
    val color = grade?.let { gradeColor(it, sp.dark) } ?: sp.text3
    val shape = RoundedCornerShape(if (size >= 52.dp) 16.dp else 14.dp)
    Box(
        Modifier
            .size(size)
            .clip(shape)
            .background(color.copy(alpha = if (sp.dark) 0.18f else 0.13f))
            .border(1.2.dp, color.copy(alpha = 0.45f), shape),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            grade?.let { formatGrade(it, english) } ?: "–",
            color = color,
            fontWeight = FontWeight.Bold,
            fontSize = if (size >= 52.dp) 17.sp else 14.sp,
            maxLines = 1,
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun NativeGradeBookScreen(store: NativeGradeBookStore, english: Boolean, syncedRevision: Int, onChanged: () -> Unit = {}, lessons: List<Lesson> = emptyList(), promptsEnabled: Boolean = true) {
    val text = Copy(english)
    fun t(de: String, en: String) = text(de, en)
    var revision by remember(store) { mutableIntStateOf(0) }
    var tab by rememberSaveable { mutableIntStateOf(0) } // 0 Übersicht, 1 Einträge, 2 Statistik
    var editing by remember(store) { mutableStateOf<JSONObject?>(null) }
    var settings by remember(store) { mutableStateOf(false) }
    var detailSubject by remember(store) { mutableStateOf<String?>(null) }
    var category by remember(store) { mutableStateOf("test") }
    var failed by remember(store) { mutableStateOf(false) }
    var subjectSettings by remember(store) { mutableStateOf<String?>(null) }
    var csvError by remember(store) { mutableStateOf(false) }
    var later by remember(store) { mutableStateOf(emptySet<String>()) }
    val context = LocalContext.current
    val csvLauncher = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/csv")) { uri ->
        if (uri != null) csvError = runCatching {
            val csv = NativeGradeExtras.csv(store.entries(), { store.cutoffs(it) }, { categoryLabel(it, english) },
                (if (english) "Date;Subject;Category;Title;Estimate;Result;Status" else "Datum;Fach;Kategorie;Titel;Einschätzung;Ergebnis;Status").split(';'),
                if (english) "1 pending" else "1 offen", english)
            requireNotNull(context.contentResolver.openOutputStream(uri)).use { it.write(csv.toByteArray(Charsets.UTF_8)) }
        }.isFailure
    }
    val entries = remember(store, revision, syncedRevision) { store.entries().sortedByDescending { it.optString("date") } }
    val subjects = entries.map { it.optString("subject") }.filter { it.isNotBlank() }.distinct().sorted()
    val weights = remember(store, revision, syncedRevision) { store.weights() }
    val cutoffs = remember(store, revision, syncedRevision) { store.cutoffs() }
    val subjectNames = remember(lessons) { lessons.filter { it.subject.isNotBlank() && it.longName.isNotBlank() }.associate { it.subject.uppercase() to it.longName } }
    val averages = subjects.mapNotNull { NativeGradeMath.average(entries, it, store.weights(it), store.cutoffs(it)) }
    val gradedCount = entries.count { NativeGradeMath.number(it, "actualGrade") != null || NativeGradeMath.number(it, "actualPercent") != null }
    fun persist(change: () -> Unit): Boolean {
        try { change() } catch (_: Exception) { failed = true; return false }
        failed = false
        revision++
        onChanged()
        return true
    }

    val subtitle = if (averages.isEmpty()) t("$gradedCount Noten", "$gradedCount grades")
    else "${t("Gesamtschnitt", "Overall")} ${formatGrade(averages.average(), english)} · ${t("$gradedCount Noten", "$gradedCount grades")}"

    val prompt = remember(store, revision, syncedRevision, lessons, later, promptsEnabled) {
        if (!promptsEnabled) null else NativeGradeImport.pending(store.entries(), lessons, java.time.LocalDateTime.now()).firstOrNull { it.entry.optString("id") !in later }
    }

    @Composable
    fun entryCard(e: JSONObject, showSubject: Boolean) {
        fun display(gradeKey: String, percentKey: String) = listOfNotNull(
            NativeGradeMath.number(e, gradeKey)?.let { formatGrade(it, english) },
            NativeGradeMath.number(e, percentKey)?.let { "${formatGrade(it, english)} %" },
        ).joinToString(" · ")
        val actualNum = NativeGradeMath.number(e, "actualGrade")
            ?: NativeGradeMath.number(e, "actualPercent")?.let { NativeGradeMath.grade(it, store.cutoffs(e.optString("subject"))) }
        val actual = display("actualGrade", "actualPercent")
        val estimate = display("estimateGrade", "estimatePercent")
        SpCard(Modifier.fillMaxWidth()) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                GradeBadge(actualNum, english, 46.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(e.optString("title").ifBlank { categoryLabel(e.optString("category"), english) }, style = MaterialTheme.typography.titleMedium, color = sp.text1, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    val meta = listOfNotNull(
                        if (showSubject) e.optString("subject").takeIf { it.isNotBlank() } else null,
                        gradeDate(e.optString("date"), english),
                        categoryLabel(e.optString("category"), english),
                    ).joinToString(" · ")
                    Text(meta, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    if (actual.isNotEmpty() && actual.contains('%')) Text("${t("Ergebnis", "Result")} · $actual", style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    if (estimate.isNotEmpty()) Text("${t("Einschätzung", "Estimate")} · $estimate", style = MaterialTheme.typography.bodySmall, color = sp.text3)
                    if (e.optString("note").isNotBlank()) Text(e.optString("note"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                }
                IconButton(onClick = { editing = e }) { Icon(Ico.edit, t("Bearbeiten", "Edit"), tint = sp.text2) }
                IconButton(onClick = { persist { store.delete(e.optString("id")) } }) { Icon(Ico.delete, t("Löschen", "Delete"), tint = sp.cancelled) }
            }
        }
    }

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            ScreenHeader(t("Noten", "Grades"), subtitle) {
                if (entries.isNotEmpty()) IconButton(onClick = { csvLauncher.launch("units-noten.csv") }) { Icon(Ico.download, "CSV", tint = sp.text1) }
                IconButton(onClick = { settings = true }) { Icon(Ico.tune, t("Einstellungen", "Settings"), tint = sp.text1) }
            }
            UnderlineTabs(
                tabs = listOf(
                    t("Übersicht", "Overview"),
                    t("Einträge", "Entries"),
                    t("Statistik", "Statistics"),
                ),
                selectedIndex = tab,
                onSelect = { tab = it },
                scrollable = false,
            )
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 88.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (failed) Banner(t("Die Änderung konnte nicht gespeichert werden.", "The change could not be saved."), error = true)
                if (csvError) Banner(t("CSV konnte nicht gespeichert werden.", "Could not save CSV."), error = true)
                prompt?.let { p ->
                    GradePromptCard(p, english, store.cutoffs(p.entry.optString("subject")),
                        onAnswer = { grade, percent -> persist { store.upsert(NativeGradeImport.answer(p.entry, p.isResult, grade, percent)) } },
                        onNotYet = { persist { store.upsert(NativeGradeImport.notReturned(p.entry, LocalDate.now())) } },
                        onLater = { later = later + p.entry.optString("id") },
                        onSkip = { persist { store.upsert(NativeGradeImport.skip(p.entry)) } })
                }
                when (tab) {
                    0 -> {
                        if (subjects.isEmpty()) {
                            EmptyStateCard(
                                Ico.grades,
                                t("Noch keine Noten", "No grades yet"),
                                t("Füge deine erste Note hinzu, um deinen Schnitt und Verlauf zu sehen.", "Add your first grade to see your average and trend."),
                                action = { PrimaryButton(t("Note eintragen", "Add grade"), { editing = NativeGradeBookStore.newEntry() }, Modifier.widthIn(min = 180.dp), icon = Ico.add) },
                            )
                        } else {
                            subjects.forEach { s ->
                                val subjectEntries = entries.filter { it.optString("subject") == s }
                                val avg = NativeGradeMath.average(entries, s, store.weights(s), store.cutoffs(s))
                                val summary = NativeGradeStats.subject(entries, s, store.weights(s), store.cutoffs(s))
                                val catStats = NativeGradeStats.categories(subjectEntries) { store.cutoffs(it) }
                                val longName = subjectNames[s.uppercase()].orEmpty()
                                SpCard(Modifier.fillMaxWidth(), onClick = { detailSubject = s }) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                        GradeBadge(avg, english, 56.dp)
                                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                            Text(longName.ifBlank { s }, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = sp.text1, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                            val details = listOfNotNull(
                                                if (longName.isNotBlank()) s else null,
                                                if (summary.graded == 1) t("1 Note", "1 grade") else t("${summary.graded} Noten", "${summary.graded} grades"),
                                                summary.pending.takeIf { it > 0 }?.let { t("$it offen", "$it pending") },
                                            ).joinToString(" · ")
                                            Text(details, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        }
                                        if (summary.rounded != null) {
                                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                                Text("${summary.rounded}", fontSize = 24.sp, fontWeight = FontWeight.Bold, color = sp.text1)
                                                Text(t("Note", "Grade"), fontSize = 11.sp, color = sp.text3)
                                            }
                                        }
                                    }
                                    if (catStats.isNotEmpty()) {
                                        Spacer(Modifier.height(12.dp))
                                        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                            catStats.forEach { (cat, mean, _) ->
                                                val dot = gradeColor(mean, sp.dark)
                                                val roundedCat = NativeGradeStats.rounded(mean)
                                                Row(
                                                    Modifier
                                                        .clip(CircleShape)
                                                        .background(sp.nested)
                                                        .padding(horizontal = 10.dp, vertical = 5.dp),
                                                    verticalAlignment = Alignment.CenterVertically,
                                                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                                                ) {
                                                    Box(Modifier.size(8.dp).clip(CircleShape).background(dot))
                                                    Text(
                                                        "${categoryLabel(cat, english)} $roundedCat",
                                                        color = sp.text2,
                                                        fontSize = 12.sp,
                                                        fontWeight = FontWeight.Medium,
                                                        maxLines = 1,
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    1 -> {
                        if (entries.isEmpty()) {
                            EmptyStateCard(Ico.grades, t("Noch keine Einträge", "No entries yet"), action = { PrimaryButton(t("Note eintragen", "Add grade"), { editing = NativeGradeBookStore.newEntry() }, Modifier.widthIn(min = 180.dp), icon = Ico.add) })
                        } else {
                            entries.forEach { e -> entryCard(e, showSubject = true) }
                        }
                    }
                    else -> {
                        if (entries.isEmpty()) EmptyStateCard(Ico.trending, t("Noch keine Statistik", "No statistics yet"), t("Trage Noten und Einschätzungen ein, um Auswertungen zu sehen.", "Add grades and estimates to see statistics."))
                        else GradeStatsSection(entries, { store.cutoffs(it) }, english)
                    }
                }
            }
        }
        // Schwebender Aktionsbutton wie in der Flutter-App (klares Blau, kein Violett).
        if (tab != 2 && (subjects.isNotEmpty() || tab == 1 && entries.isNotEmpty())) {
            val fabShape = RoundedCornerShape(18.dp)
            Row(
                Modifier
                    .align(Alignment.BottomEnd)
                    .padding(end = 16.dp, bottom = 16.dp)
                    .shadow(6.dp, fabShape, ambientColor = sp.accent.copy(alpha = 0.25f), spotColor = sp.accent.copy(alpha = 0.30f))
                    .clip(fabShape)
                    .background(sp.accent)
                    .clickable { editing = NativeGradeBookStore.newEntry() }
                    .padding(horizontal = 18.dp, vertical = 14.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(Ico.add, null, Modifier.size(20.dp), tint = sp.onAccent)
                Text(t("Note eintragen", "Add grade"), color = sp.onAccent, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
            }
        }
    }

    detailSubject?.let { s ->
        val subjectEntries = entries.filter { it.optString("subject") == s }
        val avg = NativeGradeMath.average(entries, s, store.weights(s), store.cutoffs(s))
        val trend = NativeGradeExtras.trend(subjectEntries) { store.cutoffs(it) }
        val target = store.target(s)
        val (needed, percent) = NativeGradeMath.required(entries, s, store.weights(s), store.cutoffs(s), target, category)
        val longName = subjectNames[s.uppercase()].orEmpty()
        SpDialog(
            onDismissRequest = { detailSubject = null },
            title = {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    GradeBadge(avg, english, 46.dp)
                    Column(Modifier.weight(1f)) {
                        Text(longName.ifBlank { s }, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (longName.isNotBlank()) Text(s, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    }
                }
            },
            text = {
                Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    SoftButton(t("Schlüssel für $s", "Key for $s") + if (store.hasSubjectConfig(s)) " ✓" else "", { subjectSettings = s }, icon = Ico.tune)
                    Text(t("Notenverlauf", "Grade trend"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                    if (trend.size < 2) Text(t("Mindestens zwei Ergebnisse nötig.", "At least two results needed."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    else SpCard(Modifier.fillMaxWidth(), color = sp.nested) { GradeTrendChart(trend) { gradeDate(it.toString(), english) } }
                    Text(t("Einträge", "Entries"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                    subjectEntries.forEach { e -> entryCard(e, showSubject = false) }
                    HorizontalDivider(color = sp.border)
                    Text(t("Zielnotenrechner", "Target grade calculator"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                    Text(t("Nächste Kategorie", "Next category"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    ChoiceRow(gradeCategories, category, { categoryLabel(it, english) }, { category = it })
                    Text(t("Zielnote", "Target grade"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    ChoiceRow((1..5).map(Int::toString), target.toString(), { it }, { value -> persist { store.setTarget(s, value.toInt()) } })
                    SpCard(Modifier.fillMaxWidth(), color = sp.nested) {
                        when {
                            needed == null || percent == null -> Text(t("Mit einer weiteren Leistung nicht erreichbar.", "Not reachable with one more assessment."), color = sp.text1)
                            needed >= 5.0 -> Text(t("Ziel auch mit Note 5 erreichbar.", "Target reachable even with grade 5."), color = sp.success, fontWeight = FontWeight.SemiBold)
                            else -> Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text("${t("Höchstens diese Note", "Worst acceptable grade")}: ${formatGrade(floor(needed * 100) / 100, english)}", fontWeight = FontWeight.SemiBold, color = sp.text1)
                                Text("${t("Mindestprozent", "Minimum percentage")}: ${formatGrade(percent, english)} %", style = MaterialTheme.typography.bodySmall, color = sp.text2)
                            }
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { detailSubject = null }) { Text(t("Schließen", "Close"), color = sp.accent) } },
        )
    }

    editing?.let { entry -> GradeEntryEditor(entry, english, { editing = null }, { if (persist { store.upsert(it) }) editing = null }) }
    if (settings) GradeSettingsEditor(weights, cutoffs, english, t("Gewichtung und Notenschlüssel", "Weights and grade thresholds"), null, { settings = false }, { w, c -> if (persist { store.configure(w, c) }) settings = false })
    subjectSettings?.let { s ->
        GradeSettingsEditor(store.weights(s), store.cutoffs(s), english, "${t("Fach", "Subject")} $s",
            if (store.hasSubjectConfig(s)) ({ if (persist { store.resetSubject(s) }) subjectSettings = null }) else null,
            { subjectSettings = null }, { w, c -> if (persist { store.configureSubject(s, w, c) }) subjectSettings = null })
    }
}

@Composable
private fun ChoiceRow(options: List<String>, selected: String, label: (String) -> String, onSelect: (String) -> Unit) {
    Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        options.forEach { option -> Pill(label(option), selected == option, { onSelect(option) }) }
    }
}

@Composable
private fun GradeEntryEditor(entry: JSONObject, english: Boolean, dismiss: () -> Unit, save: (JSONObject) -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    var subject by remember(entry) { mutableStateOf(entry.optString("subject")) }; var title by remember(entry) { mutableStateOf(entry.optString("title")) }
    var date by remember(entry) { mutableStateOf(entry.optString("date").take(10)) }; var note by remember(entry) { mutableStateOf(entry.optString("note")) }
    var category by remember(entry) { mutableStateOf(entry.optString("category", "test")) }
    val keys = listOf("actualGrade", "actualPercent", "estimateGrade", "estimatePercent")
    var values by remember(entry) { mutableStateOf(keys.map { NativeGradeMath.number(entry, it)?.toString().orEmpty() }) }
    fun valid(value: String, percent: Boolean): Boolean = value.isBlank() || parseGradeNumber(value)?.let { it in (if (percent) 0.0..100.0 else 1.0..5.0) } == true
    val validDate = runCatching { LocalDate.parse(date) }.isSuccess
    val canSave = subject.isNotBlank() && validDate && values.any(String::isNotBlank) && values.withIndex().all { valid(it.value, it.index % 2 == 1) }
    SpDialog(onDismissRequest = dismiss, title = { Text(t("Leistung", "Assessment")) }, text = {
        Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SpField(subject, { subject = it }, t("Fach", "Subject"))
            SpField(title, { title = it }, t("Titel", "Title"))
            SpField(date, { date = it }, t("Datum (JJJJ-MM-TT)", "Date (YYYY-MM-DD)"))
            if (!validDate) Text(t("Ungültiges Datum", "Invalid date"), color = sp.cancelled, style = MaterialTheme.typography.bodySmall)
            Text(t("Kategorie", "Category"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
            ChoiceRow(gradeCategories, category, { categoryLabel(it, english) }, { category = it })
            values.forEachIndexed { index, value ->
                if (index == 0) Text(t("Ergebnis", "Result"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                if (index == 2) Text(t("Einschätzung", "Estimate"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                val percent = index % 2 == 1
                SpField(value, { next -> values = values.toMutableList().also { it[index] = next } },
                    if (percent) "0–100 %" else t("Note 1–5", "Grade 1–5"), keyboardType = KeyboardType.Decimal)
                if (!valid(value, percent)) Text(t("Wert außerhalb des Bereichs", "Value out of range"), color = sp.cancelled, style = MaterialTheme.typography.bodySmall)
            }
            SpField(note, { note = it }, t("Notiz", "Note"))
        }
    }, confirmButton = { TextButton(enabled = canSave, onClick = {
        val status = if (values.take(2).all(String::isBlank)) "awaitingResult" else "done"
        val copy = JSONObject(entry.toString()).put("subject", subject.trim().uppercase()).put("title", title.trim())
            .put("date", date).put("category", category).put("note", note.trim()).put("status", status)
        keys.zip(values).forEach { (key, value) ->
            copy.remove(key)
            parseGradeNumber(value)?.let { copy.put(key, it) }
        }
        save(copy)
    }) { Text(t("Speichern", "Save"), color = if (canSave) sp.accent else sp.text3) } }, dismissButton = { TextButton(onClick = dismiss) { Text(t("Abbrechen", "Cancel"), color = sp.text2) } })
}

@Composable
private fun GradeSettingsEditor(weights: List<Double>, cutoffs: List<Double>, english: Boolean, title: String, reset: (() -> Unit)?, dismiss: () -> Unit, save: (List<Double>, List<Double>) -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    var w by remember { mutableStateOf(weights.map(Double::toString)) }; var c by remember { mutableStateOf(cutoffs.map(Double::toString)) }
    val parsedW = w.map(::parseGradeNumber); val parsedC = c.map(::parseGradeNumber)
    val valid = parsedW.all { it != null && it in 0.0..100.0 } && parsedC.all { it != null && it in 0.0..100.0 } && parsedC.filterNotNull().zipWithNext().all { (a, b) -> a > b }
    SpDialog(onDismissRequest = dismiss, title = { Text(title) }, text = {
        Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(t("Gewichte pro Kategorie", "Category weights"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
            w.forEachIndexed { i, value -> SpField(value, { v -> w = w.toMutableList().also { it[i] = v } }, categoryLabel(gradeCategories[i], english), keyboardType = KeyboardType.Decimal) }
            Text(t("Mindestprozent für Noten 1–4 (absteigend)", "Minimum percent for grades 1–4 (descending)"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
            c.forEachIndexed { i, value -> SpField(value, { v -> c = c.toMutableList().also { it[i] = v } }, "${t("Note", "Grade")} ${i + 1} %", keyboardType = KeyboardType.Decimal) }
            if (!valid) Banner(t("Bitte gültige, absteigende Werte eingeben.", "Enter valid descending thresholds and non-negative weights."), error = true)
        }
    }, confirmButton = { TextButton(enabled = valid, onClick = { save(parsedW.filterNotNull(), parsedC.filterNotNull()) }) { Text(t("Speichern", "Save"), color = if (valid) sp.accent else sp.text3) } }, dismissButton = { Row { reset?.let { TextButton(onClick = it) { Text(t("Zurücksetzen", "Reset"), color = sp.cancelled) } }; TextButton(onClick = dismiss) { Text(t("Abbrechen", "Cancel"), color = sp.text2) } } })
}

/** Prüfungsfragen wie grade_prompt_sheet.dart: „Wie ist es gelaufen?“ nach der Prüfung, „Schon zurück?“ nach einer weiteren Stunde. */
@Composable
internal fun GradePromptCard(prompt: NativeGradeImport.Prompt, english: Boolean, cutoffs: List<Double>, onAnswer: (Double?, Double?) -> Unit, onNotYet: () -> Unit, onLater: () -> Unit, onSkip: () -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    val entry = prompt.entry
    val title = entry.optString("title").ifBlank { entry.optString("subject") }
    var grade by remember(entry.optString("id"), prompt.isResult) { mutableStateOf("") }
    var percent by remember(entry.optString("id"), prompt.isResult) { mutableStateOf("") }
    val g = parseGradeNumber(grade); val p = parseGradeNumber(percent)
    val valid = (grade.isBlank() || g != null && g in 1.0..5.0) && (percent.isBlank() || p != null && p in 0.0..100.0) && (g != null || p != null)
    SpCard(Modifier.fillMaxWidth(), color = sp.accent.copy(alpha = if (sp.dark) 0.14f else 0.08f), border = sp.accent.copy(alpha = 0.4f)) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(Ico.quiz, null, tint = sp.accent)
                Text(if (prompt.isResult) t("Schon zurück?", "Already back?") else t("Wie ist es gelaufen?", "How did it go?"), style = MaterialTheme.typography.titleMedium, color = sp.text1)
            }
            Text("${entry.optString("subject")} · $title · ${gradeDate(entry.optString("date"), english)}", style = MaterialTheme.typography.bodySmall, color = sp.text2)
            Text(if (prompt.isResult) t("Hast du „$title“ schon zurückbekommen? Wie war es wirklich?", "Did you get “$title” back? What was the real result?") else t("Wie schätzt du „$title“ ein?", "How do you rate “$title”?"), color = sp.text1)
            if (prompt.isResult) {
                val estimate = listOfNotNull(NativeGradeMath.number(entry, "estimateGrade")?.let { formatGrade(it, english) }, NativeGradeMath.number(entry, "estimatePercent")?.let { "${formatGrade(it, english)} %" }).joinToString(" · ")
                if (estimate.isNotEmpty()) Text(t("Deine Einschätzung: $estimate", "Your estimate: $estimate"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                SpField(grade, { grade = it }, t("Note 1–5", "Grade 1–5"), keyboardType = KeyboardType.Decimal, modifier = Modifier.weight(1f))
                SpField(percent, { percent = it }, "0–100 %", keyboardType = KeyboardType.Decimal, modifier = Modifier.weight(1f))
            }
            if (g == null && p != null && p in 0.0..100.0) Text(t("Entspricht Note ${formatGrade(NativeGradeMath.grade(p, cutoffs), english)}", "Equals grade ${formatGrade(NativeGradeMath.grade(p, cutoffs), english)}"), style = MaterialTheme.typography.bodySmall, color = sp.accent)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                PrimaryButton(t("Speichern", "Save"), { onAnswer(g, p) }, modifier = Modifier.heightIn(min = 44.dp), enabled = valid)
                if (prompt.isResult) SoftButton(t("Noch nicht", "Not yet"), onNotYet)
                TextButton(onClick = onLater) { Text(t("Später", "Later"), color = sp.text2) }
            }
            TextButton(onClick = onSkip) { Text(t("Nicht bewerten", "Don't track"), color = sp.text2) }
        }
    }
}

/** Prüfungsfragen als Dialog beim Start (wie showGradePromptSheet in Flutter): Frage für Frage, bis keine mehr offen ist. */
@Composable
internal fun NativeGradePromptDialog(store: NativeGradeBookStore, lessons: List<Lesson>, english: Boolean, onChanged: () -> Unit, onDismiss: () -> Unit) {
    var revision by remember(store) { mutableIntStateOf(0) }
    var later by remember(store) { mutableStateOf(emptySet<String>()) }
    var failed by remember(store) { mutableStateOf(false) }
    val prompt = remember(store, revision, later) {
        NativeGradeImport.pending(store.entries(), lessons, java.time.LocalDateTime.now()).firstOrNull { it.entry.optString("id") !in later }
    }
    if (prompt == null) { LaunchedEffect(Unit) { onDismiss() }; return }
    fun persist(change: () -> Unit) {
        try { change(); failed = false; revision++; onChanged() } catch (_: Exception) { failed = true }
    }
    androidx.compose.ui.window.Dialog(onDismissRequest = onDismiss) {
        Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            GradePromptCard(prompt, english, store.cutoffs(prompt.entry.optString("subject")),
                onAnswer = { grade, percent -> persist { store.upsert(NativeGradeImport.answer(prompt.entry, prompt.isResult, grade, percent)) } },
                onNotYet = { persist { store.upsert(NativeGradeImport.notReturned(prompt.entry, LocalDate.now())) } },
                onLater = { later = later + prompt.entry.optString("id") },
                onSkip = { persist { store.upsert(NativeGradeImport.skip(prompt.entry)) } })
            if (failed) Banner(if (english) "The change could not be saved." else "Die Änderung konnte nicht gespeichert werden.", error = true)
        }
    }
}

/** Treffsicherheit, Abweichung, Fachgenauigkeit, letzte Vergleiche und Kategorie-Schnitte wie der Statistik-Tab in Flutter. */
@Composable
private fun GradeStatsSection(entries: List<JSONObject>, cutoffs: (String) -> List<Double>, english: Boolean) {
    fun t(de: String, en: String) = if (english) en else de
    val stats = remember(entries) { NativeGradeStats.selfAssessment(entries, cutoffs) }
    val categories = remember(entries) { NativeGradeStats.categories(entries, cutoffs) }
    fun one(v: Double) = String.format(if (english) Locale.UK else Locale.GERMANY, "%.1f", v)
    if (stats.isEmpty) {
        EmptyStateCard(Ico.trending, t("Noch keine Statistik", "No statistics yet"), t("Sobald du Prüfungen eingeschätzt und das Ergebnis erhalten hast, siehst du hier, wie gut du dich einschätzt.", "Once you have rated exams and received the result, you will see how well you estimate yourself."))
    } else {
        val n = stats.pairs.size
        SpCard(Modifier.fillMaxWidth()) {
            Text(t("Treffsicherheit", "Accuracy"), style = MaterialTheme.typography.titleMedium, color = sp.text1)
            Spacer(Modifier.height(6.dp))
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                StatusPill("${stats.accuracy.roundToInt()} %", sp.accent)
                StatusPill(t("Treffer (±0,5): ${(stats.hitRate * 100).roundToInt()} %", "Hits (±0.5): ${(stats.hitRate * 100).roundToInt()} %"), Brand.teal)
                StatusPill("Ø ${one(abs(stats.meanError))}", sp.text2)
            }
            Spacer(Modifier.height(8.dp))
            Text(t(if (n == 1) "Aus 1 Prüfung" else "Aus $n Prüfungen", if (n == 1) "From 1 exam" else "From $n exams"), style = MaterialTheme.typography.bodySmall, color = sp.text3)
            Text(when {
                abs(stats.meanError) < 0.05 -> t("Deine Einschätzungen sind im Schnitt genau richtig.", "Your estimates are right on average.")
                stats.meanError > 0 -> t("Du schätzt dich im Schnitt um ${one(stats.meanError)} Noten zu schlecht ein.", "On average you rate yourself ${one(stats.meanError)} grades too low.")
                else -> t("Du schätzt dich im Schnitt um ${one(-stats.meanError)} Noten zu gut ein.", "On average you rate yourself ${one(-stats.meanError)} grades too high.")
            }, style = MaterialTheme.typography.bodySmall, color = sp.text2)
        }
        SpCard(Modifier.fillMaxWidth()) {
            Text(t("Wie weit lagst du daneben?", "How far off were you?"), style = MaterialTheme.typography.titleMedium, color = sp.text1)
            Text(t("Einschätzung minus Ergebnis (← zu optimistisch, zu pessimistisch →)", "Estimate minus result (← too optimistic, too pessimistic →)"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
            Spacer(Modifier.height(10.dp))
            val buckets = stats.buckets(); val max = buckets.max().coerceAtLeast(1)
            BucketChart(buckets, max)
        }
        if (stats.pairs.size >= 2) SpCard(Modifier.fillMaxWidth()) {
            Text(t("Einschätzung gegen Ergebnis", "Estimate versus result"), style = MaterialTheme.typography.titleMedium, color = sp.text1)
            Text(t("Auf der Diagonale genau richtig; darunter zu optimistisch.", "Exact on the diagonal; below means too optimistic."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
            Spacer(Modifier.height(10.dp))
            ScatterChart(NativeGradeStats.scatter(stats.pairs), t("Einschätzung", "Estimate"), t("Ergebnis", "Result"))
        }
        SpCard(Modifier.fillMaxWidth()) {
            Text(t("Genauigkeit pro Fach", "Accuracy per subject"), style = MaterialTheme.typography.titleMedium, color = sp.text1)
            Spacer(Modifier.height(8.dp))
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                stats.perSubject.entries.sortedBy { it.value }.forEach { (subject, error) -> StatBar(subject, (1 - error / 2).toFloat().coerceIn(0.04f, 1f), t("Ø ${one(error)} daneben", "avg ${one(error)} off")) }
            }
        }
        SpCard(Modifier.fillMaxWidth()) {
            Text(t("Letzte Vergleiche", "Recent comparisons"), style = MaterialTheme.typography.titleMedium, color = sp.text1)
            Spacer(Modifier.height(6.dp))
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                stats.pairs.takeLast(8).reversed().forEach { p ->
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text("${p.entry.optString("subject")} · ${p.entry.optString("title").ifBlank { categoryLabel(p.entry.optString("category"), english) }}", Modifier.weight(1f), color = sp.text1, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text("${one(p.estimate)} → ${one(p.actual)}", color = sp.accent, fontWeight = FontWeight.SemiBold)
                    }
                }
            }
        }
    }
    if (categories.size >= 2) SpCard(Modifier.fillMaxWidth()) {
        Text(t("Schnitt je Kategorie", "Average per category"), style = MaterialTheme.typography.titleMedium, color = sp.text1)
        Spacer(Modifier.height(8.dp))
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            categories.forEach { (category, mean, count) -> StatBar(categoryLabel(category, english), (1 - (mean - 1) / 4).toFloat().coerceIn(0.04f, 1f), "${one(mean)} ($count)") }
        }
    }
}

@Composable
private fun StatBar(label: String, share: Float, value: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(label, Modifier.width(96.dp), maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodySmall, color = sp.text1)
        LinearProgressIndicator(progress = { share }, Modifier.weight(1f).height(8.dp).clip(CircleShape), color = sp.accent, trackColor = sp.nested, strokeCap = StrokeCap.Round, gapSize = 0.dp, drawStopIndicator = {})
        Text(value, Modifier.widthIn(min = 56.dp), style = MaterialTheme.typography.bodySmall, color = sp.text2, textAlign = TextAlign.End)
    }
}

/** Abweichung als Balkendiagramm, −3 bis +3; die Mitte (0) in Türkis, die Seiten in Akzentfarbe. */
@Composable
private fun BucketChart(buckets: List<Int>, max: Int) {
    val accent = sp.accent; val teal = Brand.teal
    Column {
        Canvas(Modifier.fillMaxWidth().height(110.dp)) {
            val slot = size.width / buckets.size
            buckets.forEachIndexed { i, count ->
                val h = size.height * count / max
                if (h > 0f) drawRoundRect(
                    if (i == 3) teal else accent,
                    Offset(i * slot + slot * 0.16f, size.height - h),
                    Size(slot * 0.68f, h),
                    CornerRadius(6.dp.toPx(), 6.dp.toPx()),
                )
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 4.dp)) {
            buckets.forEachIndexed { i, count -> Text("${(i - 3).let { if (it > 0) "+$it" else "$it" }} ($count)", Modifier.weight(1f), style = MaterialTheme.typography.labelSmall, color = sp.text3, textAlign = TextAlign.Center) }
        }
    }
}

/** Streudiagramm Einschätzung (x) gegen Ergebnis (y), Note 1 links und oben, mit Diagonale. */
@Composable
private fun ScatterChart(points: List<Pair<Float, Float>>, xLabel: String, yLabel: String) {
    val accent = sp.accent; val grid = sp.border
    Column {
        Canvas(Modifier.fillMaxWidth().height(200.dp)) {
            (0..4).forEach { i ->
                val f = i / 4f
                drawLine(grid, Offset(0f, f * size.height), Offset(size.width, f * size.height))
                drawLine(grid, Offset(f * size.width, 0f), Offset(f * size.width, size.height))
            }
            drawLine(Brand.teal, Offset(0f, 0f), Offset(size.width, size.height), strokeWidth = 3f)
            points.forEach { (x, y) -> drawCircle(accent.copy(alpha = 0.8f), 9f, Offset(x * size.width, y * size.height)) }
        }
        Text("$xLabel →   ↓ $yLabel  (1 … 5)", Modifier.padding(top = 4.dp), style = MaterialTheme.typography.labelSmall, color = sp.text3)
    }
}
