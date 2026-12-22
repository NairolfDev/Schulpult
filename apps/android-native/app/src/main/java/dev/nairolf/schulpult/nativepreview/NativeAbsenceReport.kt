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

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun NativeAbsenceReportDialog(session: SchoolSession, english: Boolean, onDismiss: (Boolean) -> Unit) {
    fun t(de: String, en: String) = if (english) en else de
    val credentials = session.credentials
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
        SpDialog(onDismissRequest = { confirmation = false }, title = { Text(t("Meldung bestätigen", "Confirm report")) }, text = {
            SpCard(Modifier.fillMaxWidth(), color = sp.nested) {
                Text("${credentials.username} · ${credentials.school}", fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = sp.text1)
                Text("${report.start} ${if (fullDay) "00:00" else from} – ${report.end} ${if (fullDay) "23:59" else until}", color = sp.text2)
                Text(reasonLabel(reason), color = sp.text1)
                if (note.isNotBlank()) Text(note, color = sp.text2, style = MaterialTheme.typography.bodySmall)
                Spacer(Modifier.height(6.dp))
                Text(t("An WebUntis senden?", "Send to WebUntis?"), fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold, color = sp.text1)
            }
        }, confirmButton = { TextButton(onClick = {
            confirmation = false; sending = true
            scope.launch { result = session.store.request { session.repository.reportAbsence(credentials, report) }; sending = false }
        }) { Text(t("Senden", "Send"), color = sp.accent, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold) } }, dismissButton = { TextButton(onClick = { confirmation = false }) { Text(t("Zurück", "Back"), color = sp.text2) } })
    } else SpDialog(onDismissRequest = { if (!sending) onDismiss(result == NativeAbsenceReport.Result.SENT || result == NativeAbsenceReport.Result.UNCERTAIN) }, title = { Text(t("Abwesenheit melden", "Report absence")) }, text = {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (sending) { LinearProgressIndicator(Modifier.fillMaxWidth(), color = sp.accent, trackColor = sp.nested); Text(t("Wird gesendet …", "Sending …"), color = sp.text2) }
            else if (result != null) Banner(when (result) {
                NativeAbsenceReport.Result.SENT -> t("Die Abwesenheit wurde gemeldet.", "The absence was reported.")
                NativeAbsenceReport.Result.AUTH -> t("Sitzung oder Schülerkonto nicht verfügbar. Bitte erneut anmelden.", "Session or student account unavailable. Sign in again.")
                NativeAbsenceReport.Result.PERMISSION -> t("Die Schule erlaubt diese Meldung nicht.", "The school does not allow this report.")
                NativeAbsenceReport.Result.REJECTED -> t("WebUntis hat die Meldung abgelehnt.", "WebUntis rejected the report.")
                NativeAbsenceReport.Result.INVALID -> t("Die Eingaben sind ungültig.", "The input is invalid.")
                else -> t("Das Ergebnis ist unklar. Prüfe WebUntis, bevor du erneut meldest.", "The result is uncertain. Check WebUntis before reporting again.")
            }, error = result != NativeAbsenceReport.Result.SENT) else {
                SpField(start, { start = it }, t("Von (JJJJ-MM-TT)", "From (YYYY-MM-DD)"))
                SpField(end, { end = it }, t("Bis (JJJJ-MM-TT)", "To (YYYY-MM-DD)"))
                SwitchRow(t("Ganzer Tag", "Whole day"), checked = fullDay) { fullDay = it }
                if (!fullDay) {
                    SpField(from, { from = it }, t("Beginn (HH:MM)", "Start (HH:MM)"))
                    SpField(until, { until = it }, t("Ende (HH:MM)", "End (HH:MM)"))
                }
                Text(t("Grund", "Reason"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    NativeAbsenceReport.reasons.forEach { option ->
                        Pill(reasonLabel(option), reason == option, { reason = option })
                    }
                }
                SpField(note, { if (it.length <= 1000) note = it }, t("Notiz (optional)", "Note (optional)"))
                if (report == null) Banner(t("Bitte gültige Daten und einen gültigen Zeitraum eingeben.", "Enter valid dates and an ordered time range."), error = true)
            }
        }
    }, confirmButton = {
        if (result == null && !sending) TextButton(enabled = report != null, onClick = { confirmation = true }) { Text(t("Weiter", "Continue"), color = if (report != null) sp.accent else sp.text2) }
        else if (!sending) TextButton(onClick = { onDismiss(result == NativeAbsenceReport.Result.SENT || result == NativeAbsenceReport.Result.UNCERTAIN) }) { Text(t("Schließen", "Close"), color = sp.accent) }
    }, dismissButton = { if (result == null && !sending) TextButton(onClick = { onDismiss(false) }) { Text(t("Abbrechen", "Cancel"), color = sp.text2) } })
}
