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
    data class DayRow(val day: LocalDate, val units: Int, val reason: String)

    /** Eine Zeile pro Schultag (mehrtägige Einträge einzeln); [only] schränkt auf gewählte Tage ein, null = alle. */
    fun dayRows(entries: List<NativeAbsenceStats.Entry>, calendar: NativeAbsenceStats.Calendar, only: Set<LocalDate>? = null): List<DayRow> =
        entries.flatMap { e -> NativeAbsenceStats.days(e, calendar).filter { only == null || it in only }.map { Triple(it, NativeAbsenceStats.unitsOn(e, it, calendar), e.reason.ifBlank { e.note }) } }
            .groupBy { it.first }.toSortedMap().map { (day, rows) -> DayRow(day, rows.sumOf { it.second }, rows.map { it.third }.filter { it.isNotBlank() }.distinct().joinToString(", ")) }

    fun excuse(entries: List<NativeAbsenceStats.Entry>, calendar: NativeAbsenceStats.Calendar, name: String, className: String, school: String, teacher: String, reason: String, selfAuthorized: Boolean, only: Set<LocalDate>? = null): String {
        val days = dayRows(entries, calendar, only)
        val rows = days.joinToString("") { d ->
            "<tr><td>${d.day.format(dateFormat)}</td><td>${d.units}</td><td>${escape(reason.ifBlank { d.reason }.ifBlank { "________________________" })}</td></tr>"
        }.ifEmpty { "<tr><td>________________</td><td>_____</td><td>${escape(reason.ifBlank { "________________________" })}</td></tr>" } +
            if (days.size > 1) "<tr><th>Summe</th><th>${days.sumOf { it.units }}</th><th></th></tr>" else ""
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
internal fun NativeAbsenceExportDialog(entries: List<NativeAbsenceStats.Entry>, calendar: NativeAbsenceStats.Calendar, english: Boolean, details: NativeProfileDetails.Details, profile: String, schoolFallback: String, onDismiss: () -> Unit) {
    val context = LocalContext.current
    fun t(de: String, en: String) = if (english) en else de
    // Eigeneingaben gewinnen vor den erkannten Schuldaten, wie in Flutter (studentNameOverride usw.).
    val preferences = remember(context) { context.getSharedPreferences("native_settings", Context.MODE_PRIVATE) }
    fun saved(field: String) = preferences.getString("excuse:$profile:$field", "").orEmpty()
    var name by remember { mutableStateOf(NativeProfileDetails.effective(saved("name"), details.studentName)) }
    var className by remember { mutableStateOf(NativeProfileDetails.effective(saved("class"), details.className)) }
    var school by remember { mutableStateOf(NativeProfileDetails.effective(saved("school"), details.schoolName, schoolFallback)) }
    var teacher by remember { mutableStateOf(NativeProfileDetails.effective(saved("teacher"), details.classTeacher)) }
    var reason by remember { mutableStateOf("") }
    var selfAuthorized by remember { mutableStateOf(preferences.getBoolean("excuse:$profile:self", false)) }
    var selection by remember { mutableStateOf(emptySet<LocalDate>()) }
    var blank by remember { mutableStateOf(false) }
    var csvError by remember { mutableStateOf(false) }
    val csvLauncher = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/csv")) { uri ->
        if (uri != null) csvError = runCatching {
            val stream = requireNotNull(context.contentResolver.openOutputStream(uri))
            stream.use { it.write(NativeAbsenceExport.csv(entries, calendar).toByteArray(Charsets.UTF_8)) }
        }.isFailure
    }
    SpDialog(onDismissRequest = onDismiss, title = { Text(t("Fehlzeiten exportieren", "Export absences")) }, text = {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(t("CSV enthält alle angezeigten Einträge des Schuljahres.", "CSV contains all entries for the displayed school year."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
            SoftButton(t("CSV speichern", "Save CSV"), { csvLauncher.launch("Fehlzeiten.csv") })
            if (csvError) Banner(t("CSV konnte nicht gespeichert werden.", "Could not save CSV."), error = true)
            HorizontalDivider(color = sp.border)
            Text(t("Entschuldigung drucken oder als PDF speichern", "Print excuse or save as PDF"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Pill(t("Alle Tage", "All days"), !blank && selection.isEmpty(), { blank = false; selection = emptySet() })
                Pill(t("Leer", "Blank"), blank, { blank = true; selection = emptySet() })
            }
            val allDays = entries.flatMap { NativeAbsenceStats.days(it, calendar) }.distinct().sortedDescending()
            if (allDays.isNotEmpty()) {
                Text(t("Einzelne Tage wählen (auch bei mehrtägigen Einträgen)", "Pick single days (also within multi-day entries)"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                Row(Modifier.fillMaxWidth().padding(vertical = 2.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        allDays.chunked(3).forEach { chunk ->
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                chunk.forEach { day ->
                                    Pill(day.format(DateTimeFormatter.ofPattern("dd.MM.yyyy")), !blank && day in selection, {
                                        blank = false; selection = if (day in selection) selection - day else selection + day
                                    })
                                }
                            }
                        }
                    }
                }
            }
            SpField(name, { name = it }, t("Name oder Initialen", "Name or initials"))
            SpField(className, { className = it }, t("Klasse", "Class"))
            SpField(school, { school = it }, t("Schule", "School"))
            SpField(teacher, { teacher = it }, t("Klassenlehrkraft", "Class teacher"))
            SpField(reason, { reason = it }, t("Grund (optional)", "Reason (optional)"))
            SwitchRow(t("Eigenberechtigt", "Self-authorized"), checked = selfAuthorized) { selfAuthorized = it }
        }
    }, confirmButton = {
        TextButton(onClick = {
            val selected = if (blank) emptyList() else entries
            fun keep(field: String, value: String, auto: String) { if (value.trim() == auto.trim() || value.isBlank()) preferences.edit().remove("excuse:$profile:$field").apply() else preferences.edit().putString("excuse:$profile:$field", value.trim()).apply() }
            keep("name", name, details.studentName); keep("class", className, details.className); keep("school", school, details.schoolName.ifBlank { schoolFallback }); keep("teacher", teacher, details.classTeacher)
            preferences.edit().putBoolean("excuse:$profile:self", selfAuthorized).apply()
            NativeAbsenceExport.print(context, NativeAbsenceExport.excuse(selected, calendar, name, className, school, teacher, reason, selfAuthorized, selection.takeIf { it.isNotEmpty() }))
            onDismiss()
        }) { Text(t("Drucken / PDF", "Print / PDF")) }
    }, dismissButton = { TextButton(onClick = onDismiss) { Text(t("Schließen", "Close")) } })
}
