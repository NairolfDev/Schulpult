package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.text.HtmlCompat
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

private data class EduvidualPage(
    val title: String,
    val id: Long,
    val list: EduvidualList? = null,
    val assignment: EduvidualItem? = null,
    val courseId: Long = 0,
    val quizModule: Long = 0,
)

private data class EduForumDraft(
    val action: EduSocialAction,
    val id: Long,
    val subject: String = "",
    val text: String = "",
)

@Composable
internal fun EduvidualScreen(
    repository: SchoolRepository,
    courses: List<SchoolEntry>?,
    cache: EduvidualCache.Scope?,
    coursesSavedAt: Instant?,
    coursesLoading: Boolean,
    coursesFailed: Boolean,
    storageFailed: Boolean,
    english: Boolean,
    onRefresh: () -> Unit,
    onDisconnect: () -> Unit,
    onDeadlinesChanged: () -> Unit = {},
    /** (course id, assignment id) from a deadline reminder. */
    openAssignment: Pair<Long, Long>? = null,
    onAssignmentOpened: () -> Unit = {},
) {
    val scope = rememberCoroutineScope()
    val context = androidx.compose.ui.platform.LocalContext.current
    fun publishDeadline() {
        val saved = cache ?: return
        val due = WearExtras.nextDeadline(courses.orEmpty(), Instant.now(), { saved.activities(EduvidualList.ASSIGNMENTS, it)?.value }, { saved.submission(it)?.value })
        onDeadlinesChanged()
        scope.launch { PlatformHooks.updateWearExtras(context, "due", due?.let(WearExtras::dueJson)) }
    }
    var history by remember { mutableStateOf(emptyList<EduvidualPage>()) }
    val page = history.lastOrNull()
    var unknownActions by remember(cache) { mutableStateOf(emptySet<Pair<EduvidualPage, Long>>()) }
    fun t(de: String, en: String) = if (english) en else de
    fun push(next: EduvidualPage) { history = history + next }
    fun back() { history = history.dropLast(1) }
    LaunchedEffect(openAssignment, courses, cache) {
        val (courseId, assignmentId) = openAssignment ?: return@LaunchedEffect
        val course = courses?.firstOrNull { it.id == courseId } ?: return@LaunchedEffect
        val row = cache?.activities(EduvidualList.ASSIGNMENTS, courseId)?.value?.firstOrNull { it.id == assignmentId }
        // Without a saved copy the course list stays; the reminder never triggers a hand-in.
        if (row != null) history = listOf(
            EduvidualPage(course.title, course.id),
            EduvidualPage(t("Aufgaben", "Assignments"), course.id, EduvidualList.ASSIGNMENTS),
            EduvidualPage(row.title, row.id, assignment = row, courseId = course.id),
        )
        onAssignmentOpened()
    }

    key(page) {
        val savedRows = remember(page, cache) { page?.list?.let { cache?.activities(it, page.id) } }
        val savedSubmission = remember(page, cache) { page?.assignment?.let { cache?.submission(page.id) } }
        var rows by remember(page, cache) { mutableStateOf(savedRows?.value) }
        var submission by remember(page, cache) { mutableStateOf(savedSubmission?.value) }
        var loadedAt by remember(page, cache) { mutableStateOf(savedRows?.at ?: savedSubmission?.at) }
        var stale by remember(page, cache) { mutableStateOf(loadedAt != null) }
        var loading by remember { mutableStateOf(false) }
        var failure by remember { mutableStateOf<DetailFailure?>(null) }
        var refresh by remember { mutableIntStateOf(0) }
        var editState by remember { mutableStateOf<EduWriteState?>(null) }
        val localDraft = remember(page, cache) { page?.assignment?.let { cache?.localDraft(page.id)?.value } }
        var draftText by remember(page, cache) { mutableStateOf(localDraft.orEmpty()) }
        var initialized by remember { mutableStateOf(false) }
        var writing by remember { mutableStateOf(false) }
        var uncertain by remember { mutableStateOf(false) }
        var message by remember { mutableStateOf("") }
        var confirm by remember { mutableStateOf(false) }
        var accepted by remember { mutableStateOf(false) }
        var actionIds by remember { mutableStateOf(emptySet<Long>()) }
        val unknownIds = unknownActions.filter { it.first == page }.map { it.second }.toSet()
        var forumDraft by remember { mutableStateOf<EduForumDraft?>(null) }
        var socialMessage by remember { mutableStateOf("") }
        var socialFailed by remember { mutableStateOf(false) }
        BackHandler(enabled = page != null) { if (!writing) back() }
        var removed by remember { mutableStateOf(emptySet<String>()) }
        val fileDrafts = remember { EduFileDrafts(java.io.File(context.filesDir, "edu_file_drafts"), keystoreDraftSealer()) }
        // Files queued on this device (also offline) come back here; they are never sent without the user's save and confirmation.
        val queuedFiles = remember(page, cache) { if (page?.assignment != null && cache != null) fileDrafts.load(cache.id, page.id) else emptyList() }
        var pending by remember(page, cache) { mutableStateOf(queuedFiles) }
        LaunchedEffect(pending) {
            val current = page
            if (cache != null && current?.assignment != null && pending !== queuedFiles) {
                withContext(kotlinx.coroutines.Dispatchers.IO) { fileDrafts.save(cache.id, current.id, pending) }
            }
        }
        var replaceName by remember { mutableStateOf<String?>(null) }
        var confirmFiles by remember { mutableStateOf(false) }
        var filesNote by remember { mutableStateOf("") }
        val filesDirty = removed.isNotEmpty() || pending.isNotEmpty()
        fun take(uris: List<android.net.Uri>) {
            val maxBytes = editState?.files?.maxBytes ?: EduFiles.MAX_FILE_BYTES
            val picked = uris.mapNotNull { readPicked(context, it, replaceName, maxBytes) }
            filesNote = if (picked.size != uris.size) t("Eine Datei war leer, zu groß oder nicht lesbar.", "A file was empty, too large or unreadable.") else ""
            picked.forEach { file -> pending = pending.filter { it.name != file.name } + file }
            replaceName?.let { removed = removed - it }
        }
        val addPicker = rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.OpenMultipleDocuments()) { take(it) }
        val replacePicker = rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.OpenDocument()) { uri -> if (uri != null) take(listOf(uri)) }

        var saving by remember { mutableStateOf<EduvidualItem?>(null) }
        var saveNote by remember { mutableStateOf("") }
        val savePicker = rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.CreateDocument("*/*")) { uri ->
            val item = saving
            saving = null
            if (uri == null || item == null) return@rememberLauncherForActivityResult
            scope.launch {
                saveNote = try {
                    withContext(kotlinx.coroutines.Dispatchers.IO) {
                        (context.contentResolver.openOutputStream(uri) ?: error("no stream")).use { repository.eduSaveMaterial(item, it) }
                    }
                    t("Gespeichert.", "Saved.")
                } catch (cancelled: CancellationException) { throw cancelled }
                catch (_: Exception) { t("Download nicht möglich.", "Download failed.") }
            }
        }

        fun sendSocial(action: EduSocialAction, id: Long, subject: String = "", text: String = "") {
            val current = page ?: return
            if (writing || loading || stale || id !in actionIds || id in unknownIds) return
            val scopeId = if (action == EduSocialAction.TOPIC) current.courseId else current.id
            writing = true
            socialMessage = ""
            scope.launch {
                try {
                    repository.eduSocialWrite(action, scopeId, id, subject, text)
                    socialFailed = false
                    socialMessage = when (action) {
                        EduSocialAction.TOPIC -> t("Diskussion auf Eduvidual erstellt.", "Discussion started on Eduvidual.")
                        EduSocialAction.REPLY -> t("Antwort auf Eduvidual veröffentlicht.", "Reply posted on Eduvidual.")
                        EduSocialAction.READ -> t("Benachrichtigung als gelesen markiert.", "Notification marked as read.")
                    }
                    if (action == EduSocialAction.READ) {
                        actionIds = actionIds - id
                        rows = rows?.map { if (it.id == id) it.copy(state = "read") else it }
                        rows?.let { cache?.saveActivities(EduvidualList.NOTIFICATIONS, current.id, it) }
                    } else {
                        forumDraft = null
                        refresh++
                    }
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: EduWriteUncertain) {
                    unknownActions = unknownActions + (current to id)
                    socialFailed = true
                    socialMessage = t(
                        "Ergebnis unklar. Prüfe den Eintrag auf Eduvidual, bevor du es erneut versuchst.",
                        "Outcome unknown. Check the entry on Eduvidual before trying again.",
                    )
                } catch (_: EduvidualUnavailable) {
                    actionIds = actionIds - id
                    socialFailed = true
                    socialMessage = t("Diese Aktion ist derzeit nicht verfügbar.", "This action is currently unavailable.")
                } catch (_: Exception) {
                    socialFailed = true
                    socialMessage = t("Die Aktion konnte nicht vorbereitet werden.", "Could not prepare this action.")
                } finally {
                    writing = false
                }
            }
        }
        LaunchedEffect(page, cache, refresh) {
            if (page == null || page.list == null && page.assignment == null) return@LaunchedEffect
            failure = null
            loading = true
            actionIds = emptySet()
            try {
                if (page.list != null) {
                    val loaded = repository.eduActivities(page.list, page.id, page.courseId)
                    cache?.saveActivities(page.list, page.id, loaded.items)
                    if (page.list == EduvidualList.ASSIGNMENTS) publishDeadline()
                    rows = loaded.items
                    actionIds = loaded.actionIds
                }
                if (page.assignment != null) {
                    val loaded = repository.eduSubmission(page.id)
                    cache?.saveSubmission(page.id, loaded)
                    publishDeadline()
                    submission = loaded
                    try {
                        val edit = repository.eduEditState(page.courseId, page.id)
                        editState = edit
                        if (!initialized) { draftText = EduWrite.initialDraft(draftText, plain(edit.html)); initialized = true }
                        if (uncertain) { uncertain = false; message = "" }
                    } catch (cancelled: CancellationException) { throw cancelled }
                    catch (_: Exception) { editState = null }
                }
                loadedAt = Instant.now()
                stale = false
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: EduvidualUnavailable) {
                stale = loadedAt != null
                failure = DetailFailure.UNAVAILABLE
            } catch (_: Exception) {
                stale = loadedAt != null
                failure = DetailFailure.LOADING
            } finally {
                loading = false
            }
        }

        Column(Modifier.fillMaxSize()) {
            if (page == null) {
                ScreenHeader("Eduvidual", coursesSavedAt?.let { t("Stand ", "Saved ") + eduvidualDate(it, english) } ?: t("Kurse, Abgaben und Unterlagen", "Courses, assignments and materials")) {
                    IconButton(onClick = { push(EduvidualPage(t("Benachrichtigungen", "Notifications"), 0, EduvidualList.NOTIFICATIONS)) }) {
                        Icon(Ico.notifications, t("Benachrichtigungen", "Notifications"), tint = sp.text1)
                    }
                    if (coursesLoading) CircularProgressIndicator(Modifier.padding(12.dp).size(22.dp), strokeWidth = 2.dp, color = sp.accent)
                    else IconButton(onClick = onRefresh) { Icon(Ico.refresh, t("Aktualisieren", "Refresh"), tint = sp.text1) }
                    IconButton(onClick = onDisconnect) { Icon(Ico.logout, t("Eduvidual trennen", "Disconnect Eduvidual"), tint = sp.text2) }
                }
            } else {
                ScreenHeader(plain(page.title)) {
                    IconButton(onClick = ::back, enabled = !writing) { Icon(Ico.back, t("Zurück", "Back"), tint = sp.text1) }
                    if (page.list != null || page.assignment != null) {
                        if (loading) CircularProgressIndicator(Modifier.padding(12.dp).size(22.dp), strokeWidth = 2.dp, color = sp.accent)
                        else IconButton(onClick = { refresh++ }, enabled = !writing) { Icon(Ico.refresh, t("Aktualisieren", "Refresh"), tint = sp.text1) }
                    }
                }
            }

            LazyColumn(
                Modifier.weight(1f).fillMaxWidth(),
                contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 24.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (page == null) {
                    if (storageFailed || coursesFailed || (courses == null && !coursesLoading)) item {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            if (storageFailed) Banner(t("Die Eduvidual-Anmeldung konnte nicht gespeichert werden.", "Could not save your Eduvidual sign-in."), error = true)
                            if (coursesFailed) Banner(t("Kurse konnten nicht aktualisiert werden.", "Could not refresh courses."), error = true)
                            if (courses == null && !coursesLoading) EmptyStateCard(Ico.edu, t("Noch nicht geladen", "Not loaded yet"), t("Kurse wurden noch nie geladen.", "Courses have never been loaded."), action = { SoftButton(t("Laden", "Load"), onRefresh) })
                        }
                    }
                    if (courses?.isEmpty() == true) item { EmptyStateCard(Ico.edu, t("Keine Kurse gefunden", "No courses found")) }
                    items(courses.orEmpty(), key = { it.id }) { course ->
                        SpCard(Modifier.fillMaxWidth(), onClick = { push(EduvidualPage(course.title, course.id)) }) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                IconBadge(Ico.edu, sp.accent, 42.dp)
                                Column(Modifier.weight(1f)) {
                                    Text(course.title, style = MaterialTheme.typography.titleMedium, color = sp.text1, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                    if (course.detail.isNotBlank()) Text(course.detail, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                }
                                Icon(Ico.next, null, tint = sp.text3)
                            }
                        }
                    }
                } else {
                    if (page.assignment != null) {
                        item {
                            SpCard(Modifier.fillMaxWidth()) {
                                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Details(page.assignment, EduvidualList.ASSIGNMENTS, english, title = false)
                                    val status = submission
                                    if (status != null) {
                                        val label = when (status.state) {
                                            "submitted" -> t("Eingereicht", "Submitted")
                                            "draft" -> t("Entwurf", "Draft")
                                            "reopened" -> t("Erneut geöffnet", "Reopened")
                                            "new", "" -> t("Keine Abgabe", "No submission")
                                            else -> status.state
                                        }
                                        val color = when (status.state) {
                                            "submitted" -> sp.success
                                            "draft", "reopened" -> sp.roomChange
                                            else -> sp.text2
                                        }
                                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                            StatusPill(label, color)
                                            if (status.gradingState == "graded") StatusPill(t("Bewertet", "Graded"), sp.accent)
                                        }
                                        if (status.grade.isNotEmpty()) Text(t("Bewertung · ${plain(status.grade)}", "Grade · ${plain(status.grade)}"), fontWeight = FontWeight.SemiBold, color = sp.text1)
                                    }
                                }
                            }
                        }
                        item {
                            val edit = editState
                            if (cache != null && (edit == null || stale || failure != null)) {
                                SpCard(Modifier.fillMaxWidth()) {
                                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                        Text(t("Dateien vormerken", "Queue files"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                        Text(t("Ohne Verbindung nur auf diesem Gerät vorgemerkt. Sie werden erst nach deiner Bestätigung als Entwurf gespeichert und nie automatisch abgegeben.", "Without a connection they are only queued on this device. They are saved as a draft only after you confirm, and never handed in automatically."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                        pending.forEach { file ->
                                            Row(verticalAlignment = Alignment.CenterVertically) {
                                                Text("${file.name} (${file.bytes.size} B)", Modifier.weight(1f), color = sp.text1)
                                                TextButton(onClick = { pending = pending - file }) { Text(t("Entfernen", "Remove"), color = sp.cancelled) }
                                            }
                                        }
                                        if (filesNote.isNotBlank()) Banner(filesNote, error = true)
                                        SoftButton(t("Dateien vormerken", "Queue files"), { replaceName = null; addPicker.launch(arrayOf("*/*")) })
                                    }
                                }
                            }
                            if (edit != null && !stale && failure == null) {
                                val changed = edit.textEnabled && draftText.trim() != plain(edit.html).trim()
                                if (edit.drafts && edit.textEnabled && edit.canEdit) {
                                    SpCard(Modifier.fillMaxWidth()) {
                                        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                            OutlinedTextField(
                                                value = draftText,
                                                onValueChange = { draftText = it.take(12000); cache?.saveLocalDraft(page.id, draftText) },
                                                modifier = Modifier.fillMaxWidth(),
                                                label = { Text(t("Online-Text", "Online text")) },
                                                minLines = 4,
                                                enabled = !writing && !uncertain,
                                                shape = RoundedCornerShape(14.dp),
                                                colors = spFieldColors(),
                                            )
                                            PrimaryButton(t("Entwurf speichern", "Save draft"), enabled = changed && !writing && !loading && !uncertain, onClick = {
                                                writing = true; message = ""
                                                scope.launch {
                                                    try { repository.eduWrite(page.courseId, page.id, draftText, null); message = t("Entwurf auf Eduvidual gespeichert.", "Draft saved on Eduvidual."); cache?.saveLocalDraft(page.id, ""); refresh++ }
                                                    catch (cancelled: CancellationException) { throw cancelled }
                                                    catch (_: EduWriteUncertain) { uncertain = true; message = t("Ergebnis unklar. Prüfe den Abgabestatus auf Eduvidual, bevor du es erneut versuchst.", "Outcome unknown. Check the submission on Eduvidual before trying again.") }
                                                    catch (_: Exception) { message = t("Speichern nicht möglich. Bitte aktualisieren.", "Cannot save. Please refresh.") }
                                                    finally { writing = false }
                                                }
                                            })
                                        }
                                    }
                                }
                                val fileState = edit.files
                                if (fileState != null) {
                                    Spacer(Modifier.height(10.dp))
                                    SpCard(Modifier.fillMaxWidth()) {
                                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                            Text(t("Dateien", "Files"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                            if (!fileState.editable) {
                                                Text(t("Die Dateien können hier nicht geändert werden.", "Files cannot be changed here."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                                fileState.files.forEach { Text("${it.name} (${it.size} B)", color = sp.text1) }
                                            } else {
                                                val blocked = writing || loading || uncertain || changed
                                                if (fileState.files.isEmpty() && pending.isEmpty()) Text(t("Noch keine Dateien.", "No files yet."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                                fileState.files.forEach { file ->
                                                    val gone = file.name in removed || file.name in pending.map { it.name }
                                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                                        Text("${file.name} (${file.size} B)" + if (gone) t(" · wird entfernt", " · will be removed") else "", Modifier.weight(1f), color = if (gone) sp.text3 else sp.text1)
                                                        TextButton(enabled = !blocked, onClick = { removed = if (file.name in removed) removed - file.name else removed + file.name }) {
                                                            Text(if (file.name in removed) t("Behalten", "Keep") else t("Entfernen", "Remove"), color = if (file.name in removed) sp.accent else sp.cancelled)
                                                        }
                                                        TextButton(enabled = !blocked, onClick = { replaceName = file.name; replacePicker.launch(arrayOf("*/*")) }) { Text(t("Ersetzen", "Replace"), color = sp.accent) }
                                                    }
                                                }
                                                pending.forEach { file ->
                                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                                        Text("${file.name} (${file.bytes.size} B)" + t(" · neu", " · new"), Modifier.weight(1f), color = sp.accent)
                                                        TextButton(enabled = !writing, onClick = { pending = pending - file }) { Text(t("Abbrechen", "Cancel"), color = sp.text2) }
                                                    }
                                                }
                                                val dirty = removed.isNotEmpty() || pending.isNotEmpty()
                                                val keep = EduFiles.kept(fileState.files.map { it.name }, removed, pending.map { it.name })
                                                val problem = if (dirty) EduFiles.problem(keep, pending, fileState.maxFiles, fileState.maxBytes) else null
                                                problem?.let {
                                                    Banner(when (it) {
                                                        EduFiles.Problem.EMPTY -> t("Die letzte Datei kann nicht entfernt werden. Ersetze sie stattdessen.", "The last file cannot be removed. Replace it instead.")
                                                        EduFiles.Problem.TOO_MANY -> t("Zu viele Dateien (höchstens ${fileState.maxFiles}).", "Too many files (at most ${fileState.maxFiles}).")
                                                        EduFiles.Problem.TOO_LARGE -> t("Eine Datei ist zu groß.", "A file is too large.")
                                                        EduFiles.Problem.INVALID -> t("Ungültiger Dateiname oder leere Datei.", "Invalid file name or empty file.")
                                                    }, error = true)
                                                }
                                                if (filesNote.isNotBlank()) Banner(filesNote, error = true)
                                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                                    SoftButton(t("Dateien hinzufügen", "Add files"), { replaceName = null; addPicker.launch(arrayOf("*/*")) }, enabled = !blocked, icon = Ico.upload)
                                                    if (dirty) SoftButton(t("Verwerfen", "Discard"), { removed = emptySet(); pending = emptyList(); filesNote = "" }, enabled = !writing, contentColor = sp.cancelled)
                                                }
                                                if (dirty) PrimaryButton(t("Dateien speichern", "Save files"), { confirmFiles = true }, enabled = problem == null && !blocked)
                                                if (confirmFiles) SpDialog(
                                                    onDismissRequest = { confirmFiles = false }, title = { Text(t("Dateien speichern", "Save files")) },
                                                    text = { Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                                        Text(t("Diese Dateien werden als Entwurf auf Eduvidual gespeichert. Es wird noch nichts abgegeben:", "These files are saved as a draft on Eduvidual. Nothing is handed in yet:"))
                                                        (keep + pending.map { it.name }).forEach { Text("• $it", fontWeight = FontWeight.Medium) }
                                                    } },
                                                    confirmButton = { TextButton(onClick = {
                                                        confirmFiles = false; writing = true; message = ""
                                                        val send = pending
                                                        scope.launch {
                                                            try {
                                                                repository.eduSetFiles(page.courseId, page.id, keep, send)
                                                                pending = emptyList(); removed = emptySet(); filesNote = ""
                                                                message = t("Dateien als Entwurf auf Eduvidual gespeichert. Noch nicht abgegeben.", "Files saved as a draft on Eduvidual. Not handed in yet.")
                                                                refresh++
                                                            }
                                                            catch (cancelled: CancellationException) { throw cancelled }
                                                            catch (_: EduWriteUncertain) { uncertain = true; message = t("Ergebnis unklar. Prüfe den Abgabestatus auf Eduvidual, bevor du es erneut versuchst.", "Outcome unknown. Check the submission on Eduvidual before trying again.") }
                                                            catch (_: Exception) { message = t("Dateien konnten nicht gespeichert werden. Bitte aktualisieren.", "Could not save the files. Please refresh.") }
                                                            finally { writing = false }
                                                        }
                                                    }) { Text(t("Speichern", "Save"), color = sp.accent, fontWeight = FontWeight.SemiBold) } },
                                                    dismissButton = { TextButton(onClick = { confirmFiles = false }) { Text(t("Abbrechen", "Cancel"), color = sp.text2) } },
                                                )
                                            }
                                        }
                                    }
                                }
                                val readable = !edit.statement || plain(edit.statementText).isNotBlank()
                                if (edit.drafts && edit.canSubmit) {
                                    Spacer(Modifier.height(10.dp))
                                    if (!readable) Banner(t("Die Eigenständigkeitserklärung der Schule konnte nicht geladen werden.", "Could not load the school's submission statement."), error = true)
                                    PrimaryButton(t("Zur Bewertung einreichen", "Submit for grading"), { accepted = false; confirm = true }, enabled = readable && !changed && !filesDirty && !writing && !loading && !uncertain)
                                }
                            }
                            if (edit == null && cache != null && !loading) {
                                Spacer(Modifier.height(10.dp))
                                SpCard(Modifier.fillMaxWidth()) {
                                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                        OutlinedTextField(
                                            value = draftText,
                                            onValueChange = { draftText = it.take(12000); cache.saveLocalDraft(page.id, draftText) },
                                            modifier = Modifier.fillMaxWidth(),
                                            label = { Text(t("Lokaler Entwurf", "Local draft")) },
                                            minLines = 4,
                                            shape = RoundedCornerShape(14.dp),
                                            colors = spFieldColors(),
                                        )
                                        Text(t("Nur auf diesem Gerät gespeichert. Er wird nie automatisch abgegeben.", "Saved on this device only. It is never submitted automatically."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                    }
                                }
                            } else if (localDraft?.isNotBlank() == true && initialized && draftText == localDraft) {
                                Spacer(Modifier.height(8.dp))
                                Banner(t("Lokaler Entwurf wiederhergestellt.", "Local draft restored."))
                            }
                            if (message.isNotBlank()) { Spacer(Modifier.height(8.dp)); Banner(message, error = uncertain) }
                            if (uncertain) SoftButton(t("Abgabestatus prüfen", "Check submission status"), { refresh++ }, enabled = !loading)
                            if (confirm && edit != null) SpDialog(
                                onDismissRequest = { confirm = false }, title = { Text(t("Abgabe bestätigen", "Confirm submission")) },
                                text = { Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Text(t("Den gespeicherten Entwurf zur Bewertung einreichen?", "Submit the saved draft for grading?"))
                                    if (edit.statement) {
                                        Text(plain(edit.statementText), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Checkbox(
                                                checked = accepted,
                                                onCheckedChange = { accepted = it },
                                                colors = CheckboxDefaults.colors(checkedColor = sp.accent, checkmarkColor = sp.onAccent, uncheckedColor = sp.text3),
                                            )
                                            Text(t("Ich akzeptiere diese Erklärung.", "I accept this statement."))
                                        }
                                    }
                                } },
                                confirmButton = { TextButton(enabled = !edit.statement || accepted, onClick = {
                                    confirm = false; writing = true; message = ""
                                    scope.launch {
                                        try { repository.eduWrite(page.courseId, page.id, null, edit.statementText.takeIf { accepted }); message = t("Abgabe auf Eduvidual bestätigt.", "Submission confirmed on Eduvidual."); refresh++ }
                                        catch (cancelled: CancellationException) { throw cancelled }
                                        catch (_: EduWriteUncertain) { uncertain = true; message = t("Ergebnis unklar. Prüfe den Abgabestatus auf Eduvidual, bevor du es erneut versuchst.", "Outcome unknown. Check the submission on Eduvidual before trying again.") }
                                        catch (_: Exception) { message = t("Einreichen nicht möglich. Bitte aktualisieren.", "Cannot submit. Please refresh.") }
                                        finally { writing = false }
                                    }
                                }) { Text(t("Einreichen", "Submit"), color = if (!edit.statement || accepted) sp.accent else sp.text3, fontWeight = FontWeight.SemiBold) } },
                                dismissButton = { TextButton(onClick = { confirm = false }) { Text(t("Abbrechen", "Cancel"), color = sp.text2) } },
                            )
                        }
                    } else if (page.list == null) {
                        val categories = listOf(EduvidualList.ASSIGNMENTS, EduvidualList.FORUMS, EduvidualList.QUIZZES, EduvidualList.GRADES, EduvidualList.MATERIALS)
                        items(categories) { category ->
                            val title = category.label(english)
                            val icon = when (category) {
                                EduvidualList.ASSIGNMENTS -> Ico.homework
                                EduvidualList.FORUMS -> Ico.forum
                                EduvidualList.QUIZZES -> Ico.quiz
                                EduvidualList.GRADES -> Ico.grades
                                EduvidualList.MATERIALS -> Ico.file
                                else -> Ico.edu
                            }
                            SpCard(Modifier.fillMaxWidth(), onClick = { push(EduvidualPage(title, page.id, category)) }) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                    IconBadge(icon, sp.accent, 42.dp)
                                    Text(title, Modifier.weight(1f), style = MaterialTheme.typography.titleMedium, color = sp.text1)
                                    Icon(Ico.next, null, tint = sp.text3)
                                }
                            }
                        }
                    }
                    if (page.list != null || page.assignment != null) {
                        item {
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                if (stale) loadedAt?.let { SavedAt(it, english) }
                                when (failure) {
                                    DetailFailure.UNAVAILABLE -> Banner(t("Diese Funktion ist für dein Eduvidual-Konto nicht verfügbar.", "This feature is unavailable for your Eduvidual account."), error = true)
                                    DetailFailure.LOADING -> Banner(t("Eduvidual-Daten konnten nicht geladen werden.", "Could not load Eduvidual data."), error = true)
                                    null -> Unit
                                }
                                if (failure != null && loadedAt == null) Text(t("Diese Daten wurden noch nie geladen.", "This data has never been loaded."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                            }
                        }
                    }
                    if (socialMessage.isNotEmpty()) item { Banner(socialMessage, error = socialFailed) }
                    if (page.list == EduvidualList.ATTEMPTS) EduvidualActivities.quizUrl(page.quizModule)?.let { url ->
                        item {
                            var unavailable by remember { mutableStateOf(false) }
                            SpCard(Modifier.fillMaxWidth()) {
                                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    PrimaryButton(t("Test im Browser starten", "Start quiz in browser"), {
                                        unavailable = try { context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url))); false }
                                        catch (_: android.content.ActivityNotFoundException) { true }
                                    })
                                    Text(t("Tests werden auf Eduvidual im Browser bearbeitet.", "Quizzes are taken in the browser on Eduvidual."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                    if (unavailable) Banner(t("Kein Browser gefunden.", "No browser found."), error = true)
                                }
                            }
                        }
                    }
                    if (page.list == EduvidualList.DISCUSSIONS && !loading && !stale && page.id in actionIds) {
                        item {
                            PrimaryButton(
                                t("Neue Diskussion", "New discussion"),
                                { socialMessage = ""; forumDraft = EduForumDraft(EduSocialAction.TOPIC, page.id) },
                                enabled = !writing && page.id !in unknownIds,
                            )
                        }
                    }
                    val data = rows
                    val list = page.list
                    if (data != null && list != null) {
                        if (data.isEmpty()) item { EmptyStateCard(Ico.edu, t("Keine Einträge gefunden", "No entries found")) }
                        items(data, key = { it.id }) { row ->
                            val target = when (list) {
                                EduvidualList.ASSIGNMENTS -> EduvidualPage(row.title, row.id, assignment = row, courseId = page.id)
                                EduvidualList.FORUMS -> EduvidualPage(row.title, row.id, EduvidualList.DISCUSSIONS, courseId = page.id)
                                EduvidualList.DISCUSSIONS -> EduvidualPage(row.title, row.id, EduvidualList.POSTS)
                                EduvidualList.QUIZZES -> EduvidualPage(row.title, row.id, EduvidualList.ATTEMPTS, quizModule = row.module)
                                else -> null
                            }
                            if (target == null) {
                                SpCard(Modifier.fillMaxWidth()) {
                                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                        Details(row, list, english)
                                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                            if (list == EduvidualList.MATERIALS) EduvidualActivities.moduleUrl(row.state, row.module)?.let { url ->
                                                SoftButton(t("Öffnen", "Open"), { runCatching { context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url))) } })
                                            }
                                            if (list == EduvidualList.MATERIALS && !loading && !stale && EduFiles.canDownload(row.fileUrl, row.size)) {
                                                SoftButton(t("Herunterladen", "Download"), { saveNote = ""; saving = row; savePicker.launch(EduFiles.saveName(row.fileName)) })
                                            }
                                            if (!loading && !stale && row.id in actionIds) {
                                                when (list) {
                                                    EduvidualList.POSTS -> SoftButton(t("Antworten", "Reply"), {
                                                        val original = plain(row.title)
                                                        val subject = if (original.startsWith("Re:", ignoreCase = true)) original else "Re: $original"
                                                        socialMessage = ""
                                                        forumDraft = EduForumDraft(EduSocialAction.REPLY, row.id, subject.take(255))
                                                    }, enabled = !writing && row.id !in unknownIds)
                                                    EduvidualList.NOTIFICATIONS -> SoftButton(t("Als gelesen", "Mark read"), { sendSocial(EduSocialAction.READ, row.id) }, enabled = !writing && row.id !in unknownIds)
                                                    else -> Unit
                                                }
                                            }
                                        }
                                        if (list == EduvidualList.MATERIALS && saveNote.isNotEmpty()) Text(saveNote, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                    }
                                }
                            } else {
                                SpCard(Modifier.fillMaxWidth(), onClick = { push(target) }) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) { Details(row, list, english) }
                                        Icon(Ico.next, null, tint = sp.text3)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        forumDraft?.let { draft ->
            SpDialog(
                onDismissRequest = { if (!writing) forumDraft = null },
                title = { Text(if (draft.action == EduSocialAction.TOPIC) t("Neue Diskussion", "New discussion") else t("Antwort schreiben", "Write a reply")) },
                text = {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        SpField(draft.subject, { forumDraft = draft.copy(subject = it) }, t("Betreff", "Subject"), enabled = !writing)
                        OutlinedTextField(
                            value = draft.text,
                            onValueChange = { forumDraft = draft.copy(text = it) },
                            modifier = Modifier.fillMaxWidth(),
                            label = { Text(t("Nachricht", "Message")) },
                            minLines = 4,
                            enabled = !writing,
                            shape = RoundedCornerShape(14.dp),
                            colors = spFieldColors(),
                        )
                        if (socialFailed && socialMessage.isNotEmpty()) Banner(socialMessage, error = true)
                    }
                },
                confirmButton = {
                    val canPost = !writing && !loading && !stale && draft.id in actionIds && draft.id !in unknownIds &&
                        draft.subject.isNotBlank() && draft.subject.trim().length <= 255 && draft.text.isNotBlank() && draft.text.length <= 12000
                    TextButton(
                        onClick = { sendSocial(draft.action, draft.id, draft.subject, draft.text) },
                        enabled = canPost,
                    ) {
                        Text(
                            if (draft.action == EduSocialAction.TOPIC) t("Diskussion starten", "Start discussion") else t("Antwort veröffentlichen", "Post reply"),
                            color = if (canPost) sp.accent else sp.text3,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                },
                dismissButton = { TextButton(onClick = { forumDraft = null }, enabled = !writing) { Text(t("Schließen", "Close"), color = sp.text2) } },
            )
        }
    }
}

private enum class DetailFailure { UNAVAILABLE, LOADING }

@Composable
private fun SavedAt(at: Instant, english: Boolean) {
    val date = eduvidualDate(at, english)
    Banner(if (english) "Saved data · $date" else "Gespeicherte Daten · $date")
}

@Composable
private fun Details(row: EduvidualItem, list: EduvidualList, english: Boolean, title: Boolean = true) {
    fun t(de: String, en: String) = if (english) en else de
    if (title) {
        val name = if (list == EduvidualList.ATTEMPTS) t("Versuch ${row.title}", "Attempt ${row.title}") else row.title
        Text(plain(name.ifBlank { t("Ohne Titel", "Untitled") }), style = MaterialTheme.typography.titleMedium, color = sp.text1)
    }
    if (row.author.isNotBlank()) Text(row.author, style = MaterialTheme.typography.bodySmall, color = sp.text2)
    row.at?.let {
        val formatted = eduvidualDate(it, english)
        val date = when (list) {
            EduvidualList.ASSIGNMENTS -> t("Fällig · $formatted", "Due · $formatted")
            EduvidualList.QUIZZES -> t("Endet · $formatted", "Closes · $formatted")
            else -> formatted
        }
        Text(date, style = MaterialTheme.typography.bodySmall, color = sp.text2)
    }
    if (row.state.isNotBlank() && list != EduvidualList.MATERIALS) {
        val (label, color) = when (row.state) {
            "read" -> t("Gelesen", "Read") to sp.text3
            "unread" -> t("Ungelesen", "Unread") to sp.accent
            "finished" -> t("Abgeschlossen", "Finished") to sp.success
            "inprogress" -> t("In Bearbeitung", "In progress") to sp.roomChange
            "overdue" -> t("Überfällig", "Overdue") to sp.cancelled
            "abandoned" -> t("Abgebrochen", "Abandoned") to sp.cancelled
            else -> row.state to sp.text2
        }
        StatusPill(label, color)
    }
    if (row.grade.isNotBlank()) Text(plain(row.grade), fontWeight = FontWeight.SemiBold, color = sp.accent)
    if (row.description.isNotBlank()) Text(plain(row.description), style = MaterialTheme.typography.bodySmall, color = sp.text2)
    for (file in row.files) Text(file, style = MaterialTheme.typography.bodySmall, color = sp.text3)
}

private fun EduvidualList.label(english: Boolean) = when (this) {
    EduvidualList.ASSIGNMENTS -> if (english) "Assignments" else "Aufgaben"
    EduvidualList.FORUMS -> if (english) "Forums" else "Foren"
    EduvidualList.QUIZZES -> if (english) "Quizzes" else "Tests"
    EduvidualList.GRADES -> if (english) "Grades" else "Noten"
    EduvidualList.MATERIALS -> if (english) "Materials" else "Unterlagen"
    else -> error("Not a course category")
}

private fun plain(html: String) = HtmlCompat.fromHtml(html, HtmlCompat.FROM_HTML_MODE_COMPACT).toString().trim()

private fun eduvidualDate(at: Instant, english: Boolean) =
    DateTimeFormatter.ofLocalizedDateTime(FormatStyle.SHORT)
        .withLocale(if (english) Locale.UK else Locale.GERMANY)
        .withZone(ZoneId.systemDefault())
        .format(at)

/** Reads a picked document (at most [maxBytes]); null when empty, too large or unreadable. A replacement keeps the old file's name. */
private fun readPicked(context: android.content.Context, uri: android.net.Uri, rename: String?, maxBytes: Int): EduFileAdd? = runCatching {
    val resolver = context.contentResolver
    val shown = resolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
    val name = rename ?: EduFiles.cleanName(shown ?: uri.lastPathSegment.orEmpty())
    val out = java.io.ByteArrayOutputStream()
    resolver.openInputStream(uri)!!.use { input ->
        val buffer = ByteArray(16 * 1024)
        while (out.size() <= maxBytes) { val n = input.read(buffer); if (n < 0) break; out.write(buffer, 0, n) }
    }
    if (out.size() == 0 || out.size() > maxBytes || !EduFiles.validName(name)) null else EduFileAdd(name, out.toByteArray())
}.getOrNull()
