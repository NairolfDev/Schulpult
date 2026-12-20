package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale

private fun clock(value: Int) = "%02d:%02d".format(Locale.ROOT, value / 100, value % 100)
private fun shortDate(date: LocalDate?) = date?.format(DateTimeFormatter.ofPattern("dd.MM.yyyy")).orEmpty()
private fun prettyDueDate(date: LocalDate?, english: Boolean): String = date?.format(
    DateTimeFormatter.ofPattern(if (english) "EEE, d MMM" else "EE., d. MMM", if (english) Locale.UK else Locale.GERMANY),
).orEmpty()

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
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (upcoming.isEmpty() && past.isEmpty()) {
            EmptyStateCard(Ico.exam, t("Keine Prüfungen", "No exams"), t("Es sind keine Prüfungen eingetragen.", "No exams are scheduled."))
        }
        if (notice.isNotEmpty()) Banner(notice)
        upcoming.firstOrNull()?.let { next ->
            val days = ChronoUnit.DAYS.between(today, next.date)
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(Brand.gradient).padding(20.dp),
                horizontalArrangement = Arrangement.spacedBy(16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(
                    Modifier.size(64.dp).clip(RoundedCornerShape(18.dp)).background(Color.White.copy(alpha = 0.2f)),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    Text(if (days <= 0) "!" else "$days", fontSize = 26.sp, fontWeight = FontWeight.Bold, color = Color.White)
                    if (days > 0) Text(if (days == 1L) t("Tag", "day") else t("Tage", "days"), fontSize = 11.sp, color = Color.White.copy(alpha = 0.9f))
                }
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(t("NÄCHSTE PRÜFUNG", "NEXT EXAM"), fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.sp, color = Color.White.copy(alpha = 0.85f))
                    Text(next.title.ifBlank { t("Prüfung", "Exam") }, style = MaterialTheme.typography.titleLarge, color = Color.White, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    Text(listOfNotNull(shortDate(next.date), next.start.takeIf { it > 0 }?.let(::clock), next.rooms.takeIf { it.isNotBlank() }).joinToString(" · "), fontSize = 13.sp, color = Color.White.copy(alpha = 0.85f))
                }
                IconButton(onClick = { share(next) }) { Icon(Ico.share, t("Teilen", "Share"), tint = Color.White) }
            }
        }
        upcoming.forEach { exam ->
            val planned = tasks.count { it.has("examId") && it.optLong("examId") == exam.id }
            val days = ChronoUnit.DAYS.between(today, exam.date)
            SpCard(Modifier.fillMaxWidth()) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        IconBadge(Ico.exam, sp.exam, 40.dp)
                        Column(Modifier.weight(1f)) {
                            Text(exam.title.ifBlank { t("Prüfung", "Exam") }, style = MaterialTheme.typography.titleMedium, color = sp.text1)
                            Text(listOfNotNull(shortDate(exam.date), exam.start.takeIf { it > 0 }?.let(::clock), exam.rooms.takeIf { it.isNotBlank() }).joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                        }
                        StatusPill(countdown(days, english), sp.exam)
                    }
                    if (exam.text.isNotBlank()) Text(exam.text, style = MaterialTheme.typography.bodyMedium, color = sp.text1)
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        if (planned > 0) {
                            StatusPill(t("Lernplan: $planned", "Study plan: $planned"), sp.success)
                            SoftButton(t("Entfernen", "Remove"), { store.deleteStudyPlan(exam.id); local++; notice = ""; onChanged() }, contentColor = sp.cancelled)
                        } else {
                            SoftButton(t("Lernplan erstellen", "Create study plan"), {
                                val plan = NativeStudyPlan.plan(exam, LocalDate.now(), LocalDateTime.now(), english)
                                if (plan.isEmpty()) notice = t("Für einen Lernplan ist die Zeit zu knapp.", "Too little time left for a study plan.")
                                else {
                                    store.addTasks(plan); local++; onChanged()
                                    notice = t("${plan.size} Lerneinheiten angelegt", "${plan.size} study sessions added")
                                }
                            })
                        }
                        Spacer(Modifier.weight(1f))
                        IconButton(onClick = { share(exam) }) { Icon(Ico.share, t("Teilen", "Share"), tint = sp.text2) }
                    }
                }
            }
        }
        if (past.isNotEmpty()) {
            SectionLabel(t("Vergangen", "Past"))
            past.forEach { exam ->
                val prompt = NativeStudyPlan.prompt(prompts, exam.id)
                val grade = results[exam.id]
                SpCard(Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Column(Modifier.weight(1f)) {
                            Text(exam.title.ifBlank { t("Prüfung", "Exam") }, style = MaterialTheme.typography.titleSmall, color = sp.text1)
                            Text(shortDate(exam.date), style = MaterialTheme.typography.bodySmall, color = sp.text3)
                        }
                        if (prompt != null) SoftButton(t("Bewerten", "Rate"), { rating = exam.id })
                        else if (grade != null) StatusPill(String.format(if (english) Locale.UK else Locale.GERMANY, "%.1f", grade), gradeColor(grade, sp.dark))
                    }
                }
            }
        }
        Spacer(Modifier.height(16.dp))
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
        SpCard(Modifier.fillMaxWidth(), onClick = onOpenEdu) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                IconBadge(Ico.edu, sp.accent, 40.dp)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(a.title, style = MaterialTheme.typography.titleMedium, color = sp.text1, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    val meta = listOfNotNull("Eduvidual", a.course.takeIf { it.isNotBlank() }, a.due?.let { t("fällig ", "due ") + prettyDueDate(it.toLocalDate(), english) + " " + "%02d:%02d".format(Locale.ROOT, it.hour, it.minute) }).joinToString(" · ")
                    Text(meta, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                }
                if (a.submitted) StatusPill(t("Abgegeben", "Submitted"), sp.success)
                else Icon(Ico.next, null, tint = sp.text3)
            }
        }
    }

    @Composable fun tile(item: NativeHomework.Item) {
        val overdue = item.overdue(today)
        val long = subjectNames[item.subject.uppercase()].orEmpty()
        SpCard(Modifier.fillMaxWidth(), border = if (overdue) sp.cancelled.copy(alpha = 0.5f) else sp.border) {
            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                CheckRing(
                    checked = item.done,
                    onToggle = { store.setHomeworkDone(item.id, !item.done); local++; onChanged() },
                    enabled = !item.locked,
                    ringColor = if (overdue) sp.cancelled else sp.homework,
                )
                Column(Modifier.weight(1f).padding(top = 6.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(
                        if (long.isNotBlank()) "$long (${item.subject})" else item.subject,
                        style = MaterialTheme.typography.titleSmall,
                        fontWeight = FontWeight.Bold,
                        color = if (item.done) sp.text3 else sp.text1,
                        textDecoration = if (item.done) TextDecoration.LineThrough else null,
                    )
                    if (item.text.isNotBlank()) {
                        Text(item.text, style = MaterialTheme.typography.bodyMedium, color = if (item.done) sp.text3 else sp.text1)
                    }
                    if (item.remark.isNotBlank()) {
                        Text(item.remark, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 2.dp)) {
                        val meta = listOfNotNull(
                            t("fällig ", "due ") + prettyDueDate(item.due, english),
                            item.teacher.takeIf { it.isNotBlank() }?.let { t("von $it", "by $it") },
                        ).joinToString(" · ")
                        Text(meta, style = MaterialTheme.typography.bodySmall, color = if (overdue) sp.cancelled else sp.text3, modifier = Modifier.weight(1f, fill = false), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (overdue) StatusPill(t("Überfällig", "Overdue"), sp.cancelled)
                        else if (item.done) StatusPill(t("Erledigt", "Done"), sp.success)
                    }
                }
            }
        }
    }

    @Composable fun row(r: NativeHomework.Row) { r.web?.let { tile(it) }; r.edu?.let { eduTile(it) } }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (items.isEmpty() && (!eduConnected || edu.isEmpty())) {
            EmptyStateCard(Ico.homework, t("Keine Hausübungen", "No homework"), t("Es sind keine Hausübungen eingetragen.", "No homework is entered."))
        } else {
            SegmentedPill(
                options = listOf(t("Offen", "Open"), t("Alle", "All")),
                selectedIndex = if (showAll) 1 else 0,
                onSelect = { showAll = it == 1 },
            )
            if (upcoming.isEmpty() && past.isEmpty()) EmptyStateCard(Ico.checkCircle, t("Alles erledigt", "All done"))
        }
        if (upcoming.isNotEmpty()) { SectionLabel(t("Bevorstehend", "Upcoming"), Modifier); upcoming.forEach { row(it) } }
        if (past.isNotEmpty()) { SectionLabel(t("Vergangen", "Past")); past.forEach { row(it) } }
        if (!eduConnected) SpCard(Modifier.fillMaxWidth(), onClick = onOpenEdu, color = sp.accent.copy(alpha = if (sp.dark) 0.14f else 0.08f), border = sp.accent.copy(alpha = 0.35f)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                IconBadge(Ico.edu, sp.accent, 42.dp)
                Column(Modifier.weight(1f)) {
                    Text(t("Eduvidual verbinden", "Connect Eduvidual"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                    Text(t("Dann erscheinen Aufgaben aus Eduvidual hier neben den Hausübungen.", "Then Eduvidual assignments appear here next to the homework."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                }
                Icon(Ico.next, null, tint = sp.accent)
            }
        }
        Spacer(Modifier.height(16.dp))
    }
}

/** Klassenbucheinträge, neueste zuerst; ein nicht angebotenes Klassenbuch ist ein leerer Zustand, kein Fehler. */
@Composable
internal fun PlannerClassbookTab(entries: List<NativeStudyPlan.ClassbookEntry>, english: Boolean) {
    fun t(de: String, en: String) = if (english) en else de
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (entries.isEmpty()) {
            EmptyStateCard(Ico.classbook, t("Keine Klassenbucheinträge", "No class register entries"), t("Im Klassenbuch gibt es für dich gerade keine Einträge.", "There are no class register entries for you right now."))
        }
        entries.forEach { e ->
            SpCard(Modifier.fillMaxWidth()) {
                Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    IconBadge(Ico.classbook, sp.accent, 38.dp)
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(listOf(e.category, e.subject).filter { it.isNotBlank() }.joinToString(" · ").ifBlank { t("Eintrag", "Entry") }, style = MaterialTheme.typography.titleSmall, color = sp.text1)
                        if (e.text.isNotBlank()) Text(e.text, style = MaterialTheme.typography.bodyMedium, color = sp.text1)
                        Text(shortDate(e.date), style = MaterialTheme.typography.bodySmall, color = sp.text3)
                    }
                }
            }
        }
        Spacer(Modifier.height(16.dp))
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
    SpDialog(onDismissRequest = { onDone(false) }, title = { Text(lesson.longName.ifBlank { lesson.subject }) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            OutlinedTextField(lessonText, { lessonText = it }, Modifier.fillMaxWidth(), label = { Text(t("Notiz zur Stunde", "Lesson note")) }, minLines = 2, shape = RoundedCornerShape(14.dp), colors = spFieldColors())
            if (hasSubject) OutlinedTextField(subjectText, { subjectText = it }, Modifier.fillMaxWidth(), label = { Text(t("Notiz zum Fach", "Subject note")) }, minLines = 2, shape = RoundedCornerShape(14.dp), colors = spFieldColors())
        }
    }, confirmButton = {
        TextButton(onClick = {
            var changed = false
            if (store.noteFor(lessonKey) != lessonText.trim()) { store.setNoteKey(lessonKey, lessonText); changed = true }
            if (hasSubject && store.noteFor(subjectKey) != subjectText.trim()) { store.setNoteKey(subjectKey, subjectText); changed = true }
            onDone(changed)
        }) { Text(t("Speichern", "Save"), color = sp.accent) }
    }, dismissButton = { TextButton(onClick = { onDone(false) }) { Text(t("Abbrechen", "Cancel"), color = sp.text2) } })
}

/** Bereits geladene Kursunterlagen (Zwischenspeicher je Kurs); neue laden unter Eduvidual › Kurs › Unterlagen. */
@Composable
internal fun PlannerMaterialsTab(materials: List<Pair<SchoolEntry, List<EduvidualItem>>>, english: Boolean, subjectNames: Map<String, String> = emptyMap()) {
    fun t(de: String, en: String) = if (english) en else de
    val context = androidx.compose.ui.platform.LocalContext.current
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (materials.all { it.second.isEmpty() }) {
            EmptyStateCard(Ico.file, t("Noch keine Unterlagen", "No materials yet"), t("Öffne in Eduvidual einen Kurs und wähle „Unterlagen“, um sie zu laden.", "Open a course in Eduvidual and choose “Materials” to load them."))
        }
        MaterialGroups.group(materials, subjectNames).forEach { group ->
            SectionLabel(group.label)
            group.courses.forEach { (course, items) ->
                if (group.courses.size > 1) Text(MaterialGroups.courseRest(course.title), style = MaterialTheme.typography.titleSmall, color = sp.text2, modifier = Modifier.padding(start = 4.dp))
                items.forEach { item ->
                    val url = EduvidualActivities.moduleUrl(item.state, item.module)
                    SpCard(Modifier.fillMaxWidth(), onClick = url?.let { u -> { runCatching { context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(u))) } } }) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            IconBadge(Ico.file, sp.accent, 38.dp)
                            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(item.title, style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                if (item.description.isNotBlank()) Text(item.description, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            }
                            if (url != null) Icon(Ico.openInNew, t("Auf Eduvidual öffnen", "Open on Eduvidual"), Modifier.size(18.dp), tint = sp.accent)
                        }
                    }
                }
            }
        }
        Spacer(Modifier.height(16.dp))
    }
}
