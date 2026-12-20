package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import java.time.LocalDateTime

/** Sicherung exportieren und importieren (Datei oder eingefügter Text) wie in den Flutter-Einstellungen. */
@Composable
internal fun BackupSection(stores: NativeProfileStores, english: Boolean, onImported: () -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    val context = LocalContext.current
    var message by remember { mutableStateOf("") }
    var failed by remember { mutableStateOf(false) }
    var paste by remember { mutableStateOf<String?>(null) }
    fun import(raw: String) {
        try {
            val contents = NativeBackup.decode(raw)
            NativeBackup.apply(contents, stores.book, stores.planner)
            failed = false; message = t("${contents.itemCount} Einträge importiert.", "${contents.itemCount} items imported.")
            onImported()
        } catch (_: Exception) { failed = true; message = t("Die Sicherung konnte nicht importiert werden.", "Could not import the backup.") }
    }
    val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) {
            val ok = runCatching {
                requireNotNull(context.contentResolver.openOutputStream(uri)).use { it.write(NativeBackup.encode(stores.book, stores.planner, LocalDateTime.now()).toByteArray(Charsets.UTF_8)) }
            }.isSuccess
            failed = !ok; message = if (ok) t("Sicherung gespeichert.", "Backup saved.") else t("Die Sicherung konnte nicht gespeichert werden.", "Could not save the backup.")
        }
    }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            val raw = runCatching { requireNotNull(context.contentResolver.openInputStream(uri)).use { String(it.readBytes(), Charsets.UTF_8) } }.getOrNull()
            if (raw == null) { failed = true; message = t("Die Sicherung konnte nicht importiert werden.", "Could not import the backup.") } else import(raw)
        }
    }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(t("Sicherung (Noten, Planer, Notizen)", "Backup (grades, planner, notes)"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
        Text(t("Exportiert alles, was nur auf diesem Gerät liegt, als Datei.", "Exports everything that lives only on this device as a file."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SoftButton(t("Exportieren", "Export"), { export.launch("units-backup.json") }, icon = Ico.download)
            SoftButton(t("Importieren", "Import"), { pick.launch(arrayOf("application/json", "text/plain", "*/*")) }, icon = Ico.upload)
        }
        SoftButton(t("Text einfügen", "Paste text"), { paste = "" }, icon = Ico.note)
        if (message.isNotEmpty()) Banner(message, error = failed)
    }
    paste?.let { text ->
        SpDialog(onDismissRequest = { paste = null }, title = { Text(t("Sicherung importieren", "Import backup")) },
            text = { OutlinedTextField(text, { paste = it }, Modifier.fillMaxWidth(), minLines = 6, maxLines = 10, shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp), colors = spFieldColors()) },
            confirmButton = { TextButton(enabled = text.isNotBlank(), onClick = { paste = null; import(text) }) { Text("OK", color = if (text.isNotBlank()) sp.accent else sp.text3) } },
            dismissButton = { TextButton(onClick = { paste = null }) { Text(t("Abbrechen", "Cancel"), color = sp.text2) } })
    }
}
