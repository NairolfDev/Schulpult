package dev.nairolf.schulpult.nativepreview

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

/** A week of lessons in the school timezone, expressed as unambiguous UTC instants. */
object WeekIcsExport {
    private val zone = ZoneId.of("Europe/Vienna")
    private val utc = DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'").withZone(ZoneOffset.UTC)

    fun build(lessons: List<Lesson>, stamp: Instant = Instant.now()): String {
        val lines = mutableListOf("BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Schulpult//Timetable//DE", "CALSCALE:GREGORIAN", "METHOD:PUBLISH", "X-WR-CALNAME:Schulpult")
        for (lesson in lessons.filter { it.status != "cancelled" }) {
            val day = LocalDate.parse(lesson.date.toString(), DateTimeFormatter.BASIC_ISO_DATE)
            val start = day.atTime(lesson.start / 100, lesson.start % 100).atZone(zone).toInstant()
            val end = day.atTime(lesson.end / 100, lesson.end % 100).atZone(zone).toInstant()
            require(end > start) { "Invalid lesson time" }
            lines += listOf("BEGIN:VEVENT", "UID:lesson-${lesson.id}-${lesson.date}-${lesson.start}@units", "DTSTAMP:${utc.format(stamp)}", "DTSTART:${utc.format(start)}", "DTEND:${utc.format(end)}")
            val title = lesson.longName.ifBlank { lesson.subject } + if (lesson.status == "exam") " ★" else ""
            lines += "SUMMARY:${escape(title)}"
            if (lesson.room.isNotBlank()) lines += "LOCATION:${escape(lesson.room)}"
            if (lesson.teacher.isNotBlank()) lines += "DESCRIPTION:${escape(lesson.teacher)}"
            lines += "END:VEVENT"
        }
        lines += "END:VCALENDAR"
        return lines.joinToString("\r\n", postfix = "\r\n") { fold(it) }
    }

    private fun escape(value: String) = value.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,")
        .replace("\r\n", "\\n").replace("\r", "\\n").replace("\n", "\\n")

    // Fold on UTF-8 code point boundaries; continuation whitespace counts towards 75 octets.
    private fun fold(line: String): String {
        val out = StringBuilder()
        var bytes = 0
        var index = 0
        while (index < line.length) {
            val cp = line.codePointAt(index)
            val part = String(Character.toChars(cp))
            val size = part.toByteArray(Charsets.UTF_8).size
            if (bytes + size > 75) { out.append("\r\n "); bytes = 1 }
            out.append(part)
            bytes += size
            index += Character.charCount(cp)
        }
        return out.toString()
    }
}
