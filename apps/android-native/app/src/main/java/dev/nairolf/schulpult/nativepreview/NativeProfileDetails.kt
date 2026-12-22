package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import org.json.JSONObject

/** Schuldaten für die Entschuldigung wie ProfileEnricher in Flutter: aus app/data und der Stundenplan-Seitenkonfiguration; alles optional. */
internal object NativeProfileDetails {
    data class Details(val studentName: String = "", val schoolName: String = "", val className: String = "", val classTeacher: String = "")

    private fun text(value: Any?) = if (value == null || value == JSONObject.NULL) "" else value.toString().trim()

    fun studentName(appData: JSONObject?): String {
        val user = appData?.optJSONObject("user") ?: return ""
        user.optJSONObject("person")?.let { person ->
            text(person.opt("displayName")).takeIf { it.isNotEmpty() }?.let { return it }
            val joined = "${text(person.opt("firstName").takeUnless { it == null } ?: person.opt("foreName"))} ${text(person.opt("lastName").takeUnless { it == null } ?: person.opt("longName"))}".trim()
            if (joined.isNotEmpty()) return joined
        }
        return text(user.opt("displayName").takeUnless { it == null } ?: user.opt("name")).takeIf { it.isNotEmpty() && '@' !in it }.orEmpty()
    }

    fun schoolName(appData: JSONObject?): String {
        val tenant = appData?.optJSONObject("tenant") ?: return ""
        return text(tenant.opt("displayName").takeUnless { it == null } ?: tenant.opt("name"))
    }

    private fun person(raw: Any?): String = when (raw) {
        is String -> raw.trim()
        is JSONObject -> text(raw.opt("displayname") ?: raw.opt("displayName")).ifEmpty {
            "${text(raw.opt("forename") ?: raw.opt("foreName"))} ${text(raw.opt("longName") ?: raw.opt("longname"))}".trim()
        }.ifEmpty { text(raw.opt("name")) }
        else -> ""
    }

    /** Eigene Klasse: bei genau einem Element dieses (wie „Mein Stundenplan“), sonst unbekannt. */
    fun pageConfig(config: JSONObject?): Pair<String, String> {
        val data = config?.optJSONObject("data") ?: config
        val elements = data?.optJSONArray("elements") ?: return "" to ""
        val own = (0 until elements.length()).mapNotNull { elements.optJSONObject(it) }.singleOrNull() ?: return "" to ""
        val name = text(own.opt("displayname") ?: own.opt("name"))
        return name to listOf(person(own.opt("classteacher")), person(own.opt("classteacher2"))).filter { it.isNotEmpty() }.joinToString(", ")
    }

    /** Nummer der eigenen Klasse aus der Klassenliste; null, wenn der Name nicht genau eine trifft. */
    fun classId(config: JSONObject?, classes: JSONArray?): Int? = pageConfig(config).first.takeIf { it.isNotEmpty() }?.let { own ->
        classes.objects().filter { it.str("name").equals(own, true) || it.str("longName", "longname").equals(own, true) }.map { it.num("id").toInt() }.distinct().singleOrNull()
    }

    fun from(appData: JSONObject?, config: JSONObject?): Details {
        val (cls, teacher) = pageConfig(config)
        return Details(studentName(appData), schoolName(appData), cls, teacher)
    }

    /** Für den Zwischenspeicher nur, was die Entschuldigung braucht. Die ganze Antwort enthält Konto- und Sitzungsdaten. */
    fun slim(part: SchoolPart, value: JSONObject): JSONObject = when (part) {
        SchoolPart.APP_DATA -> JSONObject().put("user", JSONObject().put("person", JSONObject().put("displayName", studentName(value))))
            .put("tenant", JSONObject().put("displayName", schoolName(value)))
        SchoolPart.PAGE_CONFIG -> pageConfig(value).let { (name, teacher) -> JSONObject().put("elements", JSONArray().put(JSONObject().put("displayname", name).put("classteacher", teacher))) }
        else -> value
    }

    /** Vorbelegung eines Feldes: Eigeneingabe, sonst erkannter Wert, sonst Rückfall. */
    fun effective(override: String, auto: String, fallback: String = "") = override.trim().ifEmpty { auto.trim() }.ifEmpty { fallback.trim() }
}
