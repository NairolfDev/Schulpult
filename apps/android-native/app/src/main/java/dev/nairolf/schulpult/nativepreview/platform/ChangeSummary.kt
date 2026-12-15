package dev.nairolf.schulpult.nativepreview.platform

import org.json.JSONArray
import org.json.JSONObject

/** What changed between two background fetches, by kind of event. */
/** The four kinds match Flutter's notifyCancellations, notifySubstitutions (incl. extra lessons), notifyRoomChanges and notifyNewExams. */
internal data class ChangeSummary(val cancelled: Int = 0, val changed: Int = 0, val extra: Int = 0, val exams: Int = 0, val rooms: Int = 0) {
    val isEmpty get() = this == ChangeSummary()

    /** Short notification text, e.g. "2 Entfälle, 1 Supplierung". Empty when nothing is known. */
    fun text(de: Boolean): String = listOfNotNull(
        part(cancelled, de, "Entfall", "Entfälle", "cancellation", "cancellations"),
        part(changed, de, "Supplierung", "Supplierungen", "substitution", "substitutions"),
        part(extra, de, "Zusatzstunde", "Zusatzstunden", "extra lesson", "extra lessons"),
        part(exams, de, "neue Prüfung", "neue Prüfungen", "new exam", "new exams"),
        part(rooms, de, "Raum\u00e4nderung", "Raum\u00e4nderungen", "room change", "room changes"),
    ).joinToString(", ")

    /** Drops the kinds the user switched off. */
    fun only(cancellations: Boolean, substitutions: Boolean, roomChanges: Boolean, newExams: Boolean) = ChangeSummary(
        if (cancellations) cancelled else 0, if (substitutions) changed else 0, if (substitutions) extra else 0, if (newExams) exams else 0, if (roomChanges) rooms else 0)

    private fun part(n: Int, de: Boolean, d1: String, dn: String, e1: String, en: String) =
        if (n <= 0) null else "$n " + if (de) (if (n == 1) d1 else dn) else (if (n == 1) e1 else en)

    companion object {
        private fun lessons(payload: JSONObject?): Map<String, Pair<String, String>> {
            val result = LinkedHashMap<String, Pair<String, String>>()
            val days = payload?.optJSONArray("days") ?: return result
            for (d in 0 until days.length()) {
                val rows = days.optJSONObject(d)?.optJSONArray("lessons") ?: continue
                for (i in 0 until rows.length()) {
                    val l = rows.optJSONObject(i) ?: continue
                    result[l.optString("s") + "|" + l.optString("sub")] = l.optString("st") to l.optString("room")
                }
            }
            return result
        }

        private fun ids(rows: JSONArray?): Set<String> =
            (0 until (rows?.length() ?: 0)).mapNotNull { rows?.optJSONObject(it)?.let { o -> o.optString("id").ifBlank { o.optString("name") + o.optString("date") + o.optString("dueDate") } } }.toSet()

        /** Lessons that turned cancelled, changed (room or other) or extra since [old]; exams not in [oldExams] (null: unknown, not counted). */
        fun diff(old: JSONObject?, new: JSONObject, oldExams: JSONArray?, newExams: JSONArray?): ChangeSummary {
            val before = lessons(old)
            var cancelled = 0; var changed = 0; var extra = 0; var rooms = 0
            for ((key, now) in lessons(new)) {
                val was = before[key]
                if (was == now) continue
                when (now.first) {
                    "cancelled" -> cancelled++
                    "changed" -> if (was != null && was.second != now.second) rooms++ else changed++
                    "extra" -> extra++
                }
            }
            fun added(a: JSONArray?, b: JSONArray?) = if (a == null || b == null) 0 else (ids(b) - ids(a)).size
            return ChangeSummary(cancelled, changed, extra, added(oldExams, newExams), rooms)
        }
    }
}
