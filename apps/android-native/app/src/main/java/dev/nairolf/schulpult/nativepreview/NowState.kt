package dev.nairolf.schulpult.nativepreview

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

/** Was gerade ist: laufende Stunde, sonst die nächste heute, sonst frei mit der ersten Stunde des nächsten Schultags. */
internal data class NowState(
    val running: Lesson?, val upcoming: Lesson?, val nextDay: Lesson?,
    /** Rest der laufenden Stunde oder Zeit bis zur nächsten, aufgerundet; 0, wenn heute nichts mehr kommt. */
    val minutes: Int, val passed: Int, val length: Int, val today: java.time.LocalDate,
) {
    val free: Boolean get() = running == null && upcoming == null
    val elapsed: Float get() = if (length > 0) (passed.toFloat() / length).coerceIn(0f, 1f) else 0f
    /** Die Stunde, die der Jetzt-Block zeigt. */
    val shown: Lesson? get() = running ?: upcoming
}

/** Entfallene Stunden zählen nie; bei gleichzeitigen gewinnt die, die stattfindet. */
internal fun nowState(lessons: List<Lesson>, now: LocalDateTime): NowState {
    val today = now.toLocalDate()
    val active = lessons.filter { it.status != "cancelled" && it.end > it.start }.sortedWith(compareBy({ it.date }, { it.start }, { it.id }))
    val todays = active.filter { lessonDay(it) == today }
    val clock = now.hour * 100 + now.minute
    val seconds = now.toLocalTime().toSecondOfDay()
    fun until(hhmm: Int) = ((WeekLayout.minutes(hhmm) * 60 - seconds + 59) / 60).coerceAtLeast(0)
    val running = todays.firstOrNull { it.start <= clock && clock < it.end }
    val upcoming = todays.firstOrNull { it.start >= (running?.end ?: (clock + 1)) }
    val start = running?.let { WeekLayout.minutes(it.start) } ?: 0
    return NowState(
        running, upcoming,
        if (running == null && upcoming == null) active.firstOrNull { lessonDay(it)?.isAfter(today) == true } else null,
        until((running?.end ?: upcoming?.start) ?: 0), if (running != null) seconds / 60 - start else 0,
        running?.let { WeekLayout.minutes(it.end) - start } ?: 0, today,
    )
}

internal fun lessonName(l: Lesson) = l.longName.ifBlank { l.subject }
private fun inRoom(l: Lesson, text: Copy) = lessonName(l) + if (l.room.isBlank()) "" else text(" in Raum ", " in room ") + l.room

/** Zahl und Einheit: „25“ „Minuten“, mehr als zwei Stunden vor Beginn „2:05“ „Stunden“, sonst „Frei“. */
internal fun nowNumber(s: NowState, text: Copy): Pair<String, String> = when {
    s.free -> text("Frei", "Free") to ""
    s.running == null && s.minutes > 120 -> "%d:%02d".format(s.minutes / 60, s.minutes % 60) to text("Stunden", "hours")
    s.minutes == 1 -> "1" to text("Minute", "minute")
    else -> s.minutes.toString() to text("Minuten", "minutes")
}

/** Worauf die Zahl zählt, oder die erste Stunde des nächsten Schultags. */
internal fun nowTarget(s: NowState, text: Copy): String {
    val next = s.upcoming
    return when {
        s.running != null && next == null -> text("bis Schulschluss", "until school ends")
        s.running != null && next!!.start > s.running.end -> text("bis zur Pause, danach ", "until the break, then ") + inRoom(next, text)
        next != null -> text("bis ", "until ") + inRoom(next, text)
        else -> s.nextDay?.let { l ->
            val date = lessonDay(l)!!
            val day = when {
                date == s.today.plusDays(1) -> text("Morgen", "Tomorrow")
                date.isBefore(s.today.plusDays(7)) -> date.format(DateTimeFormatter.ofPattern("EEEE", text.locale))
                else -> date.format(DateTimeFormatter.ofPattern("EEEE, d. MMMM", text.locale))
            }
            "$day, ${clockText(l.start)}: ${inRoom(l, text)}"
        }.orEmpty()
    }
}

/** Vergangener Anteil im Farbblock: so weit abgedunkelt, wie der Text darauf lesbar bleibt. */
internal fun elapsedShade(fill: Color, on: Color): Color =
    listOf(0.10f, 0.07f, 0.04f, 0.02f).map { darker(fill, it) }.firstOrNull { contrast(it, on) >= 4.5f } ?: fill

internal fun contrast(a: Color, b: Color): Float {
    val x = a.luminance(); val y = b.luminance()
    return (maxOf(x, y) + 0.05f) / (minOf(x, y) + 0.05f)
}

/** Breite in dp, die eine Kachel mindestens braucht; die Linie nimmt links Platz weg. */
private fun minTile(look: Look) = if (look == Look.LINIE) 38f else 30f

/** Passt die Woche mit [parallel] gleichzeitigen Stunden noch nebeneinander? Sonst beginnt der Plan mit der Tagesansicht. */
internal fun weekFits(look: Look, days: Int, parallel: Int, widthDp: Float, fontScale: Float): Boolean =
    (widthDp - 50f * fontScale) / (days * parallel.coerceAtLeast(1)) >= minTile(look) * fontScale
