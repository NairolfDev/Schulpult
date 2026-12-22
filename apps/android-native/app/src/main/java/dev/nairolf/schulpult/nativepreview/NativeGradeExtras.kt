package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import org.json.JSONObject
import java.time.LocalDate

/** Verlauf und CSV wie lib/features/grades und lib/core/services/csv_export.dart. */
internal object NativeGradeExtras {
    data class Point(val date: LocalDate, val grade: Double, val subject: String)

    /** Alle Ergebnisse (ohne übersprungene), nach Datum aufsteigend; Prozent wird mit dem Schlüssel des Fachs umgerechnet. */
    fun trend(entries: List<JSONObject>, cutoffs: (String) -> List<Double>): List<Point> = entries.mapNotNull { e ->
        if (e.optString("status") == "skipped") return@mapNotNull null
        val subject = e.optString("subject")
        val grade = result(e, "actualGrade", "actualPercent", cutoffs(subject)) ?: return@mapNotNull null
        val date = runCatching { LocalDate.parse(e.optString("date").take(10)) }.getOrNull() ?: return@mapNotNull null
        Point(date, grade, subject)
    }.sortedBy { it.date }

    private fun result(e: JSONObject, gradeKey: String, percentKey: String, cutoffs: List<Double>): Double? =
        NativeGradeMath.number(e, gradeKey) ?: NativeGradeMath.number(e, percentKey)?.let { NativeGradeMath.grade(it, cutoffs) }

    private fun cell(value: String) = if (value.any { it in ";\"\n\r" }) "\"" + value.replace("\"", "\"\"") + "\"" else value

    /** `;`-getrennt mit BOM wie CsvExport.grades; Spalten: Datum, Fach, Kategorie, Titel, Einschätzung, Ergebnis, Status. */
    fun csv(entries: List<JSONObject>, cutoffs: (String) -> List<Double>, category: (String) -> String, header: List<String>, pending: String, english: Boolean): String {
        fun num(v: Double?) = v?.let { String.format(java.util.Locale.ROOT, "%.2f", it).let { s -> if (english) s else s.replace('.', ',') } }.orEmpty()
        val rows = entries.sortedBy { it.optString("date").take(10) }.map { e ->
            val subject = e.optString("subject"); val long = e.optString("subjectLongName")
            val key = cutoffs(subject)
            listOf(e.optString("date").take(10), if (long.isNotEmpty()) "$long ($subject)" else subject, category(e.optString("category")), e.optString("title"),
                num(result(e, "estimateGrade", "estimatePercent", key)), num(result(e, "actualGrade", "actualPercent", key)),
                if (NativeGradeMath.number(e, "actualGrade") != null || NativeGradeMath.number(e, "actualPercent") != null) "" else pending)
        }
        return "\uFEFF" + (listOf(header) + rows).joinToString("") { it.joinToString(";") { c -> cell(c) } + "\n" }
    }
}

/** Notenverlauf: Note 1 oben, Note 5 unten. */
@Composable
internal fun GradeTrendChart(points: List<NativeGradeExtras.Point>, label: (LocalDate) -> String) {
    val line = sp.accent; val grid = sp.border; val ground = sp.surface
    Row(Modifier.fillMaxWidth().height(170.dp)) {
        Column(Modifier.fillMaxHeight().padding(end = 6.dp), verticalArrangement = Arrangement.SpaceBetween) { (1..5).forEach { Text("$it", style = MaterialTheme.typography.labelSmall, color = sp.text2) } }
        Canvas(Modifier.weight(1f).fillMaxHeight()) {
            val first = points.first().date.toEpochDay(); val span = (points.last().date.toEpochDay() - first).coerceAtLeast(1)
            fun x(p: NativeGradeExtras.Point) = (p.date.toEpochDay() - first).toFloat() / span * size.width
            fun y(g: Double) = ((g - 1) / 4).toFloat().coerceIn(0f, 1f) * size.height
            (0..4).forEach { drawLine(grid, Offset(0f, it * size.height / 4), Offset(size.width, it * size.height / 4)) }
            val path = Path().apply { points.forEachIndexed { i, p -> if (i == 0) moveTo(x(p), y(p.grade)) else lineTo(x(p), y(p.grade)) } }
            val fill = Path().apply {
                addPath(path)
                lineTo(x(points.last()), size.height)
                lineTo(x(points.first()), size.height)
                close()
            }
            drawPath(fill, line.copy(alpha = 0.12f))
            drawPath(path, line, style = Stroke(width = 4.5f, cap = androidx.compose.ui.graphics.StrokeCap.Round))
            points.forEach {
                drawCircle(ground, 10f, Offset(x(it), y(it.grade)))
                drawCircle(line, 7f, Offset(x(it), y(it.grade)))
            }
        }
    }
    Row(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
        Text(label(points.first().date), style = MaterialTheme.typography.labelSmall, color = sp.text2); Text(label(points.last().date), style = MaterialTheme.typography.labelSmall, color = sp.text2)
    }
}
