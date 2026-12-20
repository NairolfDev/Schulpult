package dev.nairolf.schulpult.nativepreview

import android.content.Context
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
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject

/** Posteingang wie MessagesScreen in Flutter: Liste, ungelesener Stand, Detail mit Text und Anhängen. */
internal object NativeMessages {
    data class Row(val id: Long, val subject: String, val sender: String, val sent: String, val preview: String, val unread: Boolean)
    data class Detail(val body: String, val attachments: List<String>)

    /** Text ohne HTML, Absätze und Zeilenumbrüche bleiben als Zeilenumbruch erhalten. */
    fun text(html: String): String = html
        .replace(Regex("(?i)<br\\s*/?>|</p>|</div>|</li>"), "\n")
        .replace(Regex("<[^>]*>"), "")
        .replace("&nbsp;", " ").replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&amp;", "&")
        .lines().joinToString("\n") { it.trim() }.replace(Regex("\n{3,}"), "\n\n").trim()

    /** Neueste zuerst; Zeilen ohne ID entfallen. */
    fun rows(items: JSONArray?): List<Row> = (0 until (items?.length() ?: 0)).mapNotNull { items?.optJSONObject(it) }.mapNotNull { m ->
        val id = m.optLong("id").takeIf { it > 0 } ?: return@mapNotNull null
        Row(id, NativeHome.plain(m.optString("subject")), NativeHome.sender(m), m.optString("sentDateTime"),
            NativeHome.plain(m.optString("contentPreview").ifBlank { m.optString("content").ifBlank { m.optString("body") } }), NativeHome.unread(m))
    }.sortedByDescending { it.sent }

    /** Antwort von /rest/view/v1/messages/{id}: voller Text und Anhangsnamen; Quelle ist freiwillig, null wenn kein Text kommt. */
    fun detail(response: JSONObject): Detail? {
        val body = text(response.optString("content").ifBlank { response.optString("body") })
        if (body.isBlank()) return null
        val files = response.optJSONArray("attachments") ?: response.optJSONArray("storageAttachments")
        val names = (0 until (files?.length() ?: 0)).mapNotNull { files?.optJSONObject(it) }
            .map { listOf("name", "fileName", "displayName").firstNotNullOfOrNull { k -> it.optString(k).takeIf(String::isNotBlank) }.orEmpty() }
            .filter(String::isNotBlank)
        return Detail(body, names)
    }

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
internal fun NativeMessagesScreen(
    repository: SchoolRepository,
    credentials: Credentials,
    online: Boolean,
    english: Boolean,
    wide: Boolean = false,
    refreshKey: Int = 0,
    onUnreadChanged: () -> Unit = {},
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val text = Copy(english)
    fun t(de: String, en: String) = text(de, en)
    var items by remember(credentials, refreshKey) { mutableStateOf(ModuleSnapshots.load(context, "messages")?.optJSONArray("items")) }
    LaunchedEffect(credentials, refreshKey) { onUnreadChanged() }
    var open by remember { mutableStateOf<NativeMessages.Row?>(null) }
    var detail by remember { mutableStateOf<NativeMessages.Detail?>(null) }
    var offline by remember { mutableStateOf(false) }
    var loading by remember { mutableStateOf(false) }
    fun openWeb() = NativeMessages.webUrl(credentials.server, credentials.school)?.let { url ->
        runCatching { context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, android.net.Uri.parse(url))) }
    }
    fun show(row: NativeMessages.Row) {
        open = row; detail = null; offline = false
        // WebUntis markiert die Nachricht beim Lesen des Details serverseitig als gelesen (wie Flutter openMessage).
        loading = true
        scope.launch {
            try {
                detail = if (online) repository.messageDetail(row.id)?.let(NativeMessages::detail) else null
            } catch (cancelled: CancellationException) { throw cancelled } catch (_: Exception) { detail = null }
            offline = detail == null
            if (detail != null) items?.let { current ->
                val updated = NativeMessages.markRead(current, row.id)
                items = updated
                ModuleSnapshots.save(context, credentials, mapOf("messages" to updated))
                onUnreadChanged()
            }
            loading = false
        }
    }
    val rows = remember(items) { NativeMessages.rows(items) }
    val unreadCount = rows.count { it.unread }
    val current = open

    @Composable
    fun detailPane(row: NativeMessages.Row, showBack: Boolean) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (showBack) {
                Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                    SoftButton(t("Zurück", "Back"), { open = null }, icon = Ico.arrowBack)
                }
            }
            SpCard(Modifier.fillMaxWidth()) {
                Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    IconBadge(Ico.messages, sp.accent, 42.dp)
                    Column(Modifier.weight(1f)) {
                        Text(row.subject.ifBlank { t("Ohne Betreff", "No subject") }, style = MaterialTheme.typography.titleLarge, color = sp.text1)
                        val meta = listOf(row.sender, row.sent.take(16).replace('T', ' ')).filter(String::isNotBlank).joinToString(" · ")
                        if (meta.isNotEmpty()) Text(meta, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                    }
                }
                if (loading) LinearProgressIndicator(Modifier.fillMaxWidth().padding(top = 12.dp), color = sp.accent, trackColor = sp.nested)
                HorizontalDivider(Modifier.padding(vertical = 12.dp), color = sp.border)
                val shown = detail
                Text(shown?.body ?: row.preview.ifBlank { t("Kein Text verfügbar.", "No message body available.") }, style = MaterialTheme.typography.bodyLarge, color = sp.text1)
                if (offline && !loading) {
                    Spacer(Modifier.height(12.dp))
                    Banner(t("Nur Vorschau. Der volle Text ist offline nicht verfügbar.", "Preview only. The full text is not available offline."))
                }
                if (shown != null && shown.attachments.isNotEmpty()) {
                    Spacer(Modifier.height(14.dp))
                    Text(t("Anhänge", "Attachments"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                    Spacer(Modifier.height(6.dp))
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        shown.attachments.forEach { name ->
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
                if (!loading && (offline || shown?.attachments?.isNotEmpty() == true)) {
                    Spacer(Modifier.height(12.dp))
                    SoftButton(t("In WebUntis öffnen", "Open in WebUntis"), { openWeb() }, icon = Ico.openInNew)
                }
            }
        }
    }

    if (current != null && !wide) {
        BackHandlerCompat { open = null }
        detailPane(current, showBack = true)
        return
    }

    val subtitle = when (unreadCount) {
        0 -> t("Alles gelesen", "All read")
        1 -> t("1 ungelesen", "1 unread")
        else -> t("$unreadCount ungelesen", "$unreadCount unread")
    }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(t("Nachrichten", "Messages"), subtitle)
        val listPane: @Composable (Modifier) -> Unit = { mod ->
            if (rows.isEmpty()) {
                Box(mod.padding(horizontal = 16.dp)) {
                    EmptyStateCard(Ico.messages, t("Keine Nachrichten", "No messages"), t("Aktualisiere die Daten online, um deinen Posteingang zu laden.", "Refresh while online to load your inbox."))
                }
            } else {
                LazyColumn(mod, contentPadding = PaddingValues(horizontal = 16.dp, vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    items(rows, key = { it.id }) { row ->
                        val selected = wide && current?.id == row.id
                        SpCard(
                            Modifier.fillMaxWidth(),
                            onClick = { show(row) },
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
                                        if (row.sent.length >= 10) Text(row.sent.take(10), style = MaterialTheme.typography.labelSmall, color = sp.text3)
                                    }
                                    if (row.sender.isNotBlank()) Text(row.sender, style = MaterialTheme.typography.bodySmall, color = if (row.unread) sp.accent else sp.text2, fontWeight = if (row.unread) FontWeight.SemiBold else FontWeight.Normal, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                                    if (row.preview.isNotBlank()) Text(row.preview.take(140), style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 2, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                                }
                                Icon(Ico.next, null, Modifier.padding(top = 10.dp).size(18.dp), tint = sp.text3)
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
