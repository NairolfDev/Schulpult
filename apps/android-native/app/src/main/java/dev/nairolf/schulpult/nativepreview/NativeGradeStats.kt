package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.roundToInt

/** Fach-Zusammenfassung, Treffsicherheit und Kategorie-Schnitte wie GradeCalculator in lib/core/services/grade_calculator.dart. */
internal object NativeGradeStats {
    data class Subject(val subject: String, val average: Double?, val rounded: Int?, val graded: Int, val pending: Int)
    data class Pair(val estimate: Double, val actual: Double, val entry: JSONObject)
    data class SelfAssessment(val pairs: List<Pair>, val meanError: Double, val meanAbsoluteError: Double, val hitRate: Double, val perSubject: Map<String, Double>) {
        val isEmpty get() = pairs.isEmpty()
        /** 0..100 aus dem mittleren absoluten Fehler. */
        val accuracy get() = if (isEmpty) 0.0 else (100 * (1 - meanAbsoluteError / 4)).coerceIn(0.0, 100.0)
        /** Einschätzung minus Ergebnis auf −3..+3 gerundet; Index 0 = −3. */
        fun buckets(): List<Int> = IntArray(7).also { c -> pairs.forEach { c[(it.estimate - it.actual).roundToInt().coerceIn(-3, 3) + 3]++ } }.toList()
    }

    /** x,5 rundet auf die schlechtere Note. */
    fun rounded(average: Double) = floor(average + 0.5).toInt().coerceIn(1, 5)

    private fun grade(e: JSONObject, gradeKey: String, percentKey: String, cutoffs: List<Double>) =
        NativeGradeMath.number(e, gradeKey) ?: NativeGradeMath.number(e, percentKey)?.let { NativeGradeMath.grade(it, cutoffs) }

    fun subject(entries: List<JSONObject>, subject: String, weights: List<Double>, cutoffs: List<Double>): Subject {
        val own = entries.filter { it.optString("subject") == subject && it.optString("status") != "skipped" }
        val graded = own.count { grade(it, "actualGrade", "actualPercent", cutoffs) != null }
        val average = NativeGradeMath.average(entries, subject, weights, cutoffs)
        return Subject(subject, average, average?.let(::rounded), graded, own.size - graded)
    }

    fun selfAssessment(entries: List<JSONObject>, cutoffs: (String) -> List<Double>): SelfAssessment {
        val pairs = entries.filter { it.optString("status") != "skipped" }.mapNotNull { e ->
            val key = cutoffs(e.optString("subject"))
            val estimate = grade(e, "estimateGrade", "estimatePercent", key) ?: return@mapNotNull null
            val actual = grade(e, "actualGrade", "actualPercent", key) ?: return@mapNotNull null
            Pair(estimate, actual, e)
        }.sortedBy { it.entry.optString("date").take(10) }
        if (pairs.isEmpty()) return SelfAssessment(emptyList(), 0.0, 0.0, 0.0, emptyMap())
        val errors = pairs.map { it.estimate - it.actual }
        return SelfAssessment(pairs, errors.average(), errors.map(::abs).average(), errors.count { abs(it) <= 0.5 }.toDouble() / pairs.size,
            pairs.groupBy { it.entry.optString("subject") }.mapValues { (_, p) -> p.map { abs(it.estimate - it.actual) }.average() })
    }

    /** Mittel je Kategorie (nur mit Ergebnis) und Anzahl, beste zuerst. */
    fun categories(entries: List<JSONObject>, cutoffs: (String) -> List<Double>): List<Triple<String, Double, Int>> =
        entries.filter { it.optString("status") != "skipped" }.mapNotNull { e ->
            grade(e, "actualGrade", "actualPercent", cutoffs(e.optString("subject")))?.let { e.optString("category") to it }
        }.groupBy({ it.first }, { it.second }).map { (c, g) -> Triple(c, g.average(), g.size) }.sortedBy { it.second }

    /** Note 1..5 als Anteil 0..1 (1 = 0, 5 = 1); Werte außerhalb werden begrenzt. */
    fun unit(grade: Double): Float = ((grade - 1) / 4).toFloat().coerceIn(0f, 1f)

    /** Streudiagramm: (Einschätzung, Ergebnis) je Paar als Anteile 0..1; die Diagonale x = y ist die perfekte Einschätzung. */
    fun scatter(pairs: List<Pair>): List<kotlin.Pair<Float, Float>> = pairs.map { unit(it.estimate) to unit(it.actual) }
}
