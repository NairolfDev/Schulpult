package dev.nairolf.schulpult.nativepreview

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.security.MessageDigest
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

internal object ModuleSnapshots {
    private const val PREFS = "widget_modules"
    private fun key(c: Credentials): String {
        val identity = listOf(c.server.trim().lowercase().removeSuffix("/"), c.school.trim(), c.username.trim())
            .joinToString("") { "${it.length}:$it" }
        return MessageDigest.getInstance("SHA-256").digest(identity.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }
    }
    fun activate(context: Context, c: Credentials) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val id = key(c)
        val changed = prefs.getString("active", null) != id
        prefs.edit().putString("active", id).putString("activeProfile", NativeProfileSync.profileId(c.server, c.school, c.username)).apply()
        if (changed) PlatformHooks.refreshWidgets(context) // widgets show the new profile's saved modules immediately
    }
    fun save(context: Context, c: Credentials, modules: Map<String, JSONArray?>) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val id = key(c)
        if (prefs.getString("active", null) != id) return
        val edit = prefs.edit()
        modules.forEach { (name, data) -> if (data != null) edit.putString("$id:$name", JSONObject().put("at", Instant.now().toString()).put("items", data).toString()) }
        edit.apply()
        PlatformHooks.refreshWidgets(context)
    }
    /** The settings profile id (see [NativeProfileSync.profileId]) of the active profile, for per-profile settings read by widgets. */
    fun activeProfile(context: Context): String? = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("activeProfile", null)
    /** Saved module of exactly this profile, active or not. */
    fun loadFor(context: Context, c: Credentials, name: String): JSONObject? = try {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString("${key(c)}:$name", null)?.let(::JSONObject)
    } catch (_: Exception) { null }
    fun load(context: Context, name: String): JSONObject? {
        return try {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val active = prefs.getString("active", null) ?: return null
            prefs.getString("$active:$name", null)?.let(::JSONObject)
        } catch (_: Exception) { null }
    }
    fun clear(context: Context) { context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().clear().apply() }
}
