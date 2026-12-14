package dev.nairolf.schulpult.nativepreview

import android.content.Context
import android.print.PrintManager
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.format.DateTimeFormatter

/** Export runs only after an explicit user action; no absence data leaves the device here. */
internal object NativeAbsenceExport {
    private val dateFormat = DateTimeFormatter.ofPattern("dd.MM.yyyy")
    private fun csvCell(value: String) = "\"" + value.replace("\"", "\"\"") + "\""
    fun csv(entries: List<NativeAbsenceStats.Entry>, calendar: NativeAbsenceStats.Calendar): String {
        val header = listOf("Von", "Bis", "Beginn", "Ende", "Status", "Grund", "Notiz", "Frist", "Fehlstunden")
        fun time(minutes: Int) = "%02d:%02d".format(minutes / 60, minutes % 60)
        val lines = entries.map { e ->
            listOf(e.start.format(dateFormat), e.end.format(dateFormat), time(e.from), time(e.until),
                when (e.status) { NativeAbsenceStats.Status.OPEN -> "Offen"; NativeAbsenceStats.Status.EXCUSED -> "Entschuldigt"; NativeAbsenceStats.Status.UNKNOWN -> "Unbekannt" },
                e.reason, e.note, e.deadline?.format(dateFormat).orEmpty(), NativeAbsenceStats.units(e, calendar).toString())
        }
        return "\uFEFF" + (listOf(header) + lines).joinToString("\r\n", postfix = "\r\n") { row -> row.joinToString(";") { csvCell(it) } }
    }
    private fun escape(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;").replace("'", "&#39;").replace("\n", "<br>")
    fun excuse(entries: List<NativeAbsenceStats.Entry>, calendar: NativeAbsenceStats.Calendar, name: String, className: String, school: String, teacher: String, reason: String, selfAuthorized: Boolean): String {
        val rows = entries.sortedBy { it.start }.joinToString("") { e ->
            val dates = e.start.format(dateFormat) + if (e.start != e.end) " – ${e.end.format(dateFormat)}" else ""
            "<tr><td>${escape(dates)}</td><td>${NativeAbsenceStats.units(e, calendar)}</td><td>${escape(reason.ifBlank { e.reason }.ifBlank { "________________________" })}</td></tr>"
        }.ifEmpty { "<tr><td>________________</td><td>_____</td><td>${escape(reason.ifBlank { "________________________" })}</td></tr>" }
        val signature = if (selfAuthorized) "Unterschrift (eigenberechtigt)" else "Unterschrift Erziehungsberechtigte/r"
        return """<!doctype html><html lang="de"><head><meta charset="utf-8"><style>
            body { font-family: serif; margin: 32px; font-size: 12pt; } h2 { text-align:center; font-size:16pt; }
            .school { text-align:right; } .bar { background:#eee; padding:6px; margin:4px 0; }
            table { width:100%; border-collapse:collapse; margin-top:24px; } th,td { text-align:left; padding:7px; border-bottom:1px solid #bbb; }
            .signature { display:flex; justify-content:space-between; margin-top:70px; } .signature div { border-top:1px solid; padding-top:5px; }
            </style></head><body><p class="school">${escape(school)}<br>Schuljahr ${calendar.start.year}/${calendar.end.year}</p>
            <h2>Entschuldigung über das Fernbleiben vom Unterricht</h2>
            <div class="bar">Name: ${escape(name)} &nbsp;&nbsp;&nbsp; Klasse: ${escape(className)}</div>
            <div class="bar">Klassenlehrkraft: ${escape(teacher)}</div>
            <table><thead><tr><th>Datum</th><th>Schulstd.</th><th>Abwesenheitsgrund</th></tr></thead><tbody>$rows</tbody></table>
            <div class="signature"><div>Datum</div><div>$signature</div></div></body></html>"""
    }
    fun print(context: Context, html: String) {
        val webView = WebView(context)
        webView.settings.javaScriptEnabled = false
        webView.webViewClient = object : WebViewClient() {
            private var started = false
            override fun onPageFinished(view: WebView, url: String) {
                if (started) return
                started = true
                (context.getSystemService(Context.PRINT_SERVICE) as PrintManager).print(
                    "Entschuldigung", view.createPrintDocumentAdapter("Entschuldigung"), null)
            }
        }
        webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
    }
}

@Composable
internal fun NativeAbsenceExportDialog(entries: List<NativeAbsenceStats.Entry>, calendar: NativeAbsenceStats.Calendar, english: Boolean, onDismiss: () -> Unit) {
    val context = LocalContext.current
    fun t(de: String, en: String) = if (english) en else de
    var name by remember { mutableStateOf("") }
    var className by remember { mutableStateOf("") }
    var school by remember { mutableStateOf("") }
    var teacher by remember { mutableStateOf("") }
    var reason by remember { mutableStateOf("") }
    var selfAuthorized by remember { mutableStateOf(false) }
    var selection by remember { mutableStateOf<LocalDate?>(null) }
    var blank by remember { mutableStateOf(false) }
    var csvError by remember { mutableStateOf(false) }
    val csvLauncher = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/csv")) { uri ->
        if (uri != null) csvError = runCatching {
            val stream = requireNotNull(context.contentResolver.openOutputStream(uri))
            stream.use { it.write(NativeAbsenceExport.csv(entries, calendar).toByteArray(Charsets.UTF_8)) }
        }.isFailure
    }
    AlertDialog(onDismissRequest = onDismiss, title = { Text(t("Fehlzeiten exportieren", "Export absences")) }, text = {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(t("CSV enthält alle angezeigten Einträge des Schuljahres.", "CSV contains all entries for the displayed school year."))
            OutlinedButton(onClick = { csvLauncher.launch("Fehlzeiten.csv") }) { Text(t("CSV speichern", "Save CSV")) }
            if (csvError) Text(t("CSV konnte nicht gespeichert werden.", "Could not save CSV."), color = MaterialTheme.colorScheme.error)
            Text(t("Entschuldigung drucken oder als PDF speichern", "Print excuse or save as PDF"), style = MaterialTheme.typography.titleSmall)
            Row { FilterChip(!blank && selection == null, { blank = false; selection = null }, { Text(t("Alle", "All")) }); Spacer(Modifier.width(6.dp)); FilterChip(blank, { blank = true; selection = null }, { Text(t("Leer", "Blank")) }) }
            entries.map { it.start }.distinct().sortedDescending().forEach { day ->
                FilterChip(!blank && selection == day, { blank = false; selection = day }, { Text(day.format(DateTimeFormatter.ofPattern("dd.MM.yyyy"))) })
            }
            OutlinedTextField(name, { name = it }, label = { Text(t("Name oder Initialen", "Name or initials")) })
            OutlinedTextField(className, { className = it }, label = { Text(t("Klasse", "Class")) })
            OutlinedTextField(school, { school = it }, label = { Text(t("Schule", "School")) })
            OutlinedTextField(teacher, { teacher = it }, label = { Text(t("Klassenlehrkraft", "Class teacher")) })
            OutlinedTextField(reason, { reason = it }, label = { Text(t("Grund (optional)", "Reason (optional)")) })
            Row { Checkbox(selfAuthorized, { selfAuthorized = it }); Text(t("Eigenberechtigt", "Self-authorized")) }
        }
    }, confirmButton = {
        TextButton(onClick = {
            val selected = if (blank) emptyList() else entries.filter { selection == null || it.start == selection }
            NativeAbsenceExport.print(context, NativeAbsenceExport.excuse(selected, calendar, name, className, school, teacher, reason, selfAuthorized))
            onDismiss()
        }) { Text(t("Drucken / PDF", "Print / PDF")) }
    }, dismissButton = { TextButton(onClick = onDismiss) { Text(t("Schließen", "Close")) } })
}
