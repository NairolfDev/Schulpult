package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject

/** Saved school profiles plus the active one. Pure data; the vault encrypts it. */
internal class ProfileBook(profiles: List<Credentials> = emptyList(), active: String? = null) {
    private val items = LinkedHashMap<String, Credentials>()
    var activeId: String? = null
        private set

    init {
        profiles.forEach { items[idOf(it)] = it }
        activeId = active?.takeIf { it in items } ?: items.keys.firstOrNull()
    }

    val profiles: List<Credentials> get() = items.values.toList()
    val active: Credentials? get() = activeId?.let(items::get)

    /** Adds or replaces (same school and user) and makes the profile active. */
    fun add(c: Credentials) = ProfileBook(profiles.filter { idOf(it) != idOf(c) } + c, idOf(c))
    fun switchTo(id: String) = ProfileBook(profiles, id)

    /** Removing the active profile activates the first remaining one. */
    fun remove(id: String): ProfileBook {
        val rest = profiles.filter { idOf(it) != id }
        return ProfileBook(rest, activeId.takeIf { it != id })
    }

    fun encode(): String {
        val rows = JSONArray()
        profiles.forEach { rows.put(toJson(it)) }
        return JSONObject().put("profiles", rows).put("active", activeId ?: JSONObject.NULL).toString()
    }

    companion object {
        fun idOf(c: Credentials) = NativeProfileSync.profileId(c.server, c.school, c.username)

        private fun toJson(c: Credentials) = JSONObject().put("server", c.server).put("school", c.school)
            .put("username", c.username).put("password", c.password).put("secret", c.secret)

        private fun fromJson(o: JSONObject) =
            Credentials(o.getString("server"), o.getString("school"), o.getString("username"), o.getString("password"), o.optString("secret", ""))

        /** Accepts the former single-profile format as well. */
        fun decode(text: String): ProfileBook {
            val o = JSONObject(text)
            val rows = o.optJSONArray("profiles") ?: return ProfileBook(listOf(fromJson(o)))
            return ProfileBook((0 until rows.length()).map { fromJson(rows.getJSONObject(it)) }, o.optString("active", "").ifEmpty { null })
        }
    }
}
