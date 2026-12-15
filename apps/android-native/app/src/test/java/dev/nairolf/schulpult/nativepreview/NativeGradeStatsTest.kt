package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class NativeGradeStatsTest {
    private fun e(s: String, cat: String, date: String, est: Double? = null, act: Double? = null, actPct: Double? = null, status: String = "done") =
        JSONObject().put("subject", s).put("category", cat).put("date", date).put("status", status).also { o ->
            est?.let { o.put("estimateGrade", it) }; act?.let { o.put("actualGrade", it) }; actPct?.let { o.put("actualPercent", it) }
        }
    private val cut = gradeCutoffs
    private val w = gradeDefaults

    @Test fun halfRoundsToTheWorseGrade() {
        assertEquals(3, NativeGradeStats.rounded(2.5)); assertEquals(2, NativeGradeStats.rounded(2.49)); assertEquals(5, NativeGradeStats.rounded(5.4)); assertEquals(1, NativeGradeStats.rounded(0.9))
    }
    @Test fun subjectCountsGradedAndPendingWithoutSkipped() {
        val rows = listOf(e("M", "test", "2026-01-01", act = 2.0), e("M", "oral", "2026-01-02", actPct = 90.0), e("M", "test", "2026-01-03", status = "awaitingResult"), e("M", "test", "2026-01-04", act = 5.0, status = "skipped"), e("D", "test", "2026-01-01", act = 4.0))
        val m = NativeGradeStats.subject(rows, "M", w, cut)
        assertEquals(2, m.graded); assertEquals(1, m.pending)
        assertEquals((20.0 * 2 + 10.0 * 1) / 30, m.average!!, 1e-9)
        assertEquals(2, m.rounded)
        assertNull(NativeGradeStats.subject(listOf(e("X", "test", "2026-01-01")), "X", w, cut).average)
    }
    @Test fun selfAssessmentMatchesFlutterFormulas() {
        val rows = listOf(e("M", "test", "2026-02-01", est = 3.0, act = 2.0), e("M", "test", "2026-01-01", est = 2.0, act = 2.0), e("D", "test", "2026-03-01", est = 1.0, actPct = 60.0), e("D", "test", "2026-03-02", est = 2.0))
        val s = NativeGradeStats.selfAssessment(rows) { cut }
        assertEquals(3, s.pairs.size)
        assertEquals("2026-01-01", s.pairs.first().entry.optString("date"))
        // Fehler: 0, +1, −3 (60 % = Note 4)
        assertEquals(-2.0 / 3, s.meanError, 1e-9); assertEquals(4.0 / 3, s.meanAbsoluteError, 1e-9)
        assertEquals(1.0 / 3, s.hitRate, 1e-9)
        assertEquals(3.0, s.perSubject.getValue("D"), 1e-9)
        assertEquals(100 * (1 - (4.0 / 3) / 4), s.accuracy, 1e-9)
        assertEquals(listOf(1, 0, 0, 1, 1, 0, 0), s.buckets())
        assertTrue(NativeGradeStats.selfAssessment(emptyList()) { cut }.isEmpty)
    }
    @Test fun categoriesAreSortedBestFirst() {
        val rows = listOf(e("M", "test", "2026-01-01", act = 3.0), e("M", "test", "2026-01-02", act = 1.0), e("M", "oral", "2026-01-03", act = 1.0), e("M", "oral", "2026-01-04", act = 5.0, status = "skipped"))
        val c = NativeGradeStats.categories(rows) { cut }
        assertEquals(listOf("oral", "test"), c.map { it.first }); assertEquals(2, c[1].third); assertEquals(2.0, c[1].second, 1e-9)
    }
    @Test fun scatterNormalizesToUnitSquare() {
        val rows = listOf(e("M", "test", "2026-01-01", est = 1.0, act = 5.0), e("M", "test", "2026-01-02", est = 3.0, act = 3.0))
        val s = NativeGradeStats.selfAssessment(rows) { cut }
        assertEquals(listOf(0f to 1f, 0.5f to 0.5f), NativeGradeStats.scatter(s.pairs))
        assertEquals(1f, NativeGradeStats.unit(9.0)); assertEquals(0f, NativeGradeStats.unit(0.0))
    }
}
