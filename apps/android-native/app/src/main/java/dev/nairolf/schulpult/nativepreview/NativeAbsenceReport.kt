package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter

internal object NativeAbsenceReport {
    enum class Result { SENT, INVALID, AUTH, PERMISSION, REJECTED, UNCERTAIN }
    val reasons = listOf("Krankheit", "Arzttermin", "Privater Grund")
    data class Data(val start: LocalDate, val end: LocalDate, val from: Int, val until: Int, val reason: String, val note: String) {
        fun valid(): Boolean = start.year in 1000..9999 && end.year in 1000..9999 &&
            from in 0..2359 && from % 100 < 60 && until in 0..2359 && until % 100 < 60 &&
            (start < end || (start == end && from < until)) && reason in reasons && note.length <= 1000
        fun json(studentId: Int): JSONObject = JSONObject().put("studentId", studentId)
            .put("startDate", start.format(DateTimeFormatter.BASIC_ISO_DATE).toInt())
            .put("endDate", end.format(DateTimeFormatter.BASIC_ISO_DATE).toInt())
            .put("startTime", from).put("endTime", until).put("reason", reason).put("text", note)
    }
    fun parseDate(text: String): LocalDate? = runCatching { LocalDate.parse(text.trim()) }.getOrNull()
    fun parseTime(text: String): Int? {
        if (!Regex("\\d{2}:\\d{2}").matches(text)) return null
        val hour = text.substring(0, 2).toInt()
        val minute = text.substring(3, 5).toInt()
        return if (hour < 24 && minute < 60) hour * 100 + minute else null
    }
    fun classify(status: Int, text: String): Result = when (status) {
        401 -> Result.AUTH
        403, 405 -> Result.PERMISSION
        in 400..499 -> Result.REJECTED
        in 200..299 -> {
            val trimmed = text.trim()
            if (trimmed.startsWith("{")) {
                val body = runCatching { JSONObject(trimmed) }.getOrNull()
                if (body == null || (body.has("error") && !body.isNull("error")) || body.optBoolean("success", true) == false) Result.UNCERTAIN else Result.SENT
            } else if (trimmed.isEmpty()) Result.SENT else Result.UNCERTAIN
        }
        else -> Result.UNCERTAIN
    }
}

@Composable
internal fun NativeAbsenceReportDialog(repository: SchoolRepository, credentials: Credentials, english: Boolean, onDismiss: (Boolean) -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    val today = remember { LocalDate.now().toString() }
    var start by remember { mutableStateOf(today) }
    var end by remember { mutableStateOf(today) }
    var fullDay by remember { mutableStateOf(true) }
    var from by remember { mutableStateOf("08:00") }
    var until by remember { mutableStateOf("17:00") }
    var reason by remember { mutableStateOf(NativeAbsenceReport.reasons[0]) }
    var note by remember { mutableStateOf("") }
    var confirmation by remember { mutableStateOf(false) }
    var sending by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf<NativeAbsenceReport.Result?>(null) }
    val scope = rememberCoroutineScope()
    val startDate = NativeAbsenceReport.parseDate(start)
    val endDate = NativeAbsenceReport.parseDate(end)
    val startTime = if (fullDay) 0 else NativeAbsenceReport.parseTime(from)
    val endTime = if (fullDay) 2359 else NativeAbsenceReport.parseTime(until)
    val report = if (startDate != null && endDate != null && startTime != null && endTime != null)
        NativeAbsenceReport.Data(startDate, endDate, startTime, endTime, reason, note).takeIf { it.valid() } else null
    fun reasonLabel(value: String) = if (!english) value else when (value) { "Krankheit" -> "Illness"; "Arzttermin" -> "Medical appointment"; else -> "Personal reason" }
    if (confirmation && report != null) {
        AlertDialog(onDismissRequest = { confirmation = false }, title = { Text(t("Meldung bestätigen", "Confirm report")) }, text = {
            Text("${credentials.username} · ${credentials.school}\n${report.start} ${if (fullDay) "00:00" else from} – ${report.end} ${if (fullDay) "23:59" else until}\n${reasonLabel(reason)}${if (note.isBlank()) "" else "\n$note"}\n\n" + t("An WebUntis senden?", "Send to WebUntis?"))
        }, confirmButton = { TextButton(onClick = {
            confirmation = false; sending = true
            scope.launch { result = repository.reportAbsence(credentials, report); sending = false }
        }) { Text(t("Senden", "Send")) } }, dismissButton = { TextButton(onClick = { confirmation = false }) { Text(t("Zurück", "Back")) } })
    } else AlertDialog(onDismissRequest = { if (!sending) onDismiss(result == NativeAbsenceReport.Result.SENT) }, title = { Text(t("Abwesenheit melden", "Report absence")) }, text = {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            if (sending) { LinearProgressIndicator(); Text(t("Wird gesendet …", "Sending …")) }
            else if (result != null) Text(when (result) {
                NativeAbsenceReport.Result.SENT -> t("Die Abwesenheit wurde gemeldet.", "The absence was reported.")
                NativeAbsenceReport.Result.AUTH -> t("Sitzung oder Schülerkonto nicht verfügbar. Bitte erneut anmelden.", "Session or student account unavailable. Sign in again.")
                NativeAbsenceReport.Result.PERMISSION -> t("Die Schule erlaubt diese Meldung nicht.", "The school does not allow this report.")
                NativeAbsenceReport.Result.REJECTED -> t("WebUntis hat die Meldung abgelehnt.", "WebUntis rejected the report.")
                NativeAbsenceReport.Result.INVALID -> t("Die Eingaben sind ungültig.", "The input is invalid.")
                else -> t("Das Ergebnis ist unklar. Prüfe WebUntis, bevor du erneut meldest.", "The result is uncertain. Check WebUntis before reporting again.")
            }) else {
                OutlinedTextField(start, { start = it }, label = { Text(t("Von (JJJJ-MM-TT)", "From (YYYY-MM-DD)")) }, singleLine = true)
                OutlinedTextField(end, { end = it }, label = { Text(t("Bis (JJJJ-MM-TT)", "To (YYYY-MM-DD)")) }, singleLine = true)
                Row { Checkbox(fullDay, { fullDay = it }); Text(t("Ganzer Tag", "Whole day")) }
                if (!fullDay) {
                    OutlinedTextField(from, { from = it }, label = { Text(t("Beginn (HH:MM)", "Start (HH:MM)")) }, singleLine = true)
                    OutlinedTextField(until, { until = it }, label = { Text(t("Ende (HH:MM)", "End (HH:MM)")) }, singleLine = true)
                }
                Text(t("Grund", "Reason"))
                NativeAbsenceReport.reasons.forEach { option -> FilterChip(reason == option, { reason = option }, { Text(reasonLabel(option)) }) }
                OutlinedTextField(note, { if (it.length <= 1000) note = it }, label = { Text(t("Notiz (optional)", "Note (optional)")) })
                if (report == null) Text(t("Bitte gültige Daten und einen gültigen Zeitraum eingeben.", "Enter valid dates and an ordered time range."), color = MaterialTheme.colorScheme.error)
            }
        }
    }, confirmButton = {
        if (result == null && !sending) TextButton(enabled = report != null, onClick = { confirmation = true }) { Text(t("Weiter", "Continue")) }
        else if (!sending) TextButton(onClick = { onDismiss(result == NativeAbsenceReport.Result.SENT) }) { Text(t("Schließen", "Close")) }
    }, dismissButton = { if (result == null && !sending) TextButton(onClick = { onDismiss(false) }) { Text(t("Abbrechen", "Cancel")) } })
}
