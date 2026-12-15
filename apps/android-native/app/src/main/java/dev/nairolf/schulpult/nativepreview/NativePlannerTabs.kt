package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

private fun clock(value: Int) = "%02d:%02d".format(value / 100, value % 100)
private fun shortDate(date: LocalDate?) = date?.format(DateTimeFormatter.ofPattern("dd.MM.yyyy")).orEmpty()

internal fun countdown(days: Long, english: Boolean) = when {
    days <= 0 -> if (english) "Today" else "Heute"
    days == 1L -> if (english) "Tomorrow" else "Morgen"
    else -> if (english) "In $days days" else "In $days Tagen"
}

/** Prüfungen mit Countdown und Lernplan (Aufgaben mit examId, wie PlannerStore.hasStudyPlan in Flutter). */
@Composable
internal fun PlannerExamsTab(store: NativePlannerStore, exams: List<NativeStudyPlan.Exam>, english: Boolean, revision: Int, book: NativeGradeBookStore? = null, lessons: List<Lesson> = emptyList(), subjectNames: Map<String, String> = emptyMap(), onChanged: () -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    var local by remember(store) { mutableIntStateOf(0) }
    var notice by remember { mutableStateOf("") }
    val today = LocalDate.now()
    val (upcoming, past) = remember(exams) { NativeStudyPlan.split(exams, today) }
    val tasks = remember(store, local, revision) { store.tasks() }
    val context = androidx.compose.ui.platform.LocalContext.current
    var rating by remember { mutableStateOf<Long?>(null) }
    val prompts = remember(book, local, revision, exams) { book?.let { NativeGradeImport.pending(it.entries(), lessons, LocalDateTime.now()) }.orEmpty() }
    val results = remember(book, local, revision, exams) { book?.let { b -> b.entries().filter { it.has("examId") }.associate { it.optLong("examId") to NativeGradeMath.number(it, "actualGrade") } }.orEmpty() }
    fun share(exam: NativeStudyPlan.Exam) {
        val text = NativeStudyPlan.shareText(exam, subjectNames[exam.subject.uppercase()].orEmpty(), english)
        runCatching { context.startActivity(android.content.Intent.createChooser(android.content.Intent(android.content.Intent.ACTION_SEND).setType("text/plain").putExtra(android.content.Intent.EXTRA_TEXT, text), null)) }
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (upcoming.isEmpty() && past.isEmpty()) {
            Text(t("Keine Prüfungen", "No exams"))
            Text(t("Es sind keine Prüfungen eingetragen.", "No exams are scheduled."), style = MaterialTheme.typography.bodySmall)
        }
        if (notice.isNotEmpty()) Text(notice, style = MaterialTheme.typography.bodySmall)
        upcoming.firstOrNull()?.let { next ->
            val days = ChronoUnit.DAYS.between(today, next.date)
            Card(Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = androidx.compose.ui.graphics.Color(0xFF1D4ED8))) {
                Row(Modifier.padding(16.dp), horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                    Column(horizontalAlignment = androidx.compose.ui.Alignment.CenterHorizontally) {
                        Text(if (days <= 0) "!" else "$days", style = MaterialTheme.typography.displaySmall, color = androidx.compose.ui.graphics.Color.White)
                        if (days > 0) Text(if (days == 1L) t("Tag", "day") else t("Tage", "days"), color = androidx.compose.ui.graphics.Color.White)
                    }
                    Column(Modifier.weight(1f)) {
                        Text(t("Nächste Prüfung", "Next exam"), style = MaterialTheme.typography.labelMedium, color = androidx.compose.ui.graphics.Color.White)
                        Text(next.title.ifBlank { t("Prüfung", "Exam") }, style = MaterialTheme.typography.titleMedium, color = androidx.compose.ui.graphics.Color.White)
                        Text(listOfNotNull(shortDate(next.date), next.start.takeIf { it > 0 }?.let(::clock), next.rooms.takeIf { it.isNotBlank() }).joinToString(" · "), color = androidx.compose.ui.graphics.Color.White)
                    }
                    TextButton(onClick = { share(next) }) { Text(t("Teilen", "Share"), color = androidx.compose.ui.graphics.Color.White) }
                }
            }
        }
        upcoming.forEach { exam ->
            val planned = tasks.count { it.has("examId") && it.optLong("examId") == exam.id }
            ElevatedCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(exam.title.ifBlank { t("Prüfung", "Exam") }, style = MaterialTheme.typography.titleMedium)
                    Text(listOfNotNull(shortDate(exam.date), exam.start.takeIf { it > 0 }?.let(::clock), exam.rooms.takeIf { it.isNotBlank() }).joinToString(" · "))
                    Text(countdown(ChronoUnit.DAYS.between(today, exam.date), english), style = MaterialTheme.typography.labelLarge)
                    if (exam.text.isNotBlank()) Text(exam.text)
                    TextButton(onClick = { share(exam) }) { Text(t("Prüfung teilen", "Share exam")) }
                    if (planned > 0) {
                        Text(t("Lernplan aktiv · Lerneinheiten: $planned", "Study plan active · study sessions: $planned"), style = MaterialTheme.typography.bodySmall)
                        TextButton(onClick = { store.deleteStudyPlan(exam.id); local++; notice = ""; onChanged() }) { Text(t("Lernplan entfernen", "Remove study plan")) }
                    } else {
                        TextButton(onClick = {
                            val plan = NativeStudyPlan.plan(exam, LocalDate.now(), LocalDateTime.now(), english)
                            if (plan.isEmpty()) notice = t("Für einen Lernplan ist die Zeit zu knapp.", "Too little time left for a study plan.")
                            else {
                                store.addTasks(plan); local++; onChanged()
                                notice = t("${plan.size} Lerneinheiten angelegt", "${plan.size} study sessions added")
                            }
                        }) { Text(t("Lernplan erstellen", "Create study plan")) }
                        Text(t("Schulpult verteilt die Einheiten bis zum Vortag der Prüfung und legt sie unter „Aufgaben“ an.",
                            "Schulpult spreads the sessions until the day before the exam and adds them under “Tasks”."), style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
        if (past.isNotEmpty()) {
            Text(t("Vergangen", "Past"), style = MaterialTheme.typography.titleSmall)
            past.forEach { exam ->
                val prompt = NativeStudyPlan.prompt(prompts, exam.id)
                val grade = results[exam.id]
                Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                    Text("${shortDate(exam.date)} · ${exam.title}", Modifier.weight(1f))
                    if (prompt != null) TextButton(onClick = { rating = exam.id }) { Text(t("Bewerten", "Rate")) }
                    else if (grade != null) Text(String.format(if (english) java.util.Locale.UK else java.util.Locale.GERMANY, "%.1f", grade), style = MaterialTheme.typography.labelLarge)
                }
            }
        }
    }
    val active = rating?.let { NativeStudyPlan.prompt(prompts, it) }
    if (book != null && active != null) androidx.compose.ui.window.Dialog(onDismissRequest = { rating = null }) {
        Column(Modifier.verticalScroll(rememberScrollState())) {
            fun done(change: () -> Unit) { change(); rating = null; local++; onChanged() }
            GradePromptCard(active, english, book.cutoffs(active.entry.optString("subject")),
                onAnswer = { g, p -> done { book.upsert(NativeGradeImport.answer(active.entry, active.isResult, g, p)) } },
                onNotYet = { done { book.upsert(NativeGradeImport.notReturned(active.entry, LocalDate.now())) } },
                onLater = { rating = null },
                onSkip = { done { book.upsert(NativeGradeImport.skip(active.entry)) } })
        }
    }
}

/** WebUntis-Hausübungen: abhaken (nur lokal, wie Flutter), offen/alle, anstehend und vergangen. */
@Composable
internal fun PlannerHomeworkTab(store: NativePlannerStore, rows: org.json.JSONArray?, english: Boolean, subjectNames: Map<String, String>, revision: Int, edu: List<NativeHomework.Edu> = emptyList(), eduConnected: Boolean = false, onOpenEdu: () -> Unit = {}, onChanged: () -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    var local by remember(store) { mutableIntStateOf(0) }
    var showAll by remember(store) { mutableStateOf(false) }
    val today = LocalDate.now()
    val items = remember(rows, store, local, revision) { NativeHomework.items(rows, store.homeworkDone()) }
    val (upcoming, past) = NativeHomework.merge(items, if (eduConnected) edu else emptyList(), LocalDateTime.now(), showAll)
    @Composable fun eduTile(a: NativeHomework.Edu) {
        ElevatedCard(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(12.dp)) {
                Text(a.title, style = MaterialTheme.typography.titleSmall)
                Text(listOfNotNull("Eduvidual", a.course.takeIf { it.isNotBlank() }, a.due?.let { t("Fällig ", "Due ") + shortDate(it.toLocalDate()) + " " + "%02d:%02d".format(it.hour, it.minute) },
                    if (a.submitted) t("Abgegeben", "Submitted") else null).joinToString(" · "), style = MaterialTheme.typography.bodySmall)
                TextButton(onClick = onOpenEdu) { Text(t("In Eduvidual öffnen", "Open in Eduvidual")) }
            }
        }
    }
    @Composable fun tile(item: NativeHomework.Item) {
        val overdue = item.overdue(today)
        val long = subjectNames[item.subject.uppercase()].orEmpty()
        ElevatedCard(Modifier.fillMaxWidth()) {
            Row(Modifier.padding(4.dp, 4.dp, 12.dp, 8.dp)) {
                Checkbox(checked = item.done, enabled = !item.locked, onCheckedChange = { store.setHomeworkDone(item.id, it); local++; onChanged() })
                Column(Modifier.weight(1f).padding(top = 12.dp)) {
                    Text(if (long.isNotBlank()) "$long (${item.subject})" else item.subject, style = MaterialTheme.typography.titleSmall)
                    if (item.text.isNotBlank()) Text(item.text)
                    if (item.remark.isNotBlank()) Text(item.remark, style = MaterialTheme.typography.bodySmall)
                    Text(listOfNotNull(t("Fällig ", "Due ") + shortDate(item.due), item.teacher.takeIf { it.isNotBlank() }?.let { t("Lehrer: ", "Teacher: ") + it },
                        if (item.done) t("Erledigt", "Done") else null, if (overdue) t("Überfällig", "Overdue") else null).joinToString(" · "),
                        style = MaterialTheme.typography.bodySmall, color = if (overdue) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
    @Composable fun row(r: NativeHomework.Row) { r.web?.let { tile(it) }; r.edu?.let { eduTile(it) } }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (items.isEmpty() && (!eduConnected || edu.isEmpty())) {
            Text(t("Keine Hausübungen", "No homework"))
            Text(t("Es sind keine Hausübungen eingetragen.", "No homework is entered."), style = MaterialTheme.typography.bodySmall)
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FilterChip(selected = !showAll, onClick = { showAll = false }, label = { Text(t("Offen", "Open")) })
                FilterChip(selected = showAll, onClick = { showAll = true }, label = { Text(t("Alle", "All")) })
            }
            if (upcoming.isEmpty() && past.isEmpty()) Text(t("Alles erledigt", "All done"))
        }
        if (upcoming.isNotEmpty()) { Text(t("Anstehend", "Upcoming"), style = MaterialTheme.typography.titleSmall); upcoming.forEach { row(it) } }
        if (past.isNotEmpty()) { Text(t("Vergangen", "Past"), style = MaterialTheme.typography.titleSmall); past.forEach { row(it) } }
        if (!eduConnected) ElevatedCard(Modifier.fillMaxWidth()) {
            Column(Modifier.padding(12.dp)) {
                Text(t("Eduvidual verbinden", "Connect Eduvidual"), style = MaterialTheme.typography.titleSmall)
                Text(t("Dann erscheinen Aufgaben aus Eduvidual hier neben den Hausübungen.", "Then Eduvidual assignments appear here next to the homework."), style = MaterialTheme.typography.bodySmall)
                TextButton(onClick = onOpenEdu) { Text(t("Mit Eduvidual verbinden", "Connect to Eduvidual")) }
            }
        }
    }
}

/** Klassenbucheinträge, neueste zuerst; ein nicht angebotenes Klassenbuch ist ein leerer Zustand, kein Fehler. */
@Composable
internal fun PlannerClassbookTab(entries: List<NativeStudyPlan.ClassbookEntry>, english: Boolean) {
    fun t(de: String, en: String) = if (english) en else de
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (entries.isEmpty()) {
            Text(t("Keine Klassenbucheinträge", "No class register entries"))
            Text(t("Im Klassenbuch gibt es für dich gerade keine Einträge.", "There are no class register entries for you right now."), style = MaterialTheme.typography.bodySmall)
        }
        entries.forEach { e ->
            ElevatedCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp)) {
                    Text(listOf(e.category, e.subject).filter { it.isNotBlank() }.joinToString(" · ").ifBlank { t("Eintrag", "Entry") }, style = MaterialTheme.typography.titleSmall)
                    if (e.text.isNotBlank()) Text(e.text)
                    Text(shortDate(e.date), style = MaterialTheme.typography.bodySmall)
                }
            }
        }
    }
}

/** Stunden- und Fachnotiz direkt aus dem Stundenplan, gespeichert wie in LessonPlannerSection (leer löscht). */
@Composable
internal fun LessonNoteDialog(store: NativePlannerStore, lesson: Lesson, english: Boolean, onDone: (changed: Boolean) -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    val lessonKey = NativeNotes.lesson(lesson)
    val subjectKey = NativeNotes.subject(lesson.subject)
    val hasSubject = lesson.subject.isNotBlank()
    var lessonText by remember(lesson) { mutableStateOf(store.noteFor(lessonKey)) }
    var subjectText by remember(lesson) { mutableStateOf(if (hasSubject) store.noteFor(subjectKey) else "") }
    AlertDialog(onDismissRequest = { onDone(false) }, title = { Text(lesson.longName.ifBlank { lesson.subject }) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(lessonText, { lessonText = it }, Modifier.fillMaxWidth(), label = { Text(t("Notiz zur Stunde", "Lesson note")) }, minLines = 2)
            if (hasSubject) OutlinedTextField(subjectText, { subjectText = it }, Modifier.fillMaxWidth(), label = { Text(t("Notiz zum Fach", "Subject note")) }, minLines = 2)
        }
    }, confirmButton = {
        TextButton(onClick = {
            var changed = false
            if (store.noteFor(lessonKey) != lessonText.trim()) { store.setNoteKey(lessonKey, lessonText); changed = true }
            if (hasSubject && store.noteFor(subjectKey) != subjectText.trim()) { store.setNoteKey(subjectKey, subjectText); changed = true }
            onDone(changed)
        }) { Text(t("Speichern", "Save")) }
    }, dismissButton = { TextButton(onClick = { onDone(false) }) { Text(t("Abbrechen", "Cancel")) } })
}

/** Bereits geladene Kursunterlagen (Zwischenspeicher je Kurs); neue laden unter Eduvidual › Kurs › Unterlagen. */
@Composable
internal fun PlannerMaterialsTab(materials: List<Pair<SchoolEntry, List<EduvidualItem>>>, english: Boolean, subjectNames: Map<String, String> = emptyMap()) {
    fun t(de: String, en: String) = if (english) en else de
    val context = androidx.compose.ui.platform.LocalContext.current
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (materials.all { it.second.isEmpty() }) {
            Text(t("Noch keine Unterlagen", "No materials yet"))
            Text(t("Öffne in Eduvidual einen Kurs und wähle „Unterlagen“, um sie zu laden.", "Open a course in Eduvidual and choose “Materials” to load them."), style = MaterialTheme.typography.bodySmall)
        }
        MaterialGroups.group(materials, subjectNames).forEach { group ->
            Text(group.label, style = MaterialTheme.typography.titleMedium)
            group.courses.forEach { (course, items) ->
            if (group.courses.size > 1) Text(MaterialGroups.courseRest(course.title), style = MaterialTheme.typography.titleSmall)
            items.forEach { item ->
                ElevatedCard(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(12.dp)) {
                        Text(item.title, style = MaterialTheme.typography.titleSmall)
                        if (item.description.isNotBlank()) Text(item.description, style = MaterialTheme.typography.bodySmall)
                        EduvidualActivities.moduleUrl(item.state, item.module)?.let { url ->
                            TextButton(onClick = { runCatching { context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url))) } }) {
                                Text(t("Auf Eduvidual öffnen", "Open on Eduvidual"))
                            }
                        }
                    }
                }
            }
            }
        }
    }
}
