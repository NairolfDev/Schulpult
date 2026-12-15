package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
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
internal fun NativeGradeBookScreen(store: NativeGradeBookStore, english: Boolean, syncedRevision: Int, onChanged: () -> Unit = {}, lessons: List<Lesson> = emptyList(), promptsEnabled: Boolean = true) {
    fun t(de: String, en: String) = if (english) en else de
    var revision by remember(store) { mutableIntStateOf(0) }
    var editing by remember(store) { mutableStateOf<JSONObject?>(null) }
    var settings by remember(store) { mutableStateOf(false) }
    var selected by remember(store) { mutableStateOf("") }
    var category by remember(store) { mutableStateOf("test") }
    var failed by remember(store) { mutableStateOf(false) }
    var subjectSettings by remember(store) { mutableStateOf(false) }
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
    val subject = selected.takeIf { it in subjects } ?: subjects.firstOrNull().orEmpty()
    val weights = remember(store, revision, syncedRevision) { store.weights() }
    val cutoffs = remember(store, revision, syncedRevision) { store.cutoffs() }
    fun persist(change: () -> Unit): Boolean {
        try { change() } catch (_: Exception) { failed = true; return false }
        failed = false
        revision++
        onChanged()
        return true
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(t("Notenbuch", "Grade book"), style = MaterialTheme.typography.headlineSmall)
        if (failed) Text(t("Die Änderung konnte nicht gespeichert werden.", "The change could not be saved."), color = MaterialTheme.colorScheme.error)
        val prompt = remember(store, revision, syncedRevision, lessons, later, promptsEnabled) {
            if (!promptsEnabled) null else NativeGradeImport.pending(store.entries(), lessons, java.time.LocalDateTime.now()).firstOrNull { it.entry.optString("id") !in later }
        }
        prompt?.let { p ->
            GradePromptCard(p, english, store.cutoffs(p.entry.optString("subject")),
                onAnswer = { grade, percent -> persist { store.upsert(NativeGradeImport.answer(p.entry, p.isResult, grade, percent)) } },
                onNotYet = { persist { store.upsert(NativeGradeImport.notReturned(p.entry, LocalDate.now())) } },
                onLater = { later = later + p.entry.optString("id") },
                onSkip = { persist { store.upsert(NativeGradeImport.skip(p.entry)) } })
        }
        Row { Button(onClick = { editing = NativeGradeBookStore.newEntry() }) { Text(t("Note hinzufügen", "Add grade")) }; TextButton(onClick = { settings = true }) { Text(t("Einstellungen", "Settings")) }
            if (entries.isNotEmpty()) TextButton(onClick = { csvLauncher.launch("units-noten.csv") }) { Text(t("CSV", "CSV")) } }
        if (csvError) Text(t("CSV konnte nicht gespeichert werden.", "Could not save CSV."), color = MaterialTheme.colorScheme.error)
        if (entries.isEmpty()) Text(t("Noch keine Noten.", "No grades yet."))
        val averages = subjects.mapNotNull { NativeGradeMath.average(entries, it, store.weights(it), store.cutoffs(it)) }
        if (averages.isNotEmpty()) Text("${t("Gesamtschnitt", "Overall average")} · ${formatGrade(averages.average(), english)}")
        subjects.forEach { s ->
            val avg = NativeGradeMath.average(entries, s, store.weights(s), store.cutoffs(s))
            val summary = NativeGradeStats.subject(entries, s, store.weights(s), store.cutoffs(s))
            Text("$s: ${avg?.let { formatGrade(it, english) } ?: "–"}", style = MaterialTheme.typography.titleMedium)
            Text(listOfNotNull(t("${summary.graded} Noten", "${summary.graded} grades"), summary.pending.takeIf { it > 0 }?.let { t("$it offen", "$it pending") },
                summary.rounded?.let { t("Fachnote $it", "Subject grade $it") }).joinToString(" · "), style = MaterialTheme.typography.bodySmall)
            entries.filter { it.optString("subject") == s }.forEach { e ->
                fun display(gradeKey: String, percentKey: String) = listOfNotNull(
                    NativeGradeMath.number(e, gradeKey)?.let { formatGrade(it, english) },
                    NativeGradeMath.number(e, percentKey)?.let { "${formatGrade(it, english)} %" },
                ).joinToString(" · ")
                val actual = display("actualGrade", "actualPercent").ifBlank { "–" }
                val estimate = display("estimateGrade", "estimatePercent")
                ElevatedCard(Modifier.fillMaxWidth()) { Column(Modifier.padding(12.dp)) {
                    Text(e.optString("title").ifBlank { categoryLabel(e.optString("category"), english) }, style = MaterialTheme.typography.titleSmall)
                    Text("${gradeDate(e.optString("date"), english)} · ${categoryLabel(e.optString("category"), english)} · $actual")
                    if (estimate.isNotEmpty()) Text("${t("Einschätzung", "Estimate")} · $estimate")
                    if (e.optString("note").isNotBlank()) Text(e.optString("note"))
                    Row { TextButton(onClick = { editing = e }) { Text(t("Bearbeiten", "Edit")) }; TextButton(onClick = { persist { store.delete(e.optString("id")) } }) { Text(t("Löschen", "Delete")) } }
                } }
            }
        }
        if (entries.isNotEmpty()) GradeStatsSection(entries, { store.cutoffs(it) }, english)
        if (subject.isNotEmpty()) {
            HorizontalDivider()
            Text(t("Zielnotenrechner", "Target grade calculator"), style = MaterialTheme.typography.titleLarge)
            Text(t("Fach", "Subject")); ChoiceRow(subjects, subject, { it }, { selected = it })
            val trend = NativeGradeExtras.trend(entries.filter { it.optString("subject") == subject }) { store.cutoffs(it) }
            Text(t("Notenverlauf", "Grade trend"), style = MaterialTheme.typography.titleMedium)
            if (trend.size < 2) Text(t("Mindestens zwei Ergebnisse nötig.", "At least two results needed."))
            else GradeTrendChart(trend) { gradeDate(it.toString(), english) }
            TextButton(onClick = { subjectSettings = true }) { Text(t("Schlüssel für $subject", "Key for $subject") + if (store.hasSubjectConfig(subject)) " ✓" else "") }
            Text(t("Nächste Kategorie", "Next category")); ChoiceRow(gradeCategories, category, { categoryLabel(it, english) }, { category = it })
            val target = store.target(subject)
            Text(t("Zielnote", "Target grade")); ChoiceRow((1..5).map(Int::toString), target.toString(), { it }, { value -> persist { store.setTarget(subject, value.toInt()) } })
            val (needed, percent) = NativeGradeMath.required(entries, subject, store.weights(subject), store.cutoffs(subject), target, category)
            if (needed == null || percent == null) Text(t("Mit einer weiteren Leistung nicht erreichbar.", "Not reachable with one more assessment."))
            else if (needed >= 5.0) Text(t("Ziel auch mit Note 5 erreichbar.", "Target reachable even with grade 5."))
            else {
                Text("${t("Höchstens diese Note", "Worst acceptable grade")} · ${formatGrade(floor(needed * 100) / 100, english)}")
                Text("${t("Mindestprozent für eine ganze Note", "Minimum percentage for a whole grade")} · ${formatGrade(percent, english)} %")
            }
        }
    }
    editing?.let { entry -> GradeEntryEditor(entry, english, { editing = null }, { if (persist { store.upsert(it) }) editing = null }) }
    if (settings) GradeSettingsEditor(weights, cutoffs, english, t("Gewichtung und Notenschlüssel", "Weights and grade thresholds"), null, { settings = false }, { w, c -> if (persist { store.configure(w, c) }) settings = false })
    if (subjectSettings && subject.isNotEmpty()) GradeSettingsEditor(store.weights(subject), store.cutoffs(subject), english, "${t("Fach", "Subject")} $subject",
        if (store.hasSubjectConfig(subject)) ({ if (persist { store.resetSubject(subject) }) subjectSettings = false }) else null,
        { subjectSettings = false }, { w, c -> if (persist { store.configureSubject(subject, w, c) }) subjectSettings = false })
}

@Composable
private fun ChoiceRow(options: List<String>, selected: String, label: (String) -> String, onSelect: (String) -> Unit) {
    Column { options.chunked(3).forEach { row -> Row { row.forEach { option -> FilterChip(selected = selected == option, onClick = { onSelect(option) }, label = { Text(label(option)) }, modifier = Modifier.padding(end = 4.dp)) } } } }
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
    AlertDialog(onDismissRequest = dismiss, title = { Text(t("Leistung", "Assessment")) }, text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        OutlinedTextField(subject, { subject = it }, label = { Text(t("Fach", "Subject")) }, singleLine = true)
        OutlinedTextField(title, { title = it }, label = { Text(t("Titel", "Title")) }, singleLine = true)
        OutlinedTextField(date, { date = it }, label = { Text(t("Datum (JJJJ-MM-TT)", "Date (YYYY-MM-DD)")) }, isError = !validDate, singleLine = true)
        Text(t("Kategorie", "Category")); ChoiceRow(gradeCategories, category, { categoryLabel(it, english) }, { category = it })
        values.forEachIndexed { index, value ->
            if (index == 0) Text(t("Ergebnis", "Result"))
            if (index == 2) Text(t("Einschätzung", "Estimate"))
            val percent = index % 2 == 1
            OutlinedTextField(value, { next -> values = values.toMutableList().also { it[index] = next } },
                label = { Text(if (percent) "0–100 %" else t("Note 1–5", "Grade 1–5")) },
                isError = !valid(value, percent), singleLine = true)
        }
        OutlinedTextField(note, { note = it }, label = { Text(t("Notiz", "Note")) })
    } }, confirmButton = { TextButton(enabled = subject.isNotBlank() && validDate && values.any(String::isNotBlank)
        && values.withIndex().all { valid(it.value, it.index % 2 == 1) }, onClick = {
        val status = if (values.take(2).all(String::isBlank)) "awaitingResult" else "done"
        val copy = JSONObject(entry.toString()).put("subject", subject.trim().uppercase()).put("title", title.trim())
            .put("date", date).put("category", category).put("note", note.trim()).put("status", status)
        keys.zip(values).forEach { (key, value) ->
            copy.remove(key)
            parseGradeNumber(value)?.let { copy.put(key, it) }
        }
        save(copy)
    }) { Text(t("Speichern", "Save")) } }, dismissButton = { TextButton(onClick = dismiss) { Text(t("Abbrechen", "Cancel")) } })
}

@Composable
private fun GradeSettingsEditor(weights: List<Double>, cutoffs: List<Double>, english: Boolean, title: String, reset: (() -> Unit)?, dismiss: () -> Unit, save: (List<Double>, List<Double>) -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    var w by remember { mutableStateOf(weights.map(Double::toString)) }; var c by remember { mutableStateOf(cutoffs.map(Double::toString)) }
    val parsedW = w.map(::parseGradeNumber); val parsedC = c.map(::parseGradeNumber)
    val valid = parsedW.all { it != null && it in 0.0..100.0 } && parsedC.all { it != null && it in 0.0..100.0 } && parsedC.filterNotNull().zipWithNext().all { (a, b) -> a > b }
    AlertDialog(onDismissRequest = dismiss, title = { Text(title) }, text = { Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(t("Gewichte pro Kategorie", "Category weights"))
        w.forEachIndexed { i, value -> OutlinedTextField(value, { v -> w = w.toMutableList().also { it[i] = v } }, label = { Text(categoryLabel(gradeCategories[i], english)) }, singleLine = true) }
        Text(t("Mindestprozent für Noten 1–4 (absteigend)", "Minimum percent for grades 1–4 (descending)"))
        c.forEachIndexed { i, value -> OutlinedTextField(value, { v -> c = c.toMutableList().also { it[i] = v } }, label = { Text("${t("Note", "Grade")} ${i + 1} %") }, singleLine = true) }
        if (!valid) Text(t("Bitte gültige, absteigende Werte eingeben.", "Enter valid descending thresholds and non-negative weights."), color = MaterialTheme.colorScheme.error)
    } }, confirmButton = { TextButton(enabled = valid, onClick = { save(parsedW.filterNotNull(), parsedC.filterNotNull()) }) { Text(t("Speichern", "Save")) } }, dismissButton = { Row { reset?.let { TextButton(onClick = it) { Text(t("Zurücksetzen", "Reset")) } }; TextButton(onClick = dismiss) { Text(t("Abbrechen", "Cancel")) } } })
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
    ElevatedCard(Modifier.fillMaxWidth()) { Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(if (prompt.isResult) t("Schon zurück?", "Already back?") else t("Wie ist es gelaufen?", "How did it go?"), style = MaterialTheme.typography.titleMedium)
        Text("${entry.optString("subject")} · $title · ${gradeDate(entry.optString("date"), english)}")
        Text(if (prompt.isResult) t("Hast du „$title“ schon zurückbekommen? Wie war es wirklich?", "Did you get “$title” back? What was the real result?") else t("Wie schätzt du „$title“ ein?", "How do you rate “$title”?"))
        if (prompt.isResult) {
            val estimate = listOfNotNull(NativeGradeMath.number(entry, "estimateGrade")?.let { formatGrade(it, english) }, NativeGradeMath.number(entry, "estimatePercent")?.let { "${formatGrade(it, english)} %" }).joinToString(" · ")
            if (estimate.isNotEmpty()) Text(t("Deine Einschätzung: $estimate", "Your estimate: $estimate"), style = MaterialTheme.typography.bodySmall)
        }
        OutlinedTextField(grade, { grade = it }, label = { Text(t("Note 1–5", "Grade 1–5")) }, isError = grade.isNotBlank() && g?.let { it in 1.0..5.0 } != true, singleLine = true)
        OutlinedTextField(percent, { percent = it }, label = { Text("0–100 %") }, isError = percent.isNotBlank() && p?.let { it in 0.0..100.0 } != true, singleLine = true)
        if (g == null && p != null && p in 0.0..100.0) Text(t("Entspricht Note ${formatGrade(NativeGradeMath.grade(p, cutoffs), english)}", "Equals grade ${formatGrade(NativeGradeMath.grade(p, cutoffs), english)}"), style = MaterialTheme.typography.bodySmall)
        Row { Button(enabled = valid, onClick = { onAnswer(g, p) }) { Text(t("Speichern", "Save")) }
            if (prompt.isResult) TextButton(onClick = onNotYet) { Text(t("Noch nicht", "Not yet")) }
            TextButton(onClick = onLater) { Text(t("Später", "Later")) } }
        TextButton(onClick = onSkip) { Text(t("Nicht bewerten", "Don't track")) }
    } }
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
        Column(Modifier.verticalScroll(rememberScrollState())) {
            GradePromptCard(prompt, english, store.cutoffs(prompt.entry.optString("subject")),
                onAnswer = { grade, percent -> persist { store.upsert(NativeGradeImport.answer(prompt.entry, prompt.isResult, grade, percent)) } },
                onNotYet = { persist { store.upsert(NativeGradeImport.notReturned(prompt.entry, LocalDate.now())) } },
                onLater = { later = later + prompt.entry.optString("id") },
                onSkip = { persist { store.upsert(NativeGradeImport.skip(prompt.entry)) } })
            if (failed) Text(if (english) "The change could not be saved." else "Die Änderung konnte nicht gespeichert werden.", color = MaterialTheme.colorScheme.error)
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
    HorizontalDivider()
    Text(t("Statistik", "Statistics"), style = MaterialTheme.typography.titleLarge)
    if (stats.isEmpty) {
        Text(t("Noch keine Statistik", "No statistics yet"), style = MaterialTheme.typography.titleSmall)
        Text(t("Sobald du Prüfungen eingeschätzt und das Ergebnis erhalten hast, siehst du hier, wie gut du dich einschätzt.", "Once you have rated exams and received the result, you will see how well you estimate yourself."), style = MaterialTheme.typography.bodySmall)
    } else {
        val n = stats.pairs.size
        Text("${t("Treffsicherheit", "Accuracy")} · ${stats.accuracy.roundToInt()} % (${t(if (n == 1) "aus 1 Prüfung" else "aus $n Prüfungen", if (n == 1) "from 1 exam" else "from $n exams")})", style = MaterialTheme.typography.titleSmall)
        Text("${t("Treffer (± 0,5)", "Hits (± 0.5)")} · ${(stats.hitRate * 100).roundToInt()} %")
        Text("${t("Ø Abweichung", "Mean error")} · ${one(abs(stats.meanError))}")
        Text(when {
            abs(stats.meanError) < 0.05 -> t("Deine Einschätzungen sind im Schnitt genau richtig.", "Your estimates are right on average.")
            stats.meanError > 0 -> t("Du schätzt dich im Schnitt um ${one(stats.meanError)} Noten zu schlecht ein.", "On average you rate yourself ${one(stats.meanError)} grades too low.")
            else -> t("Du schätzt dich im Schnitt um ${one(-stats.meanError)} Noten zu gut ein.", "On average you rate yourself ${one(-stats.meanError)} grades too high.")
        }, style = MaterialTheme.typography.bodySmall)
        Text(t("Wie weit lagst du daneben?", "How far off were you?"), style = MaterialTheme.typography.titleSmall)
        Text(t("Einschätzung minus Ergebnis, in Noten (← zu optimistisch, zu pessimistisch →)", "Estimate minus result, in grades (← too optimistic, too pessimistic →)"), style = MaterialTheme.typography.bodySmall)
        val buckets = stats.buckets(); val max = buckets.max().coerceAtLeast(1)
        BucketChart(buckets, max)
        if (stats.pairs.size >= 2) {
            Text(t("Einschätzung gegen Ergebnis", "Estimate versus result"), style = MaterialTheme.typography.titleSmall)
            Text(t("Auf der Diagonale lagst du genau richtig. Rechts neben der Diagonale (unten) warst du zu optimistisch.", "On the diagonal you were exactly right. Below it you were too optimistic."), style = MaterialTheme.typography.bodySmall)
            ScatterChart(NativeGradeStats.scatter(stats.pairs), t("Einschätzung", "Estimate"), t("Ergebnis", "Result"))
        }
        Text(t("Genauigkeit pro Fach", "Accuracy per subject"), style = MaterialTheme.typography.titleSmall)
        stats.perSubject.entries.sortedBy { it.value }.forEach { (subject, error) -> StatBar(subject, (1 - error / 2).toFloat().coerceIn(0.04f, 1f), t("Ø ${one(error)} daneben", "avg ${one(error)} off")) }
        Text(t("Letzte Vergleiche", "Recent comparisons"), style = MaterialTheme.typography.titleSmall)
        stats.pairs.takeLast(8).reversed().forEach { p ->
            Text("${p.entry.optString("subject")} · ${p.entry.optString("title").ifBlank { categoryLabel(p.entry.optString("category"), english) }}: ${one(p.estimate)} → ${one(p.actual)}")
        }
    }
    if (categories.size >= 2) {
        Text(t("Schnitt je Kategorie", "Average per category"), style = MaterialTheme.typography.titleSmall)
        categories.forEach { (category, mean, count) -> StatBar(categoryLabel(category, english), (1 - (mean - 1) / 4).toFloat().coerceIn(0.04f, 1f), "${one(mean)} ($count)") }
    }
}

@Composable
private fun StatBar(label: String, share: Float, value: String) {
    Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(label, Modifier.width(96.dp), maxLines = 1, style = MaterialTheme.typography.bodySmall)
        LinearProgressIndicator(progress = { share }, Modifier.weight(1f).height(8.dp), color = androidx.compose.ui.graphics.Color(0xFF2563EB))
        Text(value, Modifier.widthIn(min = 56.dp), style = MaterialTheme.typography.bodySmall)
    }
}

/** Abweichung als Balkendiagramm, −3 bis +3; die Mitte (0) in Türkis, die Seiten in Blau. */
@Composable
private fun BucketChart(buckets: List<Int>, max: Int) {
    val blue = androidx.compose.ui.graphics.Color(0xFF2563EB); val teal = androidx.compose.ui.graphics.Color(0xFF0D9488)
    Column {
        androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(110.dp)) {
            val slot = size.width / buckets.size
            buckets.forEachIndexed { i, count ->
                val h = size.height * count / max
                drawRect(if (i == 3) teal else blue, androidx.compose.ui.geometry.Offset(i * slot + slot * 0.15f, size.height - h), androidx.compose.ui.geometry.Size(slot * 0.7f, h))
            }
        }
        Row(Modifier.fillMaxWidth()) {
            buckets.forEachIndexed { i, count -> Text("${(i - 3).let { if (it > 0) "+$it" else "$it" }} ($count)", Modifier.weight(1f), style = MaterialTheme.typography.labelSmall, textAlign = androidx.compose.ui.text.style.TextAlign.Center) }
        }
    }
}

/** Streudiagramm Einschätzung (x) gegen Ergebnis (y), Note 1 links und oben, mit Diagonale. */
@Composable
private fun ScatterChart(points: List<kotlin.Pair<Float, Float>>, xLabel: String, yLabel: String) {
    val blue = androidx.compose.ui.graphics.Color(0xFF2563EB); val grid = MaterialTheme.colorScheme.outlineVariant
    Column {
        androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(220.dp)) {
            (0..4).forEach { i ->
                val f = i / 4f
                drawLine(grid, androidx.compose.ui.geometry.Offset(0f, f * size.height), androidx.compose.ui.geometry.Offset(size.width, f * size.height))
                drawLine(grid, androidx.compose.ui.geometry.Offset(f * size.width, 0f), androidx.compose.ui.geometry.Offset(f * size.width, size.height))
            }
            drawLine(androidx.compose.ui.graphics.Color(0xFF0D9488), androidx.compose.ui.geometry.Offset(0f, 0f), androidx.compose.ui.geometry.Offset(size.width, size.height), strokeWidth = 3f)
            points.forEach { (x, y) -> drawCircle(blue.copy(alpha = 0.75f), 9f, androidx.compose.ui.geometry.Offset(x * size.width, y * size.height)) }
        }
        Text("$xLabel →   ↓ $yLabel  (1 … 5)", style = MaterialTheme.typography.labelSmall)
    }
}
