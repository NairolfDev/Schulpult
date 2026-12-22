package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File

/** Kopf mit Zurück, Aktualisieren und Browser für alle Seiten eines Kurses. */
@Composable
internal fun EduFrame(title: String, subtitle: String?, text: Copy, link: String, onBack: () -> Unit, onRefresh: (() -> Unit)?, content: @Composable ColumnScope.() -> Unit) {
    val context = LocalContext.current
    var noBrowser by remember { mutableStateOf(false) }
    BackHandler(onBack = onBack)
    Column(Modifier.fillMaxSize()) {
        ScreenHeader(title, subtitle) {
            IconButton(onBack) { Icon(Ico.back, text("Zurück", "Back"), tint = sp.onHeader) }
            if (onRefresh != null) IconButton(onRefresh) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = sp.onHeader) }
            if (link.isNotEmpty()) IconButton({ noBrowser = !openWeb(context, link) }) { Icon(Ico.openInNew, text("Im Browser öffnen", "Open in browser"), tint = sp.onHeader) }
        }
        if (noBrowser) Banner(text("Kein Browser gefunden.", "No browser found."), error = true, modifier = Modifier.padding(sp.page(top = 8.dp, bottom = 4.dp)))
        content()
    }
}

/** Lädt [what] im Hintergrund und zeigt sofort den gespeicherten Stand. */
@Composable
internal fun <T> rememberEdu(session: SchoolSession, edu: EduvidualCache.Scope, what: EduResource, refresh: Int, read: (JSONObject) -> T): Loaded<T> {
    LaunchedEffect(edu, what.key, refresh) { session.eduResource(edu, what, force = refresh > 0) }
    return rememberLoaded(session.store, edu.scope, edu.key(what.key)) { read(JSONObject(it)) }
}

@Composable
internal fun ActivityScreen(hub: SchoolHub, session: SchoolSession, edu: EduvidualCache.Scope, view: EduView.Activity, text: Copy, onBack: () -> Unit) {
    val item = view.item
    var refresh by remember { mutableIntStateOf(0) }
    var chapter by remember { mutableIntStateOf(0) }
    val fill = Modifier.fillMaxSize()
    @Composable
    fun hint(value: String?) { if (value != null) Text(value, Modifier.padding(sp.page(top = 16.dp)), color = sp.text2) }
    when (item.opens) {
        Opens.TEXT -> EduFrame(item.title, null, text, "", onBack, null) { HtmlPage(hub, session, item.html, text, fill) }
        Opens.PAGE -> {
            val page = rememberEdu(session, edu, EduResource.page(view.course), refresh) { EduCourse.page(it, item) }
            EduFrame(item.title, standText(page.at, text), text, item.link, onBack, { refresh++ }) {
                hint(page.hint(text))
                page.value?.takeUnless { page.forbidden }?.let { HtmlPage(hub, session, it.html, text, fill) }
            }
        }
        Opens.BOOK -> {
            val file = item.files.getOrNull(chapter)
            LaunchedEffect(file, refresh) { file?.let { session.eduChapter(edu, it, force = refresh > 0) } }
            val html = file?.let { rememberLoaded(session.store, edu.scope, session.chapterKey(edu, it)) { json -> JSONObject(json).getString("html") } }
            var contents by remember { mutableStateOf(false) }
            EduFrame(item.title, file?.title, text, item.link, onBack, { refresh++ }) {
                if (file == null) Box(Modifier.padding(sp.page(top = 12.dp))) { EmptyStateCard(Ico.edu, text("Dieses Buch hat keine sichtbaren Kapitel", "This book has no visible chapters")) }
                hint(html?.hint(text))
                html?.value?.let { HtmlPage(hub, session, it, text, Modifier.weight(1f).fillMaxWidth(), base = file.fileUrl) } ?: Spacer(Modifier.weight(1f))
                if (file != null) Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    SoftButton(text("Zurück", "Previous"), { chapter-- }, enabled = chapter > 0)
                    SoftButton("${chapter + 1} / ${item.files.size}", { contents = true }, Modifier.weight(1f))
                    SoftButton(text("Weiter", "Next"), { chapter++ }, enabled = chapter < item.files.lastIndex)
                }
            }
            if (contents) SpDialog({ contents = false }, { Text(text("Kapitel", "Chapters")) }, {
                LazyColumn(Modifier.heightIn(max = 420.dp)) {
                    items(item.files.size) { i -> TextButton({ chapter = i; contents = false }) { Text(item.files[i].title, color = if (i == chapter) sp.accent else sp.text1, fontWeight = if (i == chapter) FontWeight.Bold else null) } }
                }
            }, { TextButton({ contents = false }) { Text(text("Schließen", "Close"), color = sp.accent) } })
        }
        Opens.GLOSSARY, Opens.WIKI -> {
            val glossary = item.opens == Opens.GLOSSARY
            val rows = rememberEdu(session, edu, if (glossary) EduResource.glossary(item.instance) else EduResource.wiki(item.instance), refresh) { if (glossary) EduCourse.glossary(it) else EduCourse.wiki(it) }
            var open by remember { mutableStateOf<EduCourse.Text?>(null) }
            var query by remember { mutableStateOf("") }
            val shown = open
            if (shown != null) EduFrame(shown.title, item.title, text, item.link, { open = null }, null) { HtmlPage(hub, session, shown.html, text, fill) }
            else EduFrame(item.title, standText(rows.at, text), text, item.link, onBack, { refresh++ }) {
                LazyColumn(fill, contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    rows.hint(text)?.let { item { Text(it, color = sp.text2) } }
                    val all = rows.value.orEmpty().takeUnless { rows.forbidden }.orEmpty()
                    if (rows.value != null && all.isEmpty() && !rows.forbidden) item { EmptyStateCard(Ico.edu, text("Noch keine Einträge", "No entries yet")) }
                    if (all.size > 12) item { SpField(query, { query = it }, text("Suchen", "Search")) }
                    items(all.filter { it.title.contains(query.trim(), true) }) { row ->
                        SpCard(Modifier.fillMaxWidth(), onClick = { open = row }) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Text(row.title.ifBlank { text("Ohne Titel", "Untitled") }, style = MaterialTheme.typography.titleMedium, color = sp.text1)
                                    val start = remember(row) { EduCourse.plain(row.html).take(160) }
                                    if (glossary && start.isNotEmpty()) Text(start, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 3)
                                }
                                Icon(Ico.next, null, tint = sp.text2)
                            }
                        }
                    }
                }
            }
        }
        Opens.CHOICE -> ChoiceView(hub, session, edu, item, text, onBack)
        Opens.FEEDBACK -> FeedbackView(session, edu, item, text, onBack)
        else -> FilesView(hub, session, item, text, onBack)
    }
}

@Composable
private fun ChoiceView(hub: SchoolHub, session: SchoolSession, edu: EduvidualCache.Scope, item: CourseItem, text: Copy, onBack: () -> Unit) {
    val context = LocalContext.current
    var refresh by remember { mutableIntStateOf(0) }
    val options = rememberEdu(session, edu, EduResource.choice(item.instance), refresh, EduCourse::choice)
    val results = rememberEdu(session, edu, EduResource.choiceResults(item.instance), refresh, EduCourse::choiceResults)
    var picked by remember { mutableStateOf<EduCourse.Option?>(null) }
    var asking by remember { mutableStateOf(false) }
    val sending = "vote:${item.id}" in hub.sending
    var message by remember { mutableStateOf<Pair<String, Boolean>?>(null) }
    fun vote(option: EduCourse.Option) {
        message = null
        hub.send("vote:${item.id}") {
            message = try {
                session.store.request { session.repository.eduPost(EduResource.VOTE, mapOf("choiceid" to "${item.instance}", "responses[0]" to "${option.id}")) }
                text("Abgestimmt: ${option.text}", "Voted: ${option.text}") to false
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: EduWriteUncertain) { text("Unklar, ob es angekommen ist. Unten steht der Stand am Server, sobald er geladen ist.", "Unclear whether it arrived. The state on the server is shown below once loaded.") to true }
            catch (_: SchoolForbidden) { text("Die Abstimmung ist nicht freigegeben.", "Voting is not enabled.") to true }
            catch (e: MoodleError) { EduCourse.plain(e.detail).ifEmpty { text("Nicht angenommen.", "Not accepted.") } to true }
            catch (_: Exception) { text("Nicht gesendet. Prüfe deine Verbindung.", "Not sent. Check your connection.") to true }
            session.eduResource(edu, EduResource.choice(item.instance), afterWrite = true)
            session.eduResource(edu, EduResource.choiceResults(item.instance), afterWrite = true)
            picked = null
        }
    }
    EduFrame(item.title, standText(options.at, text), text, item.link, onBack, { refresh++ }) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item { HtmlText(item.html) }
            message?.let { (value, error) -> item { Banner(value, error = error) } }
            options.hint(text)?.let { item { Text(it, color = sp.text2) } }
            val rows = options.value.takeUnless { options.forbidden }.orEmpty()
            // ponytail: Mehrfachauswahl nur im Browser; ob sie erlaubt ist, steht nicht in dieser Antwort.
            val several = rows.count { it.checked } > 1
            items(rows, key = { it.id }) { option ->
                val selected = (picked?.id ?: rows.firstOrNull { it.checked }?.id) == option.id || several && option.checked
                SpCard(Modifier.fillMaxWidth(), border = if (selected) sp.accent else sp.border) {
                    Row(Modifier.fillMaxWidth().selectable(selected, enabled = option.open && !several && !sending, role = Role.RadioButton) { picked = option }.heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
                        RadioButton(selected, null, enabled = option.open, colors = RadioButtonDefaults.colors(selectedColor = sp.accent, unselectedColor = sp.text2))
                        Text(option.text, Modifier.padding(start = 12.dp).weight(1f), color = if (option.open) sp.text1 else sp.text2)
                        if (!option.open) Text(text("Voll oder geschlossen", "Full or closed"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    }
                }
            }
            if (several) item { SoftButton(text("Mehrere Antworten: im Browser ändern", "Several answers: change in browser"), { openWeb(context, item.link) }, icon = Ico.openInNew) }
            else if (rows.any { it.open } && session.eduAllows(edu, EduResource.VOTE)) item { PrimaryButton(if (sending) text("Wird gesendet …", "Sending …") else text("Abstimmen", "Vote"), { asking = true }, enabled = picked != null && !sending) }
            val counts = results.value.takeUnless { results.forbidden }.orEmpty()
            if (counts.isNotEmpty()) {
                item { SectionLabel(text("Ergebnis", "Results")) }
                val total = counts.sumOf { it.second }.coerceAtLeast(1)
                items(counts) { (name, count) ->
                    Column {
                        Row { Text(name, Modifier.weight(1f), color = sp.text1); Text("$count", color = sp.text1, fontWeight = FontWeight.SemiBold) }
                        LinearProgressIndicator({ count.toFloat() / total }, Modifier.fillMaxWidth().padding(top = 4.dp), color = sp.accent, trackColor = sp.nested, drawStopIndicator = {})
                    }
                }
            }
        }
    }
    val choice = picked
    if (asking && choice != null) SendDialog(text, text("Abstimmen?", "Vote?"), text("„${choice.text}“ für „${item.title}“ an Eduvidual senden?", "Send “${choice.text}” for “${item.title}” to Eduvidual?"), text("Abstimmen", "Vote"), { asking = false }) { asking = false; vote(choice) }
}

/** Rückfrage vor jedem Senden; nennt immer Ziel und Inhalt. */
@Composable
internal fun SendDialog(text: Copy, title: String, body: String, action: String, onDismiss: () -> Unit, onSend: () -> Unit) = SpDialog(
    onDismiss, { Text(title) }, { Text(body) },
    { TextButton(onSend) { Text(action, color = sp.accent, fontWeight = FontWeight.SemiBold) } },
    { TextButton(onDismiss) { Text(text("Abbrechen", "Cancel"), color = sp.text2) } },
)

@Composable
private fun FeedbackView(session: SchoolSession, edu: EduvidualCache.Scope, item: CourseItem, text: Copy, onBack: () -> Unit) {
    val context = LocalContext.current
    var refresh by remember { mutableIntStateOf(0) }
    val info = rememberEdu(session, edu, EduResource.feedback(item.instance), refresh, EduCourse::feedback)
    val questions = rememberEdu(session, edu, EduResource.feedbackPage(item.instance), refresh, EduCourse::feedbackQuestions)
    EduFrame(item.title, standText(info.at, text), text, item.link, onBack, { refresh++ }) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item { HtmlText(item.html) }
            info.hint(text)?.let { item { Text(it, color = sp.text2) } }
            info.value?.takeUnless { info.forbidden }?.let { state ->
                item {
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        if (state.submitted) StatusPill(text("Ausgefüllt", "Completed"), sp.success)
                        StatusPill(if (state.open) text("Offen", "Open") else text("Derzeit nicht ausfüllbar", "Cannot be completed now"), if (state.open) sp.accent else sp.text2)
                        if (state.anonymous) StatusPill("Anonym".let { text(it, "Anonymous") }, sp.text2)
                    }
                }
            }
            item { SoftButton(text("Im Browser ausfüllen", "Fill in the browser"), { openWeb(context, item.link) }, icon = Ico.openInNew) }
            val rows = questions.value.takeUnless { questions.forbidden }.orEmpty()
            if (rows.isNotEmpty()) {
                item { SectionLabel(text("Fragen auf der ersten Seite", "Questions on the first page")) }
                items(rows) { Text("• $it", color = sp.text1) }
            }
        }
    }
}

/** Dateien eines Moduls; öffnen in der App oder mit einer anderen. */
@Composable
private fun FilesView(hub: SchoolHub, session: SchoolSession, item: CourseItem, text: Copy, onBack: () -> Unit) {
    var viewing by remember { mutableStateOf<File?>(null) }
    viewing?.let { FileViewer(it, text) { viewing = null }; return }
    EduFrame(item.title, null, text, item.link, onBack, null) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item { HtmlText(item.html) }
            if (item.files.isEmpty()) item { EmptyStateCard(Ico.file, text("Keine Dateien", "No files")) }
            items(item.files, key = { it.id }) { FileRow(hub, session, it, text) { file -> viewing = file } }
        }
    }
}

@Composable
internal fun FileRow(hub: SchoolHub, session: SchoolSession, file: EduvidualItem, text: Copy, onView: (File) -> Unit) = FileRow(file.fileName.ifBlank { file.title }, EduFiles.canDownload(file.fileUrl, file.size), text, onView,
    saved = remember(file) { hub.offline(session.credentials).saved(file) }) { hub.file(session, file) }

/** Eine Datei, die beim Antippen aus dem App-Speicher oder vom Server kommt. */
@Composable
internal fun FileRow(name: String, available: Boolean, text: Copy, onView: (File) -> Unit, saved: Boolean = false, load: suspend () -> File) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var note by remember { mutableStateOf("") }
    SpCard(Modifier.fillMaxWidth(), onClick = if (!available || busy) null else ({
        busy = true; note = ""
        scope.launch {
            try {
                val file = withContext(Dispatchers.IO) { load() }
                if (FileKind.of(file.name) != FileKind.OTHER) onView(file)
                else if (!openWithOtherApp(context, file)) note = text("Keine passende App gefunden.", "No matching app found.")
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: SchoolForbidden) { note = text("Von deiner Schule nicht freigegeben.", "Not enabled by your school.") }
            catch (_: Exception) { note = text("Die Datei konnte nicht geladen werden.", "The file could not be loaded.") }
            finally { busy = false }
        }
    })) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            IconBadge(Ico.file, if (available) sp.accent else sp.text2, 36.dp)
            Column(Modifier.weight(1f)) {
                Text(name, color = sp.text1, fontWeight = FontWeight.Medium)
                if (note.isNotEmpty()) Text(note, style = MaterialTheme.typography.bodySmall, color = sp.cancelled)
                else if (busy) Text(text("Wird geladen …", "Loading …"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
            }
            if (saved) Icon(Ico.checkCircle, text("Am Gerät", "On this device"), tint = sp.success) else if (available) Icon(Ico.download, null, tint = sp.text2)
        }
    }
}
