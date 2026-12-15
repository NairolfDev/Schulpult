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
internal fun NativeMessagesScreen(repository: SchoolRepository, credentials: Credentials, online: Boolean, english: Boolean) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    fun t(de: String, en: String) = if (english) en else de
    var items by remember(credentials) { mutableStateOf(ModuleSnapshots.load(context, "messages")?.optJSONArray("items")) }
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
            }
            loading = false
        }
    }
    val current = open
    if (current != null) {
        BackHandlerCompat { open = null }
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = { open = null }) { Text(t("Zurück", "Back")) }
            Text(current.subject.ifBlank { t("Ohne Betreff", "No subject") }, style = MaterialTheme.typography.headlineSmall)
            Text(listOf(current.sender, current.sent.take(16).replace('T', ' ')).filter(String::isNotBlank).joinToString(" · "), style = MaterialTheme.typography.bodySmall)
            if (loading) LinearProgressIndicator(Modifier.fillMaxWidth())
            val shown = detail
            Text(shown?.body ?: current.preview)
            if (offline) Text(t("Nur Vorschau. Der volle Text ist offline nicht verfügbar.", "Preview only. The full text is not available offline."), style = MaterialTheme.typography.bodySmall)
            if (shown != null && shown.attachments.isNotEmpty()) {
                Text(t("Anhänge", "Attachments"), style = MaterialTheme.typography.titleSmall)
                shown.attachments.forEach { Text(it) }
            }
            if (!loading && (offline || shown?.attachments?.isNotEmpty() == true)) TextButton(onClick = { openWeb() }) { Text(t("In WebUntis öffnen", "Open in WebUntis")) }
        }
        return
    }
    val rows = remember(items) { NativeMessages.rows(items) }
    Column(Modifier.fillMaxSize().padding(16.dp)) {
        Text(t("Nachrichten", "Messages"), style = MaterialTheme.typography.headlineSmall)
        if (rows.isEmpty()) Text(t("Keine Nachrichten gespeichert. Aktualisiere die Daten online.", "No messages saved. Refresh while online."))
        LazyColumn(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            items(rows, key = { it.id }) { row ->
                Card(Modifier.fillMaxWidth().clickable { show(row) }) {
                    Column(Modifier.padding(12.dp)) {
                        Text(row.subject.ifBlank { row.sender }, fontWeight = if (row.unread) FontWeight.Bold else FontWeight.Normal)
                        Text(listOf(row.sender, row.sent.take(10)).filter(String::isNotBlank).joinToString(" · "), style = MaterialTheme.typography.bodySmall)
                        if (row.preview.isNotBlank()) Text(row.preview.take(120), style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
    }
}

@Composable
private fun BackHandlerCompat(onBack: () -> Unit) = androidx.activity.compose.BackHandler(onBack = onBack)
