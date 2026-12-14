package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt

internal object NativeAbsenceStats {
    enum class Status { EXCUSED, OPEN, UNKNOWN }
    data class Entry(val start: LocalDate, val end: LocalDate, val from: Int, val until: Int, val status: Status,
                     val reason: String, val note: String, val deadline: LocalDate?)
    data class Calendar(val start: LocalDate, val end: LocalDate, val slots: List<Pair<Int, Int>>, val holidays: List<ClosedRange<LocalDate>>,
                        val yearFallback: Boolean, val holidaysMissing: Boolean)

    fun date(value: Any?): LocalDate? {
        val text = value?.toString()?.take(10)?.replace("-", "").orEmpty()
        if (text.length != 8 || !text.all(Char::isDigit)) return null
        return runCatching { LocalDate.parse(text, DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull()
    }

    private fun minutes(value: Int): Int = if (value in 0..2359 && value % 100 < 60) value / 100 * 60 + value % 100 else 0
    private fun JSONArray?.objects(): List<JSONObject> = if (this == null) emptyList() else (0 until length()).mapNotNull(::optJSONObject)

    fun calendar(today: LocalDate, year: JSONObject?, grid: JSONArray?, holidays: JSONArray?): Calendar {
        val defaultStart = LocalDate.of(today.year - if (today.monthValue < 9) 1 else 0, 9, 1)
        val proposedStart = date(year?.opt("startDate") ?: year?.optJSONObject("dateRange")?.opt("start"))
        val proposedEnd = date(year?.opt("endDate") ?: year?.optJSONObject("dateRange")?.opt("end"))
        val fallback = proposedStart == null || proposedEnd == null || proposedEnd.isBefore(proposedStart)
        val slots = grid.objects().flatMap { row -> row.optJSONArray("timeUnits")?.objects() ?: listOf(row) }
            .map { Triple(it.optString("name"), minutes(it.optInt("startTime")), minutes(it.optInt("endTime"))) }
            .filter { it.third > it.second }.distinct().map { it.second to it.third }
        val breaks = holidays.objects().mapNotNull {
            val start = date(it.opt("startDate")) ?: return@mapNotNull null
            val end = date(it.opt("endDate"))?.takeUnless { end -> end.isBefore(start) } ?: return@mapNotNull null
            start..end
        }
        return Calendar(if (fallback) defaultStart else requireNotNull(proposedStart),
            if (fallback) defaultStart.plusYears(1).withMonth(7).withDayOfMonth(15) else requireNotNull(proposedEnd),
            slots, breaks, fallback, holidays == null)
    }

    fun entries(rows: JSONArray): List<Entry> = rows.objects().mapNotNull { item ->
        val start = date(item.opt("startDate")) ?: return@mapNotNull null
        val end = date(item.opt("endDate"))?.takeUnless { it.isBefore(start) } ?: start
        val status = when ((item.opt("isExcused")?.takeUnless { it === JSONObject.NULL } ?: item.opt("excused"))?.toString()?.lowercase()) {
            "true", "1" -> Status.EXCUSED
            "false", "0" -> Status.OPEN
            else -> Status.UNKNOWN
        }
        val endTime = item.optInt("endTime")
        Entry(start, end, minutes(item.optInt("startTime")), if (endTime == 0) 1440 else minutes(endTime), status,
            item.optString("reason").ifBlank { item.optString("reasonName") }, item.optString("text"), date(item.opt("deadline")))
    }.sortedByDescending { it.start }

    /** Fehlstunden dieses Eintrags an genau einem Tag; 0 an Wochenenden, in den Ferien und außerhalb des Eintrags. */
    fun unitsOn(entry: Entry, day: LocalDate, calendar: Calendar): Int {
        if (day.isBefore(entry.start) || day.isAfter(entry.end)) return 0
        if (day.dayOfWeek == DayOfWeek.SATURDAY || day.dayOfWeek == DayOfWeek.SUNDAY || calendar.holidays.any { day in it }) return 0
        val from = if (day == entry.start) entry.from else 0
        val until = if (day == entry.end) entry.until else 1440
        if (calendar.slots.isEmpty()) {
            val overlap = minOf(until, 1020) - maxOf(from, 480)
            return if (overlap > 0) (overlap / 50.0).roundToInt().coerceAtLeast(1) else 0
        }
        return calendar.slots.count { (a, b) -> (minOf(until, b) - maxOf(from, a)) * 2 >= b - a }
    }

    /** Alle Schultage mit Fehlstunden, die der Eintrag abdeckt (mehrtägige Einträge einzeln). */
    fun days(entry: Entry, calendar: Calendar): List<LocalDate> =
        generateSequence(entry.start) { it.plusDays(1) }.takeWhile { !it.isAfter(entry.end) }.take(400).filter { unitsOn(entry, it, calendar) > 0 }.toList()

    fun units(entry: Entry, calendar: Calendar): Int = days(entry, calendar).sumOf { unitsOn(entry, it, calendar) }
}
