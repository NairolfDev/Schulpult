package dev.nairolf.schulpult.nativepreview

/** Zeilenraster des Wochenplans: eine Zeile je Stundenbeginn, Pausen als Lücke, Doppelstunden über mehrere Zeilen. */
internal object WeekLayout {
    data class Row(val start: Int, val end: Int)

    fun minutes(hhmm: Int) = hhmm / 100 * 60 + hhmm % 100

    fun rows(lessons: List<Lesson>): List<Row> {
        val starts = lessons.filter { it.end > it.start }.map { minutes(it.start) }.distinct().sorted()
        return starts.mapIndexed { i, s ->
            val longest = lessons.filter { minutes(it.start) == s }.maxOf { minutes(it.end) }
            Row(s, minOf(longest, starts.getOrNull(i + 1) ?: longest))
        }
    }

    /** Erste und letzte Zeile, die die Stunde belegt; null, wenn sie nicht im Raster liegt. */
    fun span(rows: List<Row>, lesson: Lesson): IntRange? {
        val first = rows.indexOfFirst { it.start == minutes(lesson.start) }
        if (first < 0) return null
        val end = minutes(lesson.end)
        val last = rows.indexOfLast { it.start < end }.coerceAtLeast(first)
        return first..last
    }

    fun top(rows: List<Row>, index: Int, rowH: Float, gap: Float): Float =
        (0 until index).sumOf { i -> (rowH + if (rows[i].end < rows[i + 1].start) gap else 0f).toDouble() }.toFloat()

    fun height(rows: List<Row>, range: IntRange, rowH: Float, gap: Float): Float = top(rows, range.last, rowH, gap) + rowH - top(rows, range.first, rowH, gap)

    fun total(rows: List<Row>, rowH: Float, gap: Float = 8f): Float = if (rows.isEmpty()) 0f else top(rows, rows.lastIndex, rowH, gap) + rowH

    /** Höhe der Uhrzeit-Linie; null außerhalb des Stundenplans. */
    fun nowY(rows: List<Row>, nowMinute: Int, rowH: Float, gap: Float): Float? {
        rows.forEachIndexed { i, r ->
            if (nowMinute >= r.start && nowMinute < r.end) return top(rows, i, rowH, gap) + (nowMinute - r.start).toFloat() / (r.end - r.start) * rowH
            val next = rows.getOrNull(i + 1)
            if (next != null && nowMinute >= r.end && nowMinute < next.start) return top(rows, i, rowH, gap) + rowH + (if (r.end < next.start) gap / 2 else 0f)
        }
        return null
    }

    data class Placement(val lesson: Lesson, val span: IntRange, val column: Int, val columns: Int)

    /** Verteilt sich überschneidende Stunden eines Tages nebeneinander auf Spalten. */
    fun layoutDay(dayLessons: List<Lesson>, rows: List<Row>): List<Placement> {
        val spanned = dayLessons.mapNotNull { l -> span(rows, l)?.let { l to it } }
            .sortedWith(compareBy({ it.second.first }, { -it.second.last }, { it.first.start }, { -it.first.end }, { it.first.id }))
        if (spanned.isEmpty()) return emptyList()
        val clusters = mutableListOf<MutableList<Pair<Lesson, IntRange>>>()
        var clusterEnd = -1
        for (item in spanned) {
            if (clusters.isEmpty() || item.second.first > clusterEnd) {
                clusters += mutableListOf(item)
                clusterEnd = item.second.last
            } else {
                clusters.last() += item
                clusterEnd = maxOf(clusterEnd, item.second.last)
            }
        }
        return clusters.flatMap { cluster ->
            val laneEnds = mutableListOf<Int>()
            val assigned = cluster.map { (lesson, range) ->
                val lane = laneEnds.indexOfFirst { it < range.first }.let { if (it >= 0) it else laneEnds.size }
                if (lane == laneEnds.size) laneEnds += range.last else laneEnds[lane] = range.last
                Triple(lesson, range, lane)
            }
            val total = laneEnds.size.coerceAtLeast(1)
            assigned.map { (lesson, range, lane) -> Placement(lesson, range, lane, total) }
        }
    }
}
