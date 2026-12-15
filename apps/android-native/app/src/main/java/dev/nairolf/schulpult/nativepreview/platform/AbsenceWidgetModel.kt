package dev.nairolf.schulpult.nativepreview.platform

import dev.nairolf.schulpult.nativepreview.NativeAbsenceStats
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/** Class periods (Unterrichtseinheiten) for the absence widget, counted exactly like the absence screen. */
internal object AbsenceWidgetModel {
    data class Row(val start: LocalDate, val end: LocalDate, val units: Int)
    data class Summary(val open: Int, val excused: Int, val unknown: Int, val limit: Int, val openRows: List<Row>)

    /** Null without a loaded ledger. Newest entries first; only entries inside the school year count. */
    fun summary(ledger: JSONArray?, basis: JSONObject?, limit: Int, today: LocalDate): Summary? {
        if (ledger == null) return null
        val calendar = NativeAbsenceStats.calendar(today, basis?.optJSONObject("year"), basis?.optJSONArray("grid"), basis?.optJSONArray("holidays"))
        val rows = NativeAbsenceStats.entries(ledger).filter { it.start in calendar.start..calendar.end }
            .map { it to NativeAbsenceStats.units(it, calendar) }
        fun sum(status: NativeAbsenceStats.Status) = rows.filter { it.first.status == status }.sumOf { it.second }
        return Summary(sum(NativeAbsenceStats.Status.OPEN), sum(NativeAbsenceStats.Status.EXCUSED), sum(NativeAbsenceStats.Status.UNKNOWN), limit,
            rows.filter { it.first.status == NativeAbsenceStats.Status.OPEN && it.second > 0 }.map { Row(it.first.start, it.first.end, it.second) })
    }
}
