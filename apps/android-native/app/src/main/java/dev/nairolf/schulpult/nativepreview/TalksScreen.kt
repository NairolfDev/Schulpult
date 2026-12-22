package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import org.json.JSONObject

/** Direktnachrichten von Eduvidual: nur Gespräche, die es schon gibt. */
@Composable
internal fun TalksPane(session: SchoolSession, edu: EduvidualCache.Scope, text: Copy, modifier: Modifier = Modifier, onOpen: (EduCourse.Talk) -> Unit) {
    var refresh by remember { mutableIntStateOf(0) }
    val talks = rememberEdu(session, edu, EduResource.talks, refresh, EduCourse::talks)
    LazyColumn(modifier.fillMaxSize(), contentPadding = sp.page(top = 12.dp, bottom = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        talks.hint(text)?.let { item { Text(it, Modifier.padding(vertical = 8.dp), color = sp.text2) } }
        if (talks.entry.failure == LoadFailure.NETWORK && talks.value != null) item { Banner(text("Aktualisierung fehlgeschlagen.", "Refresh failed."), error = true) }
        val rows = talks.value.takeUnless { talks.forbidden }
        if (rows?.isEmpty() == true) item { EmptyStateCard(Ico.forum, text("Keine Gespräche", "No conversations"), text("Neue Gespräche beginnst du auf Eduvidual.", "Start new conversations on Eduvidual.")) }
        items(rows.orEmpty(), key = { it.id }) { talk ->
            SpCard(Modifier.fillMaxWidth(), onClick = { onOpen(talk) }) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    IconBadge(Ico.person, sp.accent, 40.dp)
                    Column(Modifier.weight(1f)) {
                        Text(talk.name.ifBlank { text("Gespräch", "Conversation") }, style = MaterialTheme.typography.titleMedium, fontWeight = if (talk.unread > 0) FontWeight.Bold else FontWeight.Medium, color = sp.text1)
                        if (talk.last.isNotBlank()) Text(talk.last, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                    if (talk.unread > 0) Badge(containerColor = sp.cancelled, contentColor = readableOn(sp.cancelled)) { Text("${talk.unread}") }
                }
            }
        }
        item { SoftButton(text("Aktualisieren", "Refresh"), { refresh++ }, icon = Ico.refresh) }
    }
}

@Composable
internal fun TalkScreen(hub: SchoolHub, session: SchoolSession, edu: EduvidualCache.Scope, talk: EduCourse.Talk, text: Copy, onBack: () -> Unit) {
    var refresh by remember { mutableIntStateOf(0) }
    val what = remember(talk.id) { EduResource.talk(talk.id) }
    val lines = rememberEdu(session, edu, what, refresh) { EduCourse.lines(it, it.num("me")) }
    val draftKey = remember(talk.id) { edu.draftKey("talk:${talk.id}") }
    var draft by remember(draftKey) { mutableStateOf(edu.unsent.load(draftKey).orEmpty()) }
    var asking by remember { mutableStateOf(false) }
    val sending = draftKey in hub.sending
    LaunchedEffect(sending) { if (!sending) draft = edu.unsent.load(draftKey).orEmpty() }
    var message by remember { mutableStateOf("") }
    val canSend = remember(edu) { session.eduAllows(edu, EduResource.SEND) }
    val name = talk.name.ifBlank { text("Gespräch", "Conversation") }

    // Erst wenn der Verlauf wirklich da ist, gilt das Gespräch als gelesen.
    LaunchedEffect(lines.at) {
        if (talk.unread == 0L || lines.value == null || lines.entry.failure != null || lines.entry.loading || !session.eduAllows(edu, EduResource.READ_TALK)) return@LaunchedEffect
        val me = session.store.peek(edu.scope, edu.key(what.key))?.let { JSONObject(it.json).num("me") } ?: return@LaunchedEffect
        try {
            session.store.request { session.repository.eduPost(EduResource.READ_TALK, mapOf("userid" to "$me", "conversationid" to "${talk.id}")) }
            session.eduResource(edu, EduResource.talks, afterWrite = true)
            session.eduResource(edu, EduResource.unreadTalks, afterWrite = true)
        } catch (cancelled: CancellationException) { throw cancelled } catch (_: Exception) { /* bleibt ungelesen */ }
    }
    fun send() {
        val body = draft.trim()
        message = ""
        hub.send(draftKey) {
            try {
                session.store.request { session.repository.eduPost(EduResource.SEND, mapOf("conversationid" to "${talk.id}", "messages[0][text]" to body, "messages[0][textformat]" to "2")) }
                draft = ""; edu.unsent.keep(draftKey, null)
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: EduWriteUncertain) { message = text("Unklar, ob es angekommen ist. Sieh im Verlauf nach, bevor du noch einmal sendest.", "Unclear whether it arrived. Check the conversation before sending again.") }
            catch (_: SchoolForbidden) { message = text("Nachrichten sind nicht freigegeben. Der Text bleibt gespeichert.", "Messages are not enabled. Your text stays saved.") }
            catch (_: Exception) { message = text("Nicht gesendet. Der Text bleibt gespeichert.", "Not sent. Your text stays saved.") }
            session.eduResource(edu, what, afterWrite = true)
            session.eduResource(edu, EduResource.talks, afterWrite = true)
        }
    }

    BackHandler(onBack = onBack)
    Column(Modifier.fillMaxSize().imePadding()) {
        ScreenHeader(name, standText(lines.at, text)) {
            IconButton(onBack) { Icon(Ico.back, text("Zurück", "Back"), tint = sp.onHeader) }
            IconButton({ refresh++ }) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = sp.onHeader) }
        }
        val rows = lines.value.takeUnless { lines.forbidden }.orEmpty()
        val list = rememberLazyListState()
        LaunchedEffect(rows.size) { if (rows.isNotEmpty()) list.scrollToItem(rows.lastIndex) }
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), list, contentPadding = sp.page(top = 12.dp, bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(rows, key = { it.id }) { line ->
                Row(Modifier.fillMaxWidth(), horizontalArrangement = if (line.mine) Arrangement.End else Arrangement.Start) {
                    SpCard(Modifier.widthIn(max = 520.dp).fillMaxWidth(0.86f), color = if (line.mine) sp.nested else sp.surface) {
                        val meta = listOfNotNull(if (line.mine) text("Du", "You") else line.sender.ifBlank { null }, line.at?.let { eduvidualDate(it, text.english) }).joinToString(" · ")
                        Text(meta, style = MaterialTheme.typography.labelSmall, color = sp.text2)
                        Text(line.text, color = sp.text1)
                    }
                }
            }
            lines.hint(text)?.let { item { Text(it, color = sp.text2) } }
        }
        Column(Modifier.padding(horizontal = 12.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (message.isNotEmpty()) Banner(message, error = true)
            if (canSend && !lines.forbidden) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                OutlinedTextField(draft, { draft = it.take(4000); edu.unsent.keep(draftKey, draft) }, Modifier.weight(1f), label = { Text(text("Nachricht", "Message")) }, maxLines = 5, enabled = !sending, shape = sp.controlShape, colors = spFieldColors())
                IconButton({ asking = true }, enabled = draft.isNotBlank() && !sending) { Icon(Ico.send, text("Senden", "Send"), tint = if (draft.isNotBlank() && !sending) sp.accent else sp.text2) }
            }
        }
    }
    if (asking) SendDialog(text, text("Nachricht senden?", "Send message?"), text("An $name über Eduvidual senden?", "Send to $name via Eduvidual?"), text("Senden", "Send"), { asking = false }) { asking = false; send() }
}
