package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/** Nicht gesendete Nachricht; Anhänge gehören nicht dazu, die Dateien bleiben beim Benutzer. */
internal data class MessageDraft(val subject: String = "", val content: String = "", val recipients: List<Pair<Long, String>> = emptyList()) {
    val empty get() = subject.isBlank() && content.isBlank() && recipients.isEmpty()
    fun json(): String? = if (empty) null else JSONObject().put("subject", subject).put("content", content)
        .put("recipients", JSONArray(recipients.map { JSONObject().put("id", it.first).put("name", it.second) })).toString()
    companion object {
        fun parse(json: String?): MessageDraft = runCatching { JSONObject(json!!) }.getOrNull()
            ?.let { MessageDraft(it.optString("subject"), it.optString("content"), it.opt("recipients").objects().map { r -> r.num("id") to r.str("name") }.filter { r -> r.first > 0 }) } ?: MessageDraft()
    }
}

/** Neue Nachricht oder, mit [reply], eine Antwort. Gesendet wird nur nach Bestätigung und nie von selbst noch einmal. */
@Composable
internal fun MessageComposeScreen(hub: SchoolHub, session: SchoolSession, permissions: UntisExtras.Permissions?, reply: NativeMessages.Row?, text: Copy, onClose: (sent: Boolean) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val drafts = remember(session) { hub.messageDrafts(session) }
    val key = if (reply == null) "message:new" else "message:reply:${reply.id}"
    var draft by remember(key) { mutableStateOf(MessageDraft.parse(drafts.load(key))) }
    var files by remember(key) { mutableStateOf(emptyList<EduFileAdd>()) }
    var picking by remember { mutableStateOf(false) }
    var asking by remember { mutableStateOf(false) }
    var uncertain by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf("") }
    val sending = key in hub.sending
    // Nach dem Senden, auch wenn es vor dem Drehen begann: ohne Erfolg steht der Entwurf wieder da.
    LaunchedEffect(sending) { if (!sending) draft = MessageDraft.parse(drafts.load(key)) }
    fun change(next: MessageDraft) { draft = next; drafts.keep(key, next.json()) }

    val maxBytes = (permissions?.maxFileSize ?: 0).coerceAtMost(EduFiles.MATERIAL_MAX_BYTES).toInt()
    val maxCount = permissions?.maxFileCount ?: 0
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        scope.launch {
            val picked = withContext(Dispatchers.IO) { uris.map { readPicked(context, it, null, maxBytes) } }
            val next = files + picked.filterNotNull().filter { new -> files.none { it.name == new.name } }
            message = when {
                next.size > maxCount -> text("Höchstens $maxCount Dateien.", "At most $maxCount files.")
                picked.any { it == null } -> text("Eine Datei war leer, zu groß oder nicht lesbar (höchstens ${maxBytes / 1024 / 1024} MB).", "A file was empty, too large or unreadable (at most ${maxBytes / 1024 / 1024} MB).")
                else -> ""
            }
            files = next.take(maxCount)
        }
    }
    val people = reply?.sender ?: draft.recipients.joinToString(", ") { it.second }
    val ready = draft.content.isNotBlank() && (reply != null || draft.subject.isNotBlank() && draft.recipients.isNotEmpty())

    fun send() {
        message = ""
        val sent = draft
        hub.send(key) {
            try {
                val content = sent.content.trim()
                val body = if (reply != null) UntisExtras.replyBody(reply.subject, content) else UntisExtras.sendBody(sent.subject.trim(), content, sent.recipients.map { it.first })
                session.store.request { session.repository.untisPost(if (reply != null) UntisExtras.replyPath(reply.id) else UntisExtras.SEND_PATH, body, files) }
                drafts.keep(key, null)
                onClose(true)
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: EduWriteUncertain) {
                uncertain = true
                message = text("Unklar, ob es angekommen ist. Sieh unter „Gesendet“ oder in WebUntis nach, bevor du noch einmal sendest. Der Text bleibt gespeichert.", "Unclear whether it arrived. Check “Sent” or WebUntis before sending again. Your text stays saved.")
                if (permissions?.showSent == true) session.untisResource(UntisResource.sent, afterWrite = true)
                if (reply != null) session.message(reply.id, force = true)
            } catch (_: SchoolForbidden) { message = text("Von deiner Schule nicht freigegeben. Der Text bleibt gespeichert.", "Not enabled by your school. Your text stays saved.") }
            catch (_: Exception) { message = text("Nicht gesendet. Der Text bleibt gespeichert.", "Not sent. Your text stays saved.") }
        }
    }

    if (picking) { RecipientPicker(session, draft.recipients, text, { change(draft.copy(recipients = it)) }) { picking = false }; return }
    BackHandler { if (!sending) onClose(false) }
    Column(Modifier.fillMaxSize().imePadding()) {
        ScreenHeader(if (reply == null) text("Neue Nachricht", "New message") else text("Antworten", "Reply"), reply?.let { listOf(it.sender, it.subject).filter(String::isNotBlank).joinToString(" · ") }) {
            IconButton({ onClose(false) }, enabled = !sending) { Icon(Ico.back, text("Zurück", "Back"), tint = sp.onHeader) }
        }
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(sp.page(top = 12.dp, bottom = 16.dp)).widthIn(max = 760.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (message.isNotEmpty()) Banner(message, error = true)
            if (reply == null) {
                SpCard(Modifier.fillMaxWidth(), onClick = { if (!sending) picking = true }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(if (people.isEmpty()) text("Empfänger wählen", "Choose recipients") else text("An: ", "To: ") + people, Modifier.weight(1f), color = if (people.isEmpty()) sp.text2 else sp.text1)
                        Icon(Ico.group, null, tint = sp.accent)
                    }
                }
                SpField(draft.subject, { change(draft.copy(subject = it.take(255))) }, text("Betreff", "Subject"), enabled = !sending)
            }
            OutlinedTextField(draft.content, { change(draft.copy(content = it.take(12_000))) }, Modifier.fillMaxWidth(), label = { Text(text("Nachricht", "Message")) }, minLines = 6, enabled = !sending, shape = sp.controlShape, colors = spFieldColors())
            files.forEach { file ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("${file.name} (${(file.bytes.size + 1023) / 1024} KB)", Modifier.weight(1f), color = sp.text1)
                    TextButton({ files = files - file }, enabled = !sending) { Text(text("Entfernen", "Remove"), color = sp.cancelled) }
                }
            }
            if (permissions?.canAttach == true) SoftButton(text("Dateien anhängen", "Attach files"), { picker.launch(arrayOf("*/*")) }, enabled = !sending && files.size < maxCount, icon = Ico.upload)
            PrimaryButton(if (sending) text("Wird gesendet …", "Sending …") else text("Senden", "Send"), { asking = true }, enabled = ready && !sending, icon = Ico.send)
            Text(text("Der Text bleibt auf diesem Gerät gespeichert, bis du ihn sendest oder löschst.", "The text stays saved on this device until you send or delete it."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
        }
    }
    if (asking) SendDialog(text, text("Nachricht senden?", "Send message?"),
        (if (uncertain) text("Die letzte Nachricht kam vielleicht schon an. ", "The last message may already have arrived. ") else "") + text("An $people über WebUntis senden?", "Send to $people via WebUntis?") +
            if (files.isEmpty()) "" else "\n" + files.joinToString("\n") { "• ${it.name}" },
        text("Senden", "Send"), { asking = false }) { asking = false; send() }
}

@Composable
private fun RecipientPicker(session: SchoolSession, chosen: List<Pair<Long, String>>, text: Copy, onChange: (List<Pair<Long, String>>) -> Unit, onDone: () -> Unit) {
    var query by remember { mutableStateOf("") }
    var refresh by remember { mutableIntStateOf(0) }
    LaunchedEffect(refresh) { session.untisResource(UntisResource.recipients, force = refresh > 0) }
    val all = rememberLoaded(session.store, session.scope, UntisResource.recipients.key) { UntisExtras.recipients(org.json.JSONTokener(it).nextValue()) }
    BackHandler(onBack = onDone)
    Column(Modifier.fillMaxSize().imePadding()) {
        ScreenHeader(text("Empfänger", "Recipients"), if (chosen.isEmpty()) null else text("${chosen.size} ausgewählt", "${chosen.size} selected")) {
            IconButton({ refresh++ }) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = sp.onHeader) }
            IconButton(onDone) { Icon(Ico.check, text("Fertig", "Done"), tint = sp.onHeader) }
        }
        Box(Modifier.padding(sp.page(top = 8.dp, bottom = 4.dp))) { SpField(query, { query = it }, text("Suchen", "Search")) }
        val rows = remember(all.value, query) { all.value.orEmpty().distinctBy { it.userId }.filter { it.name.contains(query.trim(), true) || it.detail.contains(query.trim(), true) } }
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), contentPadding = sp.page(top = 4.dp, bottom = 24.dp)) {
            all.hint(text)?.let { item { Text(it, color = sp.text2) } }
            if (all.value != null && rows.isEmpty()) item { Text(text("Niemand gefunden.", "Nobody found."), color = sp.text2) }
            items(rows, key = { it.userId }) { person ->
                val on = chosen.any { it.first == person.userId }
                Row(Modifier.fillMaxWidth().toggleable(on, role = Role.Checkbox) { add -> onChange(if (add) chosen + (person.userId to person.name) else chosen.filter { it.first != person.userId }) }.heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Checkbox(on, null, colors = CheckboxDefaults.colors(checkedColor = sp.accent, checkmarkColor = sp.onAccent, uncheckedColor = sp.text2))
                    Column(Modifier.weight(1f)) {
                        Text(person.name, color = sp.text1)
                        if (person.detail.isNotEmpty()) Text(person.detail, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    }
                }
            }
        }
    }
}
