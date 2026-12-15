package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime

/** Mount while a profile is selected. */
@Composable
internal fun NativePlannerScreen(store: NativePlannerStore, english: Boolean, syncedRevision: Int, lessons: List<Lesson> = emptyList(), exams: List<NativeStudyPlan.Exam> = emptyList(), classbook: List<NativeStudyPlan.ClassbookEntry> = emptyList(), materials: List<Pair<SchoolEntry, List<EduvidualItem>>> = emptyList(), subjectNames: Map<String, String> = emptyMap(), homework: JSONArray? = null, book: NativeGradeBookStore? = null, edu: List<NativeHomework.Edu> = emptyList(), eduConnected: Boolean = false, onOpenEdu: () -> Unit = {}, onChanged: () -> Unit) {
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
        "${date.toString().let { "${it.takeLast(2)}.${it.substring(4, 6)}.${it.take(4)}" }} ${"%02d:%02d".format(start / 100, start % 100)} · $subject"
    } ?: (if (english) "Subject " else "Fach ") + key.removePrefix("S:")
    fun t(de: String, en: String) = if (english) en else de
    val tasks = remember(store, revision, syncedRevision) { NativePlannerStore.sortTasks(store.tasks()) }
    var tab by remember(store) { mutableIntStateOf(0) }
    Column(Modifier.fillMaxSize()) {
    ScrollableTabRow(selectedTabIndex = tab, edgePadding = 8.dp) {
        listOf(t("Aufgaben", "Tasks"), t("Hausübungen", "Homework"), t("Prüfungen", "Exams"), t("Unterlagen", "Materials"), t("Klassenbuch", "Class register")).forEachIndexed { i, label ->
            Tab(selected = tab == i, onClick = { tab = i }, text = { Text(label) })
        }
    }
    if (tab == 1) PlannerHomeworkTab(store, homework, english, subjectNames, syncedRevision + revision, edu, eduConnected, onOpenEdu) { revision++; onChanged() }
    else if (tab == 2) PlannerExamsTab(store, exams, english, syncedRevision + revision, book, lessons, subjectNames) { revision++; onChanged() }
    else if (tab == 3) PlannerMaterialsTab(materials, english, subjectNames)
    else if (tab == 4) PlannerClassbookTab(classbook, english)
    else Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(t("Meine Aufgaben", "My tasks"), style = MaterialTheme.typography.headlineSmall)
        Button(onClick = { editing = NativePlannerStore.newTask() }) { Text(t("Aufgabe hinzufügen", "Add task")) }
        if (deleted != null) TextButton(onClick = { deleted?.let(store::upsert); deleted = null; revision++; onChanged() }) { Text(t("Löschen rückgängig", "Undo delete")) }
        if (tasks.isEmpty()) Text(t("Noch keine Aufgaben.", "No tasks yet."))
        tasks.forEach { task ->
            val id = task.optString("id")
            ElevatedCard(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp)) {
                    Row {
                        Checkbox(checked = task.optBoolean("done"), onCheckedChange = { store.toggle(id); revision++; onChanged() })
                        Column(Modifier.weight(1f)) {
                            Text(task.optString("title"), style = MaterialTheme.typography.titleMedium)
                            val detail = listOf(task.optString("subject"), task.optString("due").take(10)).filter { it.isNotBlank() }.joinToString(" · ")
                            if (detail.isNotEmpty()) Text(detail)
                            if (task.optString("note").isNotBlank()) Text(task.optString("note"))
                        }
                    }
                    val checklist = task.optJSONArray("checklist") ?: JSONArray()
                    for (i in 0 until checklist.length()) {
                        val item = checklist.optJSONObject(i) ?: continue
                        Row {
                            Checkbox(checked = item.optBoolean("done"), onCheckedChange = { store.toggleChecklist(id, i); revision++; onChanged() })
                            Text(item.optString("text"), Modifier.padding(top = 12.dp))
                        }
                    }
                    Row {
                        TextButton(onClick = { editing = task }) { Text(t("Bearbeiten", "Edit")) }
                        TextButton(onClick = { deleted = store.delete(id); revision++; onChanged() }) { Text(t("Löschen", "Delete")) }
                    }
                }
            }
        }
        HorizontalDivider()
        Text(t("Notizen", "Notes"), style = MaterialTheme.typography.titleMedium)
        val upcoming = remember(lessons) { lessons.sortedWith(compareBy({ it.date }, { it.start })).distinctBy { NativeNotes.lesson(it) }.filter { it.subject.isNotBlank() } }
        if (upcoming.isNotEmpty()) {
            Text(t("Stundennotiz für Stunde dieser Woche", "Lesson note for a lesson this week"), style = MaterialTheme.typography.bodySmall)
            Row(Modifier.horizontalScroll(rememberScrollState())) {
                upcoming.forEach { l ->
                    val key = NativeNotes.lesson(l)
                    FilterChip(selected = lessonKey == key, onClick = { openNote(key) }, modifier = Modifier.padding(end = 4.dp),
                        label = { Text("${noteTitle(key, english)}${if (store.noteFor(key).isNotEmpty()) " ✓" else ""}") })
                }
            }
        }
        OutlinedTextField(value = noteSubject, onValueChange = { noteSubject = it; lessonKey = ""; noteText = store.noteFor(NativeNotes.subject(it)).takeIf { _ -> it.isNotBlank() }.orEmpty(); noteDirty = false },
            label = { Text(t("Fach", "Subject")) }, singleLine = true, enabled = lessonKey.isEmpty())
        if (lessonKey.isNotEmpty()) TextButton(onClick = { lessonKey = ""; noteSubject = ""; noteText = ""; noteDirty = false }) { Text(t("Zurück zur Fachnotiz", "Back to subject note")) }
        OutlinedTextField(value = noteText, onValueChange = { noteText = it; noteDirty = true }, label = { Text(if (lessonKey.isEmpty()) t("Fachnotiz", "Subject note") else t("Stundennotiz", "Lesson note")) }, modifier = Modifier.fillMaxWidth())
        Button(onClick = { store.setNoteKey(activeKey, noteText); noteDirty = false; revision++; onChanged() }, enabled = activeKey.isNotBlank()) { Text(t("Notiz speichern", "Save note")) }
        val saved = remember(store, revision, syncedRevision) { store.notes().filterKeys(NativeNotes::isNote) }
        saved.forEach { (key, text) ->
            Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) { Text(noteTitle(key, english), style = MaterialTheme.typography.labelLarge); Text(text.lineSequence().first(), maxLines = 2) }
                TextButton(onClick = { openNote(key) }) { Text(t("Bearbeiten", "Edit")) }
                TextButton(onClick = { store.setNoteKey(key, ""); if (key == activeKey) { noteText = ""; noteDirty = false }; revision++; onChanged() }) { Text(t("Löschen", "Delete")) }
            }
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
    AlertDialog(onDismissRequest = onDismiss, title = { Text(t("Aufgabe", "Task")) }, text = {
        Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(title, { title = it }, label = { Text(t("Titel", "Title")) }, singleLine = true)
            OutlinedTextField(subject, { subject = it }, label = { Text(t("Fach", "Subject")) }, singleLine = true)
            OutlinedTextField(due, { due = it }, label = { Text(t("Fällig (JJJJ-MM-TT)", "Due (YYYY-MM-DD)")) }, isError = !validDue, singleLine = true)
            OutlinedTextField(reminder, { reminder = it }, label = { Text(t("Erinnerungszeit (JJJJ-MM-TTThh:mm)", "Reminder time (YYYY-MM-DDThh:mm)")) }, isError = !validReminder, singleLine = true)
            Text(t("Aktiviere Aufgaben-Erinnerungen in den Einstellungen.", "Enable task reminders in settings."), style = MaterialTheme.typography.bodySmall)
            OutlinedTextField(note, { note = it }, label = { Text(t("Notiz", "Note")) })
            OutlinedTextField(checklist, { checklist = it }, label = { Text(t("Checkliste (eine Zeile pro Punkt)", "Checklist (one item per line)")) })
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
        }) { Text(t("Speichern", "Save")) }
    }, dismissButton = { TextButton(onClick = onDismiss) { Text(t("Abbrechen", "Cancel")) } })
}
