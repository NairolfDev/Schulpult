package dev.nairolf.schulpult.nativepreview

import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONArray
import org.json.JSONObject

data class SchoolHit(val name: String, val address: String, val server: String, val loginName: String)

/** Public WebUntis school search, the same service the official apps use. */
object SchoolSearch {
    class TooMany : Exception()

    /** Blocking; call off the main thread. Queries under 3 characters return nothing. */
    fun search(query: String): List<SchoolHit> {
        val q = query.trim()
        if (q.length < 3) return emptyList()
        val body = JSONObject()
            .put("id", "schulpult").put("method", "searchSchool").put("jsonrpc", "2.0")
            .put("params", JSONArray().put(JSONObject().put("search", q)))
            .toString().toByteArray(Charsets.UTF_8)
        val c = URL("https://mobile.webuntis.com/ms/schoolquery2").openConnection() as HttpURLConnection
        try {
            c.connectTimeout = 15000; c.readTimeout = 15000
            c.requestMethod = "POST"; c.doOutput = true
            c.setRequestProperty("Content-Type", "application/json")
            c.outputStream.use { it.write(body) }
            val text = (if (c.responseCode in 200..299) c.inputStream else c.errorStream)?.bufferedReader()?.use { it.readText() }.orEmpty()
            return parse(text)
        } finally { c.disconnect() }
    }

    fun parse(text: String): List<SchoolHit> {
        val json = JSONObject(text)
        json.optJSONObject("error")?.let { if (it.optInt("code") == -6003) throw TooMany() else error(it.optString("message")) }
        val list = json.optJSONObject("result")?.optJSONArray("schools") ?: return emptyList()
        return (0 until list.length()).mapNotNull { i ->
            val s = list.optJSONObject(i) ?: return@mapNotNull null
            SchoolHit(s.optString("displayName"), s.optString("address"), s.optString("server"), s.optString("loginName"))
                .takeIf { it.server.isNotBlank() && it.loginName.isNotBlank() }
        }
    }
}
