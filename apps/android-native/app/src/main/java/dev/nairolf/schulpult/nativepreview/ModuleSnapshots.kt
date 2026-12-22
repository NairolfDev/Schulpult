package dev.nairolf.schulpult.nativepreview

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.time.Instant

/** Parsing and local storage for optional WebUntis modules. */
internal object ModuleParsers {
    private fun array(value: Any?, keys: List<String>): JSONArray? {
        if (value is JSONArray) return value
        if (value !is JSONObject) return null
        val data = value.opt("data")
        if (data is JSONArray) return data
        val obj = if (data is JSONObject) data else value
        return keys.firstNotNullOfOrNull { obj.optJSONArray(it) }
    }
    fun records(text: String, keys: List<String>): JSONArray? = array(JSONTokener(text).nextValue(), keys)
    /** Posteingang; Nachrichten mit Lesebestätigung liefert WebUntis getrennt in `readConfirmationMessages`. */
    fun messages(text: String): JSONArray? {
        val root = JSONTokener(text).nextValue()
        val inbox = array(root, listOf("incomingMessages", "messages", "items", "rows"))
        val confirm = array(root as? JSONObject, listOf("readConfirmationMessages"))
        if (inbox == null && confirm == null) return null
        val seen = mutableSetOf<Long>()
        return JSONArray().also { out ->
            listOfNotNull(confirm, inbox).distinct().forEach { rows ->
                for (i in 0 until rows.length()) rows.optJSONObject(i)?.let { if (seen.add(it.optLong("id"))) out.put(if (rows === confirm && root is JSONObject) JSONObject(it.toString()).put("needsConfirmation", true) else it) }
            }
        }
    }
    fun homework(text: String): JSONArray? {
        val root = JSONTokener(text).nextValue()
        val rows = array(root, listOf("homeworks", "items", "rows")) ?: return null
        val data = (root as? JSONObject)?.optJSONObject("data") ?: root as? JSONObject
        val lessons = data?.optJSONArray("lessons")
        val subjects = mutableMapOf<Long, String>()
        if (lessons != null) for (i in 0 until lessons.length()) {
            val row = lessons.optJSONObject(i) ?: continue
            subjects[row.optLong("id")] = row.optString("subject")
        }
        val result = JSONArray()
        for (i in 0 until rows.length()) {
            val row = rows.optJSONObject(i) ?: continue
            val copy = JSONObject(row.toString())
            if (copy.optString("subject").isBlank()) copy.put("subject", subjects[copy.optLong("lessonId")].orEmpty())
            result.put(copy)
        }
        return result
    }
}

/** Gespeicherte Schuldaten des aktiven Profils für Seiten und Widgets; liest nur aus dem gemeinsamen [SchoolStore]. */
internal object ModuleSnapshots {
    const val PREFS = "widget_modules"
    private fun prefs(context: Context) = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun activeScope(context: Context) = prefs(context).getString("active", null)

    fun activate(context: Context, scope: String, c: Credentials) {
        val changed = activeScope(context) != scope
        prefs(context).edit().putString("active", scope).putString("activeProfile", NativeProfileSync.profileId(c.server, c.school, c.username)).apply()
        if (changed) PlatformHooks.refreshWidgets(context) // widgets show the new profile's saved modules immediately
    }
    fun deactivate(context: Context) { prefs(context).edit().remove("active").remove("activeProfile").apply() }
    /** The settings profile id (see [NativeProfileSync.profileId]) of the active profile, for per-profile settings read by widgets. */
    fun activeProfile(context: Context): String? = prefs(context).getString("activeProfile", null)

    /** `{"at":…,"items":[…]}` oder null, wenn der Teil noch nie geladen wurde. */
    fun load(context: Context, name: String): JSONObject? {
        val store = SchoolHub.get(context).store // zuerst, damit alte Daten vor dem Lesen übernommen sind
        return activeScope(context)?.let { read(store, it, name) }
    }

    fun read(store: SchoolStore, scope: String, name: String): JSONObject? = try {
        when (name) {
            "absence_ledger" -> read(store, scope, SchoolPart.ABSENCES.key)
            "absence_calendar" -> {
                val parts = mapOf("year" to SchoolPart.YEAR, "grid" to SchoolPart.GRID, "holidays" to SchoolPart.HOLIDAYS, "appData" to SchoolPart.APP_DATA, "pageConfig" to SchoolPart.PAGE_CONFIG)
                    .mapNotNull { (field, part) -> store.peek(scope, part.key)?.let { field to it } }
                if (parts.isEmpty()) null else JSONObject().put("at", parts.minOf { it.second.at }.toString())
                    .put("items", JSONArray().put(JSONObject().also { all -> parts.forEach { (field, saved) -> all.put(field, JSONTokener(saved.json).nextValue()) } }))
            }
            else -> store.peek(scope, name)?.let { JSONObject().put("at", it.at.toString()).put("items", JSONArray(it.json)) }
        }
    } catch (_: Exception) { null }
}

/** Übernimmt Wochen und Module aus den SharedPreferences bis 5.0.1 mit ihrer Zeit. Eduvidual folgt je Eintrag in [EduvidualCache]. */
internal object LegacyCache {
    private val moduleKey = Regex("([0-9a-f]{64}):(.+)")

    fun adopt(store: SchoolStore, weekly: Map<String, *>, modules: Map<String, *>) {
        weekly.forEach { (key, value) ->
            val (scope, week) = moduleKey.matchEntire(key)?.destructured ?: return@forEach
            WeeklyTimetableCache.decode(value as? String)?.let { store.adopt(scope, SchoolSession.weekKey(week), LessonJson.encode(it.lessons), it.fetchedAt) }
        }
        // Das Fehlzeiten-Verzeichnis deckt das ganze Schuljahr ab und hat Vorrang vor „absences“.
        modules.entries.sortedByDescending { it.key.endsWith(":absence_ledger") }.forEach { (key, value) ->
            val (scope, name) = moduleKey.matchEntire(key)?.destructured ?: return@forEach
            runCatching {
                val row = JSONObject(value as String)
                val at = Instant.parse(row.getString("at"))
                val items = row.getJSONArray("items")
                if (name != "absence_calendar") store.adopt(scope, if (name == "absence_ledger") SchoolPart.ABSENCES.key else name, items.toString(), at)
                else mapOf("year" to SchoolPart.YEAR, "grid" to SchoolPart.GRID, "holidays" to SchoolPart.HOLIDAYS, "appData" to SchoolPart.APP_DATA, "pageConfig" to SchoolPart.PAGE_CONFIG).forEach { (field, part) ->
                    items.getJSONObject(0).opt(field)?.takeIf { it is JSONObject || it is JSONArray }?.let { store.adopt(scope, part.key, (if (it is JSONObject) NativeProfileDetails.slim(part, it) else it).toString(), at) }
                }
            }
        }
    }

    fun migrate(context: Context, store: SchoolStore) {
        val weekly = context.getSharedPreferences("weekly_timetable", Context.MODE_PRIVATE)
        val modules = context.getSharedPreferences(ModuleSnapshots.PREFS, Context.MODE_PRIVATE)
        val old = modules.all.keys.filter { moduleKey.matches(it) }
        if (weekly.all.isEmpty() && old.isEmpty()) return
        adopt(store, weekly.all, modules.all)
        weekly.edit().clear().apply()
        modules.edit().also { edit -> old.forEach(edit::remove) }.apply()
    }
}
