package dev.nairolf.schulpult.nativepreview

import org.json.JSONObject
import org.json.JSONArray
import org.json.JSONTokener

/** Wire format shared with the web and iOS clients. */
object LanguageSync {
    enum class Language { de, en, system }
    data class Entry(val timestamp: Long, val value: String?)

    class State {
        private var shadow: Entry? = null
        private var pending: Entry? = null
        private var observed: Language? = null
        fun prepare(local: Language, now: Long): Entry? {
            if (observed == null) pending = Entry(0, JSONObject.quote(local.name))
            else if (observed != local) pending = Entry(now, JSONObject.quote(local.name))
            observed = local
            return pending ?: shadow
        }
        fun finish(merged: Entry?, fallback: Language): Language {
            val result = language(merged, fallback)
            shadow = merged
            pending = null
            observed = result
            return result
        }
    }
    fun merge(local: Entry?, remote: Entry?): Entry? = when {
        local == null -> remote
        remote == null -> local
        local.timestamp > remote.timestamp -> local
        else -> remote
    }
    fun language(entry: Entry?, fallback: Language): Language {
        return try {
            val parsed = JSONTokener(entry?.value ?: return fallback).nextValue()
            if (parsed !is String) fallback else Language.entries.firstOrNull { it.name == parsed } ?: fallback
        } catch (_: Exception) {
            fallback
        }
    }

    fun read(document: JSONObject): Entry? {
        val fields = document.optJSONObject("fields")?.optJSONObject("languageCode")
            ?.optJSONObject("mapValue")?.optJSONObject("fields") ?: return null
        val raw = fields.optJSONObject("t")?.optString("integerValue", "") ?: return null
        val timestamp = raw.toLongOrNull() ?: return null
        if (timestamp < -9007199254740991L || timestamp > 9007199254740991L) return null
        val v = fields.optJSONObject("v") ?: return null
        val value = when {
            v.opt("stringValue") is String -> v.getString("stringValue")
            v.has("nullValue") && v.isNull("nullValue") -> null
            else -> return null
        }
        return Entry(timestamp, value)
    }
    fun commit(name: String, document: JSONObject, merged: Entry?, remote: Entry?): JSONObject? {
        if (merged == null || merged == remote) return null
        val v = if (merged.value == null) JSONObject().put("nullValue", JSONObject.NULL)
                else JSONObject().put("stringValue", merged.value)
        val entry = JSONObject().put("t", JSONObject().put("integerValue", merged.timestamp.toString())).put("v", v)
        val fields = JSONObject().put("languageCode", JSONObject().put("mapValue", JSONObject().put("fields", entry)))
        val condition = if (document.opt("updateTime") is String) JSONObject().put("updateTime", document.getString("updateTime"))
                        else JSONObject().put("exists", false)
        val write = JSONObject().put("update", JSONObject().put("name", name).put("fields", fields))
            .put("updateMask", JSONObject().put("fieldPaths", JSONArray().put("`languageCode`")))
            .put("currentDocument", condition)
        return JSONObject().put("writes", JSONArray().put(write))
    }
}
