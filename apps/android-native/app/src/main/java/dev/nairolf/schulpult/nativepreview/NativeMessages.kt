package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/** Posteingang wie MessagesScreen in Flutter: Liste, ungelesener Stand, Detail mit Text und Anhängen. */
internal object NativeMessages {
    data class Row(val id: Long, val subject: String, val sender: String, val sent: String, val preview: String, val unread: Boolean,
        /** Der Absender verlangt eine Lesebestätigung, die nur nach Antippen gesendet wird. */
        val needsConfirmation: Boolean = false, val canReply: Boolean = false, val hasFiles: Boolean = false)
    /** [stored]: Kennung und Name der Anhänge, die sich in der App laden lassen. */
    data class Detail(val body: String, val attachments: List<String>, val stored: List<Pair<String, String>> = emptyList(), val replies: List<Reply> = emptyList(), val canReply: Boolean = false)
    data class Reply(val sender: String, val sent: String, val body: String)

    /** Text ohne HTML, Absätze und Zeilenumbrüche bleiben als Zeilenumbruch erhalten. */
    fun text(html: String): String = html
        .replace(Regex("(?i)<br\\s*/?>|</p>|</div>|</li>"), "\n")
        .replace(Regex("<[^>]*>"), "")
        .replace("&nbsp;", " ").replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"")
        .replace(Regex("&#(\\d{1,6});")) { it.groupValues[1].toInt().takeIf(Character::isValidCodePoint)?.let { code -> String(Character.toChars(code)) }.orEmpty() }
        .replace("&amp;", "&")
        .lines().joinToString("\n") { it.trim() }.replace(Regex("\n{3,}"), "\n\n").trim()

    /** Neueste zuerst; Zeilen ohne ID entfallen. */
    fun rows(items: JSONArray?): List<Row> = (0 until (items?.length() ?: 0)).mapNotNull { items?.optJSONObject(it) }.mapNotNull { m ->
        val id = m.optLong("id").takeIf { it > 0 } ?: return@mapNotNull null
        Row(id, NativeHome.plain(m.optString("subject")), NativeHome.sender(m), m.optString("sentDateTime"),
            NativeHome.plain(m.optString("contentPreview").ifBlank { m.optString("content").ifBlank { m.optString("body") } }), NativeHome.unread(m),
            m.optBoolean("needsConfirmation"), m.opt("isReplyAllowed") == true, m.opt("hasAttachments") == true)
    }.sortedByDescending { it.sent }

    /** Antwort von /rest/view/v1/messages/{id}: voller Text und Anhangsnamen; Quelle ist freiwillig, null wenn kein Text kommt. */
    fun detail(response: JSONObject): Detail? {
        val body = text(response.optString("content").ifBlank { response.optString("body") })
        if (body.isBlank()) return null
        fun files(key: String) = response.opt(key).objects().map { it.str("id") to it.str("name", "fileName", "displayName") }.filter { it.second.isNotEmpty() }
        val stored = files("storageAttachments")
        return Detail(body, files("attachments").map { it.second } + stored.map { it.second }, stored.filter { UntisExtras.attachmentId.matches(it.first) },
            response.opt("replyHistory").objects().map { Reply(NativeHome.sender(it), it.str("sentDateTime"), text(it.str("content", "body"))) }.filter { it.body.isNotEmpty() }, response.opt("isReplyAllowed") == true)
    }

    /** Für den Zwischenspeicher nur Text und Anhangsnamen, keine Dateiadressen. */
    fun stored(response: JSONObject): String = JSONObject().put("v", 2).put("content", response.optString("content").ifBlank { response.optString("body") }).also { out ->
        val detail = detail(response) ?: return@also
        val rest = detail.attachments.toMutableList().also { names -> detail.stored.forEach { names.remove(it.second) } }
        out.put("attachments", JSONArray(rest.map { JSONObject().put("name", it) }))
            .put("storageAttachments", JSONArray(detail.stored.map { JSONObject().put("id", it.first).put("name", it.second) }))
            .put("replyHistory", JSONArray(detail.replies.map { JSONObject().put("sender", it.sender).put("sentDateTime", it.sent).put("content", SafePage.escape(it.body).replace("\n", "<br>")) }))
            .put("isReplyAllowed", detail.canReply)
    }.toString()
    /** Ein Stand aus einer älteren Version kennt weder ladbare Anhänge noch frühere Antworten. */
    fun outdated(json: String) = runCatching { JSONObject(json).optInt("v") < 2 }.getOrDefault(true)

    /** Nach der Lesebestätigung; das Original bleibt unverändert. */
    fun confirmed(items: JSONArray, id: Long) = JSONArray(items.objects().map { if (it.num("id") == id) JSONObject(it.toString()).put("needsConfirmation", false) else it })

    /** Gelesen-Markierung im gespeicherten Posteingang; das Original bleibt unverändert. */
    fun markRead(items: JSONArray, id: Long): JSONArray {
        val out = JSONArray()
        for (i in 0 until items.length()) {
            val m = items.optJSONObject(i)
            out.put(if (m != null && m.optLong("id") == id) JSONObject(m.toString()).put("isMessageRead", true).put("isRead", true) else items.opt(i))
        }
        return out
    }

    fun webUrl(server: String, school: String): String? {
        val host = server.trim().removePrefix("https://").trimEnd('/')
        if (host.isBlank() || host.contains('/') || host.contains('@')) return null
        return "https://$host/WebUntis/?school=${java.net.URLEncoder.encode(school, "UTF-8")}#/messages"
    }
}

@Composable
internal fun NativeMessagesScreen(hub: SchoolHub, session: SchoolSession, english: Boolean, wide: Boolean = false, refreshKey: Int = 0) {
    val context = LocalContext.current
    val credentials = session.credentials
    val text = Copy(english)
    fun t(de: String, en: String) = text(de, en)
    val inbox = rememberEntry(session.store, session.scope, SchoolPart.MESSAGES.key)
    var open by remember(session) { mutableStateOf<NativeMessages.Row?>(null) }
    fun openWeb() = NativeMessages.webUrl(credentials.server, credentials.school)?.let { url ->
        runCatching { context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url))) }
    }
    val inboxRows = remember(inbox.snapshot) { NativeMessages.rows(inbox.snapshot?.let { runCatching { JSONArray(it.json) }.getOrNull() }) }
    val unreadCount = inboxRows.count { it.unread }
    // ---- Schreiben, Gesendet und Eduvidual nur, wenn die Schule es erlaubt
    val scope = rememberCoroutineScope()
    val edu = session.edu
    val permissions = rememberLoaded(session.store, session.scope, UntisResource.permissions.key) { UntisExtras.permissions(JSONObject(it)) }.takeUnless { it.forbidden }?.value
    val talks = edu != null && session.eduAllows(edu, EduResource.talks.function) && rememberEntry(session.store, edu.scope, edu.key(EduResource.talks.key)).failure != LoadFailure.FORBIDDEN
    var eduTab by androidx.compose.runtime.saveable.rememberSaveable(session) { mutableStateOf(false) }
    var showSent by remember(session) { mutableStateOf(false) }
    var talk by remember(session) { mutableStateOf<EduCourse.Talk?>(null) }
    var composing by remember(session) { mutableStateOf(false) }
    var replying by remember(session) { mutableStateOf<NativeMessages.Row?>(null) }
    var viewing by remember { mutableStateOf<java.io.File?>(null) }
    var notice by remember { mutableStateOf<Pair<String, Boolean>?>(null) }
    LaunchedEffect(session) { session.untisResource(UntisResource.permissions) }
    val sentTab = showSent && permissions?.showSent == true
    LaunchedEffect(session, sentTab, refreshKey) { if (sentTab) session.untisResource(UntisResource.sent) }
    val sent = rememberLoaded(session.store, session.scope, UntisResource.sent.key) { NativeMessages.rows(UntisExtras.sent(org.json.JSONTokener(it).nextValue())) }
    val rows = if (sentTab) sent.value.takeUnless { sent.forbidden }.orEmpty() else inboxRows
    val current = open?.let { shown -> rows.firstOrNull { it.id == shown.id } ?: shown }

    /** Die Lesebestätigung geht nur nach dem Antippen hinaus, nie beim Öffnen. */
    fun confirmRead(row: NativeMessages.Row) {
        notice = null
        hub.send("confirm:${row.id}") {
            notice = try {
                session.store.request { session.repository.untisPost(UntisExtras.confirmPath(row.id), null) }
                session.store.edit(session.scope, SchoolPart.MESSAGES.key) { NativeMessages.confirmed(JSONArray(it), row.id).toString() }
                t("Lesebestätigung gesendet.", "Read confirmation sent.") to false
            } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
            catch (_: EduWriteUncertain) {
                session.part(SchoolPart.MESSAGES, force = true)
                t("Unklar, ob es angekommen ist. Der Posteingang wurde neu geladen.", "Unclear whether it arrived. The inbox was reloaded.") to true
            } catch (_: SchoolForbidden) { t("Von deiner Schule nicht freigegeben.", "Not enabled by your school.") to true }
            catch (_: Exception) { t("Nicht gesendet. Prüfe deine Verbindung.", "Not sent. Check your connection.") to true }
        }
    }

    viewing?.let { file -> FileViewer(file, text) { viewing = null }; return }
    talk?.let { shown -> if (edu != null) { TalkScreen(hub, session, edu, shown, text) { talk = null }; return } }
    if (composing || replying != null) {
        MessageComposeScreen(hub, session, permissions, replying, text) { done ->
            val answered = replying
            composing = false; replying = null
            notice = if (done) t("Nachricht gesendet.", "Message sent.") to false else null
            if (done) scope.launch {
                if (permissions?.showSent == true) session.untisResource(UntisResource.sent, afterWrite = true)
                if (answered != null) session.message(answered.id, force = true)
            }
        }
        return
    }
    // WebUntis markiert die Nachricht beim Lesen des Details serverseitig als gelesen, darum erst beim Öffnen laden.
    LaunchedEffect(session, open?.id) { open?.let { session.message(it.id) } }

    @Composable
    fun detailPane(row: NativeMessages.Row, showBack: Boolean) {
        // Der Text hängt an der Nachrichten-ID; ein schneller Wechsel zeigt nie den Text einer anderen Nachricht.
        val entry = rememberEntry(session.store, session.scope, session.messageKey(row.id))
        val shown = remember(row.id, entry.snapshot) { entry.snapshot?.let { runCatching { NativeMessages.detail(JSONObject(it.json)) }.getOrNull() } }
        val offline = shown == null && !entry.loading && (entry.failure != null || entry.snapshot != null)
        if (showBack) SystemBars(status = sp.canvas)
        // Auf dem Handy ohne Kopf, deshalb hier Abstand zur Statusleiste.
        Column(Modifier.fillMaxSize().then(if (showBack) Modifier.statusBarsPadding() else Modifier).verticalScroll(rememberScrollState()).padding(sp.page(top = 12.dp, bottom = 16.dp)), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (showBack) {
                Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                    SoftButton(t("Zurück", "Back"), { open = null }, icon = Ico.arrowBack)
                }
            }
            notice?.let { (value, error) -> Banner(value, error = error) }
            SpCard(Modifier.fillMaxWidth()) {
                Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    IconBadge(Ico.messages, sp.accent, 42.dp)
                    Column(Modifier.weight(1f)) {
                        Text(row.subject.ifBlank { t("Ohne Betreff", "No subject") }, style = MaterialTheme.typography.titleLarge, color = sp.text1)
                        val meta = listOf(row.sender, row.sent.take(16).replace('T', ' ')).filter(String::isNotBlank).joinToString(" · ")
                        if (meta.isNotEmpty()) Text(meta, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    }
                }
                HorizontalDivider(Modifier.padding(vertical = 12.dp), color = sp.border)
                Text(shown?.body ?: row.preview.ifBlank { if (offline) t("Kein Text verfügbar.", "No message body available.") else "" }, style = MaterialTheme.typography.bodyLarge, color = sp.text1)
                if (offline) {
                    Spacer(Modifier.height(12.dp))
                    Banner(t("Nur Vorschau. Der volle Text konnte nicht geladen werden.", "Preview only. The full text could not be loaded."))
                }
                if (shown != null && shown.attachments.isNotEmpty()) {
                    Spacer(Modifier.height(14.dp))
                    Text(t("Anhänge", "Attachments"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                    Spacer(Modifier.height(6.dp))
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        shown.stored.forEach { (id, name) -> FileRow(name, true, text, { viewing = it }) { hub.messageFile(session, id, name) } }
                        (shown.attachments - shown.stored.map { it.second }.toSet()).forEach { name ->
                            Row(
                                Modifier.fillMaxWidth().padding(vertical = 2.dp),
                                verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp),
                            ) {
                                IconBadge(Ico.file, sp.accent, 34.dp)
                                Text(name, style = MaterialTheme.typography.bodyMedium, color = sp.text1, fontWeight = FontWeight.Medium)
                            }
                        }
                    }
                }
                if (offline || shown?.attachments?.isNotEmpty() == true) {
                    Spacer(Modifier.height(12.dp))
                    SoftButton(t("In WebUntis öffnen", "Open in WebUntis"), { openWeb() }, icon = Ico.openInNew)
                }
                if (row.needsConfirmation && !sentTab) {
                    Spacer(Modifier.height(12.dp))
                    Text(t("Der Absender möchte wissen, dass du die Nachricht gelesen hast.", "The sender wants to know that you have read this message."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    Spacer(Modifier.height(6.dp))
                    PrimaryButton(t("Lesebestätigung an ${row.sender} senden", "Send read confirmation to ${row.sender}"), { confirmRead(row) }, enabled = "confirm:${row.id}" !in hub.sending, icon = Ico.check)
                }
                if (shown?.canReply == true && permissions?.canWrite != false && !sentTab) {
                    Spacer(Modifier.height(12.dp))
                    SoftButton(t("Antworten", "Reply"), { replying = row }, icon = Ico.send)
                }
            }
            if (shown != null && shown.replies.isNotEmpty()) {
                SectionLabel(t("Frühere Antworten", "Earlier replies"))
                shown.replies.forEach { reply ->
                    SpCard(Modifier.fillMaxWidth()) {
                        Text(listOf(reply.sender, reply.sent.take(16).replace('T', ' ')).filter(String::isNotBlank).joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                        Text(reply.body, color = sp.text1)
                    }
                }
            }
        }
    }

    if (current != null && !wide) {
        BackHandlerCompat { open = null }
        detailPane(current, showBack = true)
        return
    }

    val hint = if (sentTab) sent.hint(text) else loadHint(inbox.state, text)
    val subtitle = if (hint != null) null else when (unreadCount) {
        0 -> t("Alles gelesen", "All read")
        1 -> t("1 ungelesen", "1 unread")
        else -> t("$unreadCount ungelesen", "$unreadCount unread")
    }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(t("Nachrichten", "Messages"), if (talks && eduTab) t("Eduvidual", "Eduvidual") else listOfNotNull(subtitle.takeUnless { sentTab }, standText(if (sentTab) sent.at else inbox.snapshot?.at, text)).joinToString(" · ")) {
            if (permissions?.canWrite == true && !(talks && eduTab)) IconButton({ notice = null; composing = true }) { Icon(Ico.edit, t("Neue Nachricht", "New message"), tint = sp.onHeader) }
        }
        if (talks) {
            val talkCount = session.unreadTalks()
            UnderlineTabs(listOf(t("Schule", "School"), "Eduvidual" + if (talkCount > 0) " ($talkCount)" else ""), if (eduTab) 1 else 0, { eduTab = it == 1 }, scrollable = false)
            if (eduTab && edu != null) { TalksPane(session, edu, text, Modifier.weight(1f)) { talk = it }; return@Column }
        }
        if (permissions?.showSent == true) SegmentedPill(listOf(t("Posteingang", "Inbox"), t("Gesendet", "Sent")), if (sentTab) 1 else 0, { showSent = it == 1; open = null }, Modifier.padding(sp.page(top = 10.dp, bottom = 0.dp)))
        if (open == null) notice?.let { (value, error) -> Banner(value, error = error, modifier = Modifier.padding(sp.page(top = 8.dp, bottom = 0.dp))) }
        if (inbox.failure == LoadFailure.NETWORK && inbox.snapshot != null) Banner(t("Aktualisierung fehlgeschlagen.", "Refresh failed."), error = true, modifier = Modifier.padding(sp.page(top = 8.dp, bottom = 4.dp)))
        val listPane: @Composable (Modifier) -> Unit = { mod ->
            if (hint != null || rows.isEmpty()) {
                Box(mod.verticalScroll(rememberScrollState()).padding(sp.page(top = 12.dp))) {
                    if (hint != null) Text(hint, Modifier.padding(vertical = 12.dp), color = sp.text2)
                    else EmptyStateCard(Ico.messages, t("Keine Nachrichten", "No messages"))
                }
            } else {
                LazyColumn(mod, contentPadding = sp.page(top = 12.dp, bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    items(rows, key = { it.id }) { row ->
                        val selected = wide && current?.id == row.id
                        SpCard(
                            Modifier.fillMaxWidth(),
                            onClick = { notice = null; open = row },
                            color = when {
                                selected -> sp.accent.copy(alpha = if (sp.dark) 0.16f else 0.08f)
                                row.unread -> sp.accent.copy(alpha = if (sp.dark) 0.08f else 0.03f)
                                else -> sp.surface
                            },
                            border = if (selected) sp.accent else sp.border,
                        ) {
                            Row(verticalAlignment = androidx.compose.ui.Alignment.Top, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                Box(Modifier.padding(top = 6.dp).size(10.dp), contentAlignment = androidx.compose.ui.Alignment.Center) {
                                    if (row.unread) Surface(Modifier.size(9.dp), shape = androidx.compose.foundation.shape.CircleShape, color = sp.accent) {}
                                }
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                    Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        Text(
                                            row.subject.ifBlank { row.sender.ifBlank { t("Ohne Betreff", "No subject") } },
                                            Modifier.weight(1f),
                                            style = MaterialTheme.typography.titleMedium,
                                            fontWeight = if (row.unread) FontWeight.Bold else FontWeight.Medium,
                                            color = sp.text1,
                                            maxLines = 1,
                                            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                                        )
                                        if (row.sent.length >= 10) Text(row.sent.take(10), style = MaterialTheme.typography.labelSmall, color = sp.text2)
                                    }
                                    if (row.sender.isNotBlank()) Text(row.sender, style = MaterialTheme.typography.bodySmall, color = if (row.unread) sp.accent else sp.text2, fontWeight = if (row.unread) FontWeight.SemiBold else FontWeight.Normal, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                                    if (row.needsConfirmation && !sentTab) StatusPill(t("Bestätigung erbeten", "Confirmation requested"), sp.roomChange)
                                    if (row.preview.isNotBlank()) Text(row.preview.take(140), style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 2, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                                }
                                Icon(Ico.next, null, Modifier.padding(top = 10.dp).size(18.dp), tint = sp.text2)
                            }
                        }
                    }
                    item { Spacer(Modifier.height(16.dp)) }
                }
            }
        }
        if (wide) {
            Row(Modifier.weight(1f).fillMaxWidth()) {
                listPane(Modifier.width(380.dp).fillMaxHeight())
                VerticalDivider(color = sp.border)
                Box(Modifier.weight(1f).fillMaxHeight()) {
                    if (current != null) detailPane(current, showBack = false)
                    else Box(Modifier.fillMaxSize().padding(24.dp), contentAlignment = androidx.compose.ui.Alignment.Center) {
                        EmptyStateCard(Ico.messages, t("Nachricht auswählen", "Select a message"), t("Wähle links eine Nachricht aus, um sie zu lesen.", "Select a message on the left to read it."))
                    }
                }
            }
        } else {
            listPane(Modifier.weight(1f).fillMaxWidth())
        }
    }
}

@Composable
private fun BackHandlerCompat(onBack: () -> Unit) = androidx.activity.compose.BackHandler(onBack = onBack)
