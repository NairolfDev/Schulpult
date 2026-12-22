package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject

/**
 * Further Flutter settings in the shared `settings` document: reminder times, reminder switches, the four background-change
 * types, the absence limit and deadline. Values are JSON text as in Flutter ("405", "true"). Device-only settings
 * (calendarSync, syncToWatch, backgroundSyncEnabled ...) are never synced, like Flutter's SyncShape.deviceSettings.
 * remindNextLesson and liveLesson live in their own stores; the caller maps them via [LOCAL_SWITCHES] and enables them only with notification permission ([Result.blocked] drives the hint).
 */
internal object NativeSettingsSync {
    private enum class Kind { INT, BOOL, LOOK, COLORS }
    private class Field(val name: String, val pref: String, val kind: Kind, val default: String, val range: IntRange = 0..0, val perProfile: Boolean = false, val notifies: Boolean = false)

    private val fields = listOf(
        // JSON-Text mit Anführungszeichen wie themeMode. Ohne eigene Wahl wird nichts gesendet, damit der Standard nie die Wahl eines anderen Geräts ersetzt.
        Field("look", "look", Kind.LOOK, ""),
        Field("subjectColorSource", "subjectColorSource", Kind.COLORS, ""),
        Field("remindBriefingMinutes", "remindBriefingMinutes", Kind.INT, "405", 0..1439),
        Field("remindEveningMinutes", "remindEveningMinutes", Kind.INT, "1080", 0..1439),
        Field("remindExamDays", "remindExamDays", Kind.INT, "1", 1..7),
        Field("remindNextLessonLead", "remindNextLessonLead", Kind.INT, "5", 2..15),
        Field("absenceThresholdHours", "absenceThresholdHours", Kind.INT, "32", 1..500, perProfile = true),
        Field("excuseDeadlineDays", "excuseDeadlineDays", Kind.INT, "7", 1..60, perProfile = true),
        Field("remindBriefing", "plannerReminder_briefing", Kind.BOOL, "false", notifies = true),
        Field("remindExams", "plannerReminder_exams", Kind.BOOL, "false", notifies = true),
        Field("remindHomework", "plannerReminder_homework", Kind.BOOL, "false", notifies = true),
        Field("remindTodos", "plannerReminder_todos", Kind.BOOL, "false", notifies = true),
        Field("remindExcuse", "plannerReminder_excuse", Kind.BOOL, "false", notifies = true),
        Field("remindNextLesson", "remindNextLesson", Kind.BOOL, "false", notifies = true),
        Field("liveLesson", "liveLesson", Kind.BOOL, "false", notifies = true),
        Field("notifyCancellations", "notifyCancellations", Kind.BOOL, "true"),
        Field("notifySubstitutions", "notifySubstitutions", Kind.BOOL, "true"),
        Field("notifyRoomChanges", "notifyRoomChanges", Kind.BOOL, "true"),
        Field("notifyNewExams", "notifyNewExams", Kind.BOOL, "true"),
    )

    /** Synced switches stored outside the main preferences (NextLessonReminderScheduler, LessonNotification). */
    val LOCAL_SWITCHES = setOf("remindNextLesson", "liveLesson")

    fun accepts(field: String) = fields.any { it.name == field }
    private fun key(f: Field, profile: String?) = if (f.perProfile) profile?.let { "${f.pref}:$it" } else f.pref

    private fun valid(f: Field, raw: String?): String? = when (f.kind) {
        Kind.BOOL -> raw?.trim()?.takeIf { it == "true" || it == "false" }
        Kind.LOOK -> raw?.trim()?.removeSurrounding("\"")?.takeIf { key -> Look.entries.any { it.key == key } }?.let(JSONObject::quote)
        Kind.COLORS -> raw?.trim()?.removeSurrounding("\"")?.takeIf { it == "units" || it == SubjectColors.WEBUNTIS }?.let(JSONObject::quote)
        Kind.INT -> raw?.trim()?.toIntOrNull()?.takeIf { it in f.range }?.toString()
    }

    /** Current local values as Flutter JSON text. Profile settings are left out without an active [profile]. */
    fun local(prefs: Map<String, *>, profile: String?): Map<String, String> = fields.mapNotNull { f ->
        val key = key(f, profile) ?: return@mapNotNull null
        f.name to (valid(f, prefs[key]?.toString()) ?: f.default.ifEmpty { return@mapNotNull null })
    }.toMap()

    /** Entries to send: a value that differs from the last known one counts as edited now; a first sighting loses against anything remote. */
    fun prepare(local: Map<String, String>, known: Map<String, NativeProfileSync.Entry>, now: Long): Map<String, NativeProfileSync.Entry> =
        local.mapValues { (name, value) ->
            val old = known[name]
            when {
                // Der Look ist nur da, wenn er hier gewählt wurde: Das zählt sofort als Änderung.
                old == null -> NativeProfileSync.Entry(if (name == "look" || name == "subjectColorSource") now else 0, value)
                old.value != value -> NativeProfileSync.Entry(maxOf(now, old.timestamp + 1), value)
                else -> old
            }
        }

    class Result(val writes: Map<String, Any>, val entries: Map<String, NativeProfileSync.Entry>, val blocked: Boolean = false)

    /**
     * Preferences to write after a merge: only valid values that differ and won against what we sent.
     * Switching a reminder on needs [canNotify] (notification permission); otherwise it stays off locally.
     */
    fun apply(merged: Map<String, NativeProfileSync.Entry>, sent: Map<String, NativeProfileSync.Entry>, local: Map<String, String>, profile: String?, canNotify: Boolean): Result {
        val writes = mutableMapOf<String, Any>()
        val entries = sent.toMutableMap()
        var blocked = false
        for (f in fields) {
            val prefKey = key(f, profile) ?: continue
            val m = merged[f.name] ?: continue
            val mine = sent[f.name]
            if (mine != null && m == mine) continue
            val value = valid(f, m.value) ?: continue
            if (value == local[f.name]) { entries[f.name] = m; continue }
            if (f.notifies && value == "true" && !canNotify) { blocked = true; continue }
            writes[prefKey] = when (f.kind) { Kind.BOOL -> value.toBoolean(); Kind.INT -> value.toInt(); Kind.LOOK, Kind.COLORS -> value.removeSurrounding("\"") }
            entries[f.name] = m
        }
        return Result(writes, entries, blocked)
    }

    fun encode(entries: Map<String, NativeProfileSync.Entry>): String =
        JSONObject().also { out -> entries.forEach { (k, e) -> out.put(k, JSONObject().put("t", e.timestamp).put("v", e.value)) } }.toString()

    fun decode(text: String?): Map<String, NativeProfileSync.Entry> = runCatching {
        val json = JSONObject(text ?: return emptyMap())
        json.keys().asSequence().filter(::accepts).associateWith { json.getJSONObject(it).let { e -> NativeProfileSync.Entry(e.getLong("t"), e.optString("v")) } }
    }.getOrDefault(emptyMap())
}
