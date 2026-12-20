package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.util.Locale

/** Mount while a profile is selected. */
@Composable
internal fun NativePlannerScreen(
    store: NativePlannerStore,
    english: Boolean,
    syncedRevision: Int,
    lessons: List<Lesson> = emptyList(),
    exams: List<NativeStudyPlan.Exam> = emptyList(),
    classbook: List<NativeStudyPlan.ClassbookEntry> = emptyList(),
    materials: List<Pair<SchoolEntry, List<EduvidualItem>>> = emptyList(),
    subjectNames: Map<String, String> = emptyMap(),
    homework: JSONArray? = null,
    book: NativeGradeBookStore? = null,
    edu: List<NativeHomework.Edu> = emptyList(),
    eduConnected: Boolean = false,
    onOpenEdu: () -> Unit = {},
    onChanged: () -> Unit,
) {
    var revision by remember(store) { mutableIntStateOf(0) }
    var editing by remember(store) { mutableStateOf<JSONObject?>(null) }
    var deleted by remember(store) { mutableStateOf<JSONObject?>(null) }
    var noteSubject by remember(store) { mutableStateOf("") }
    var noteText by remember(store) { mutableStateOf("") }
    var noteDirty by remember(store) { mutableStateOf(false) }
    var lessonKey by remember(store) { mutableStateOf("") }
    val activeKey = lessonKey.ifEmpty { if (noteSubject.isBlank()) "" else NativeNotes.subject(noteSubject) }
    LaunchedEffect(store, syncedRevision) {
        if (!noteDirty && activeKey.isNotBlank()) noteText = store.noteFor(activeKey)
    }
    fun openNote(key: String) {
        val lesson = NativeNotes.parseLesson(key)
        lessonKey = if (lesson != null) key else ""
        noteSubject = lesson?.second ?: key.removePrefix("S:")
        noteText = store.noteFor(key); noteDirty = false
    }
    fun noteTitle(key: String, english: Boolean): String = NativeNotes.parseLesson(key)?.let { (date, subject, start) ->
        "${date.toString().let { "${it.takeLast(2)}.${it.substring(4, 6)}.${it.take(4)}" }} ${"%02d:%02d".format(Locale.ROOT, start / 100, start % 100)} · $subject"
    } ?: (if (english) "Subject " else "Fach ") + key.removePrefix("S:")
    val text = Copy(english)
    fun t(de: String, en: String) = text(de, en)

    val tasks = remember(store, revision, syncedRevision) { NativePlannerStore.sortTasks(store.tasks()) }
    val openTasksCount = tasks.count { !it.optBoolean("done") }
    val openHomeworkCount = remember(homework, store, revision, syncedRevision, edu, eduConnected) {
        val hw = NativeHomework.items(homework, store.homeworkDone()).count { !it.done }
        val ed = if (eduConnected) edu.count { !it.submitted } else 0
        hw + ed
    }
    val upcomingExamsCount = remember(exams) { NativeStudyPlan.split(exams, LocalDate.now()).first.size }

    var tab by rememberSaveable(store) { mutableIntStateOf(0) } // 0 Hausübungen, 1 Prüfungen, 2 Planer, 3 Unterlagen, 4 Klassenbuch

    val subtitle = listOfNotNull(
        openHomeworkCount.takeIf { it > 0 }?.let { t("$it Hausübungen", "$it homework") },
        upcomingExamsCount.takeIf { it > 0 }?.let { t("$it Prüfungen", "$it exams") },
        openTasksCount.takeIf { it > 0 }?.let { t("$it offen", "$it open") },
    ).joinToString(" · ").ifEmpty { t("Alles erledigt", "All caught up") }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(t("Planer", "Planner"), subtitle) {
            if (tab == 2) IconButton(onClick = { editing = NativePlannerStore.newTask() }) { Icon(Ico.add, t("Aufgabe hinzufügen", "Add task"), tint = sp.accent) }
        }
        UnderlineTabs(
            tabs = listOf(
                t("Hausübungen", "Homework") + if (openHomeworkCount > 0) " ($openHomeworkCount)" else "",
                t("Prüfungen", "Exams") + if (upcomingExamsCount > 0) " ($upcomingExamsCount)" else "",
                t("Aufgaben", "Tasks") + if (openTasksCount > 0) " ($openTasksCount)" else "",
                t("Unterlagen", "Materials"),
                t("Klassenbuch", "Class register"),
            ),
            selectedIndex = tab,
            onSelect = { tab = it },
            scrollable = true,
        )
        Spacer(Modifier.height(8.dp))
        when (tab) {
            0 -> PlannerHomeworkTab(store, homework, english, subjectNames, syncedRevision + revision, edu, eduConnected, onOpenEdu) { revision++; onChanged() }
            1 -> PlannerExamsTab(store, exams, english, syncedRevision + revision, book, lessons, subjectNames) { revision++; onChanged() }
            3 -> PlannerMaterialsTab(materials, english, subjectNames)
            4 -> PlannerClassbookTab(classbook, english)
            else -> Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    PrimaryButton(t("Aufgabe hinzufügen", "Add task"), { editing = NativePlannerStore.newTask() }, Modifier.weight(1f), icon = Ico.add)
                    if (deleted != null) SoftButton(t("Rückgängig", "Undo"), { deleted?.let(store::upsert); deleted = null; revision++; onChanged() }, icon = Ico.undo)
                }
                if (tasks.isEmpty()) {
                    EmptyStateCard(Ico.tasks, t("Noch keine Aufgaben", "No tasks yet"), t("Lege persönliche Aufgaben oder Checklisten an.", "Create personal tasks or checklists."))
                }
                tasks.forEach { task ->
                    val id = task.optString("id")
                    val done = task.optBoolean("done")
                    SpCard(Modifier.fillMaxWidth()) {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                CheckRing(checked = done, onToggle = { store.toggle(id); revision++; onChanged() }, ringColor = sp.accent)
                                Column(Modifier.weight(1f).padding(top = 8.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                    Text(
                                        task.optString("title"),
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.SemiBold,
                                        color = if (done) sp.text3 else sp.text1,
                                        textDecoration = if (done) TextDecoration.LineThrough else null,
                                    )
                                    val detail = listOf(task.optString("subject"), task.optString("due").take(10)).filter { it.isNotBlank() }.joinToString(" · ")
                                    if (detail.isNotEmpty()) Text(detail, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                    if (task.optString("note").isNotBlank()) Text(task.optString("note"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                }
                                IconButton(onClick = { editing = task }) { Icon(Ico.edit, t("Bearbeiten", "Edit"), tint = sp.text2) }
                                IconButton(onClick = { deleted = store.delete(id); revision++; onChanged() }) { Icon(Ico.delete, t("Löschen", "Delete"), tint = sp.cancelled) }
                            }
                            val checklist = task.optJSONArray("checklist") ?: JSONArray()
                            if (checklist.length() > 0) {
                                HorizontalDivider(color = sp.border)
                                for (i in 0 until checklist.length()) {
                                    val item = checklist.optJSONObject(i) ?: continue
                                    val checked = item.optBoolean("done")
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                                        CheckRing(checked = checked, onToggle = { store.toggleChecklist(id, i); revision++; onChanged() }, ringColor = sp.text3, size = 20.dp)
                                        Text(
                                            item.optString("text"),
                                            color = if (checked) sp.text3 else sp.text1,
                                            textDecoration = if (checked) TextDecoration.LineThrough else null,
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
                SectionLabel(t("Notizen", "Notes"))
                SpCard(Modifier.fillMaxWidth()) {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        val upcoming = remember(lessons) { lessons.sortedWith(compareBy({ it.date }, { it.start })).distinctBy { NativeNotes.lesson(it) }.filter { it.subject.isNotBlank() } }
                        if (upcoming.isNotEmpty()) {
                            Text(t("Stundennotiz für Stunde dieser Woche", "Lesson note for a lesson this week"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                upcoming.forEach { l ->
                                    val key = NativeNotes.lesson(l)
                                    Pill("${noteTitle(key, english)}${if (store.noteFor(key).isNotEmpty()) " ✓" else ""}", lessonKey == key, { openNote(key) })
                                }
                            }
                        }
                        SpField(noteSubject, { noteSubject = it; lessonKey = ""; noteText = store.noteFor(NativeNotes.subject(it)).takeIf { _ -> it.isNotBlank() }.orEmpty(); noteDirty = false }, t("Fach", "Subject"), enabled = lessonKey.isEmpty())
                        if (lessonKey.isNotEmpty()) SoftButton(t("Zurück zur Fachnotiz", "Back to subject note"), { lessonKey = ""; noteSubject = ""; noteText = ""; noteDirty = false })
                        SpField(noteText, { noteText = it; noteDirty = true }, if (lessonKey.isEmpty()) t("Fachnotiz", "Subject note") else t("Stundennotiz", "Lesson note"))
                        PrimaryButton(t("Notiz speichern", "Save note"), { store.setNoteKey(activeKey, noteText); noteDirty = false; revision++; onChanged() }, enabled = activeKey.isNotBlank())
                    }
                }
                val saved = remember(store, revision, syncedRevision) { store.notes().filterKeys(NativeNotes::isNote) }
                if (saved.isNotEmpty()) {
                    saved.forEach { (key, noteVal) ->
                        SpCard(Modifier.fillMaxWidth()) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                IconBadge(Ico.note, sp.homework, 38.dp)
                                Column(Modifier.weight(1f)) {
                                    Text(noteTitle(key, english), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                    Text(noteVal.lineSequence().first(), style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                }
                                IconButton(onClick = { openNote(key) }) { Icon(Ico.edit, t("Bearbeiten", "Edit"), tint = sp.text2) }
                                IconButton(onClick = { store.setNoteKey(key, ""); if (key == activeKey) { noteText = ""; noteDirty = false }; revision++; onChanged() }) { Icon(Ico.delete, t("Löschen", "Delete"), tint = sp.cancelled) }
                            }
                        }
                    }
                }
                Spacer(Modifier.height(16.dp))
            }
        }
    }
    editing?.let { task ->
        PlannerTaskEditor(task, english, onDismiss = { editing = null }, onSave = { updated -> store.upsert(updated); revision++; onChanged(); editing = null })
    }
}

@Composable
private fun PlannerTaskEditor(task: JSONObject, english: Boolean, onDismiss: () -> Unit, onSave: (JSONObject) -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    var title by remember(task) { mutableStateOf(task.optString("title")) }
    var subject by remember(task) { mutableStateOf(task.optString("subject")) }
    var due by remember(task) { mutableStateOf(task.optString("due").take(10)) }
    var reminder by remember(task) { mutableStateOf(task.optString("remindAt").take(16)) }
    var note by remember(task) { mutableStateOf(task.optString("note")) }
    val oldItems = remember(task) { task.optJSONArray("checklist") ?: JSONArray() }
    var checklist by remember(task) { mutableStateOf((0 until oldItems.length()).mapNotNull { oldItems.optJSONObject(it)?.optString("text") }.joinToString("\n")) }
    val validDue = due.isBlank() || runCatching { LocalDate.parse(due) }.isSuccess
    val validReminder = reminder.isBlank() || runCatching { LocalDateTime.parse(reminder) }.isSuccess
    SpDialog(onDismissRequest = onDismiss, title = { Text(t("Aufgabe", "Task")) }, text = {
        Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            SpField(title, { title = it }, t("Titel", "Title"))
            SpField(subject, { subject = it }, t("Fach", "Subject"))
            SpField(due, { due = it }, t("Fällig (JJJJ-MM-TT)", "Due (YYYY-MM-DD)"))
            if (!validDue) Text(t("Ungültiges Datum", "Invalid date"), color = sp.cancelled, style = MaterialTheme.typography.bodySmall)
            SpField(reminder, { reminder = it }, t("Erinnerungszeit (JJJJ-MM-TTThh:mm)", "Reminder time (YYYY-MM-DDThh:mm)"))
            if (!validReminder) Text(t("Ungültige Zeit", "Invalid time"), color = sp.cancelled, style = MaterialTheme.typography.bodySmall)
            Text(t("Aktiviere Aufgaben-Erinnerungen in den Einstellungen.", "Enable task reminders in settings."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
            SpField(note, { note = it }, t("Notiz", "Note"))
            OutlinedTextField(checklist, { checklist = it }, Modifier.fillMaxWidth(), label = { Text(t("Checkliste (eine Zeile pro Punkt)", "Checklist (one item per line)")) }, minLines = 3, shape = RoundedCornerShape(14.dp), colors = spFieldColors())
        }
    }, confirmButton = {
        TextButton(enabled = title.isNotBlank() && validDue && validReminder, onClick = {
            val copy = JSONObject(task.toString()).put("title", title.trim())
            fun optional(key: String, value: String) { if (value.isBlank()) copy.remove(key) else copy.put(key, value.trim()) }
            optional("subject", subject); optional("due", due); optional("remindAt", reminder); optional("note", note)
            val previous = (0 until oldItems.length()).mapNotNull { oldItems.optJSONObject(it) }.groupBy { it.optString("text") }.mapValues { it.value.toMutableList() }
            val items = JSONArray()
            checklist.lines().map { it.trim() }.filter { it.isNotEmpty() }.forEach { line ->
                val old = previous[line]?.removeFirstOrNull()
                items.put(JSONObject().put("text", line).put("done", old?.optBoolean("done") ?: false))
            }
            if (items.length() == 0) copy.remove("checklist") else copy.put("checklist", items)
            onSave(copy)
        }) { Text(t("Speichern", "Save"), color = if (title.isNotBlank() && validDue && validReminder) sp.accent else sp.text3) }
    }, dismissButton = { TextButton(onClick = onDismiss) { Text(t("Abbrechen", "Cancel"), color = sp.text2) } })
}
