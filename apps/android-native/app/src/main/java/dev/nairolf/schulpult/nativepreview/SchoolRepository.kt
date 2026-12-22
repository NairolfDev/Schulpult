package dev.nairolf.schulpult.nativepreview

import dev.nairolf.schulpult.nativepreview.platform.UntisQr
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.nio.charset.StandardCharsets
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlin.coroutines.coroutineContext

data class Lesson(val id: Long, val date: Int, val start: Int, val end: Int, val subject: String, val room: String, val teacher: String, val longName: String, val status: String)
data class SchoolEntry(val title: String, val detail: String = "", val id: Long = 0)
data class SchoolEntity(val id: Int, val name: String, val longName: String, val type: Int)
class Credentials(val server: String, val school: String, val username: String, val password: String, val secret: String = "")
object SchoolParsers {
    fun lessons(json: JSONArray): List<Lesson> = (0 until json.length()).mapNotNull { i ->
        val o = json.optJSONObject(i) ?: return@mapNotNull null
        fun name(key: String) = o.optJSONArray(key)?.optJSONObject(0)?.optString("name").orEmpty()
        val subject = o.optJSONArray("su")?.optJSONObject(0)
        fun changed(key: String) = o.optJSONArray(key)?.let { array -> (0 until array.length()).any { index -> array.optJSONObject(index)?.let { item -> item.optString("orgname").isNotEmpty() && item.optString("orgname") != item.optString("name") } == true } } ?: false
        val code = o.optString("code")
        val status = when { code == "cancelled" -> "cancelled"; o.optString("lstype") in listOf("ex", "exam") -> "exam"; changed("su") || changed("ro") || changed("te") -> "changed"; code == "irregular" -> "extra"; else -> "normal" }
        Lesson(o.optLong("id"), o.optInt("date"), o.optInt("startTime"), o.optInt("endTime"), name("su"), name("ro"), name("te"), subject?.optString("longname").orEmpty().ifEmpty { name("su") }, status)
    }.sortedWith(compareBy({ it.date }, { it.start }))
    internal fun entities(rows: JSONArray, type: Int): List<SchoolEntity> = (0 until rows.length()).mapNotNull { rows.optJSONObject(it) }.mapNotNull { o ->
        val id = o.optInt("id").takeIf { it > 0 } ?: return@mapNotNull null
        val name = o.optString("name").ifBlank { return@mapNotNull null }
        SchoolEntity(id, name, o.optString("longName").ifBlank { o.optString("longname") }, type)
    }.sortedBy { it.name.lowercase() }
    /** Stunden des Zeitrasters (Beginn, Ende als HHMM), aufsteigend. */
    internal fun timeSlots(rows: JSONArray): List<Pair<Int, Int>> = (0 until rows.length()).mapNotNull { rows.optJSONObject(it) }
        .flatMap { row ->
            val units = row.optJSONArray("timeUnits")
            if (units != null) (0 until units.length()).mapNotNull { units.optJSONObject(it) } else listOf(row)
        }
        .mapNotNull { u ->
            val s = u.optInt("startTime"); val e = u.optInt("endTime")
            if (e > s && s in 0..2359 && e in 0..2359) s to e else null
        }.distinct().sortedBy { it.first }
    fun courses(response: JSONObject): List<SchoolEntry> {
        val courses = response.getJSONArray("courses")
        return (0 until courses.length()).mapNotNull { index ->
            val row = courses.optJSONObject(index) ?: return@mapNotNull null
            val id = row.optLong("id").takeIf { it > 0 } ?: return@mapNotNull null
            SchoolEntry(row.optString("fullname"), row.optString("shortname"), id)
        }
    }
}
private fun encoded(value: String) = URLEncoder.encode(value, StandardCharsets.UTF_8.name())
private fun form(map: Map<String, String>) = map.entries.joinToString("&") { "${encoded(it.key)}=${encoded(it.value)}" }
private fun base(server: String): String {
    val raw = server.trim().let { if (it.contains("://")) it else "https://$it" }.trimEnd('/')
    val url = URL(raw)
    require(url.protocol == "https" && !url.host.isNullOrBlank() && url.userInfo == null && (url.path.isNullOrEmpty() || url.path == "/") && url.query == null && url.ref == null) { "Invalid server" }
    return "https://${url.authority}"
}
private class EduvidualInvalidToken : IllegalStateException()
internal data class HttpResult(val status: Int, val text: String, val cookies: List<String>)
private fun httpRequest(url: String, body: ByteArray?, contentType: String?, headers: Map<String, String>, singleSend: Boolean): HttpResult {
    val connection = URL(url).openConnection() as HttpURLConnection
    connection.instanceFollowRedirects = false; connection.connectTimeout = 25000; connection.readTimeout = 25000
    try {
        headers.forEach { (k,v) -> connection.setRequestProperty(k,v) }
        if (body != null) {
            connection.requestMethod = "POST"
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", contentType ?: "application/json")
            if (singleSend) connection.setFixedLengthStreamingMode(body.size)
            connection.outputStream.use { it.write(body) }
        }
        val status = connection.responseCode
        val text = (if(status in 200..299) connection.inputStream else connection.errorStream)?.bufferedReader()?.use { it.readText() }.orEmpty()
        val cookies = connection.headerFields.entries.filter { it.key?.equals("Set-Cookie", true) == true }.flatMap { it.value }.map { it.substringBefore(';') }
        return HttpResult(status,text,cookies)
    } finally { connection.disconnect() }
}
/** Reads a kept submission file. No redirects, size must match exactly and the reply may not be a web page or JSON error. */
private fun eduDownload(url: String, size: Long): ByteArray {
    val connection = URL(url).openConnection() as HttpURLConnection
    connection.instanceFollowRedirects = false; connection.connectTimeout = 25000; connection.readTimeout = 60000
    try {
        check(connection.responseCode == 200 && !Regex("json|html", RegexOption.IGNORE_CASE).containsMatchIn(connection.contentType.orEmpty())) { "Download failed" }
        val out = java.io.ByteArrayOutputStream()
        val buffer = ByteArray(16 * 1024)
        connection.inputStream.use { input ->
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                out.write(buffer, 0, n)
                check(out.size() <= EduFiles.MAX_FILE_BYTES) { "File too large" }
            }
        }
        check(out.size() > 0 && out.size().toLong() == size) { "Unexpected file size" }
        return out.toByteArray()
    } finally { connection.disconnect() }
}

/** Streams a file into [out]. No redirects, never more than [max] bytes, and unless [anyType] not a web page or JSON error. Returns the byte count. */
private fun downloadTo(url: String, headers: Map<String, String>, out: java.io.OutputStream, max: Long, anyType: Boolean): Long {
    val connection = URL(url).openConnection() as HttpURLConnection
    connection.instanceFollowRedirects = false; connection.connectTimeout = 25000; connection.readTimeout = 60000
    try {
        headers.forEach { (k, v) -> connection.setRequestProperty(k, v) }
        check(connection.responseCode == 200 && (anyType || !Regex("json|html", RegexOption.IGNORE_CASE).containsMatchIn(connection.contentType.orEmpty()))) { "Download failed" }
        var total = 0L
        val buffer = ByteArray(16 * 1024)
        connection.inputStream.use { input ->
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                total += n
                check(total <= max) { "File too large" }
                out.write(buffer, 0, n)
            }
        }
        check(total > 0) { "Empty file" }
        return total
    } finally { connection.disconnect() }
}

/** One multipart upload of all files into the user's draft area. The host is fixed; the stream is never retried. */
private fun eduUpload(token: String, files: List<Pair<String, ByteArray>>): Any {
    val boundary = "schulpult" + java.util.UUID.randomUUID().toString().replace("-", "")
    fun field(name: String, value: String) = "--$boundary\r\nContent-Disposition: form-data; name=\"$name\"\r\n\r\n$value\r\n".toByteArray(Charsets.UTF_8)
    fun fileHead(index: Int, name: String) = ("--$boundary\r\nContent-Disposition: form-data; name=\"file_$index\"; filename=\"${name.replace("\"", "%22")}\"\r\n" +
        "Content-Type: application/octet-stream\r\n\r\n").toByteArray(Charsets.UTF_8)
    val crlf = "\r\n".toByteArray()
    val head = field("token", token) + field("filearea", "draft") + field("itemid", "0")
    val heads = files.mapIndexed { i, f -> fileHead(i + 1, f.first) }
    val tail = "--$boundary--\r\n".toByteArray()
    val length = head.size + heads.sumOf { it.size } + files.sumOf { it.second.size + crlf.size } + tail.size
    val connection = URL("${EduFiles.HOST}/webservice/upload.php").openConnection() as HttpURLConnection
    connection.instanceFollowRedirects = false; connection.connectTimeout = 25000; connection.readTimeout = 120000
    try {
        connection.requestMethod = "POST"; connection.doOutput = true
        connection.setRequestProperty("Content-Type", "multipart/form-data; boundary=$boundary")
        connection.setFixedLengthStreamingMode(length.toLong())
        connection.outputStream.use { out ->
            out.write(head)
            files.forEachIndexed { i, f -> out.write(heads[i]); out.write(f.second); out.write(crlf) }
            out.write(tail)
        }
        check(connection.responseCode in 200..299) { "Upload failed" }
        val value = JSONTokener(connection.inputStream.bufferedReader().use { it.readText() }).nextValue()
        check(value is JSONArray) { "Upload failed" }
        return value
    } finally { connection.disconnect() }
}

/** Netzzugang; im Test ersetzt. */
internal fun interface SchoolHttp {
    fun send(url: String, body: String?, contentType: String?, headers: Map<String, String>, singleSend: Boolean): HttpResult
    /** Anhänge sind keine Texte; der Test sieht sie als ISO-8859-1. Geht immer nur einmal hinaus. */
    fun sendBytes(url: String, body: ByteArray, contentType: String, headers: Map<String, String>): HttpResult = send(url, String(body, Charsets.ISO_8859_1), contentType, headers, true)
    fun download(url: String, headers: Map<String, String>, out: java.io.OutputStream, max: Long, anyType: Boolean): Long =
        send(url, null, null, headers, false).also { check(it.status == 200) }.text.toByteArray().also(out::write).size.toLong()
}
private object Network : SchoolHttp {
    override fun send(url: String, body: String?, contentType: String?, headers: Map<String, String>, singleSend: Boolean) = httpRequest(url, body?.toByteArray(Charsets.UTF_8), contentType, headers, singleSend)
    override fun sendBytes(url: String, body: ByteArray, contentType: String, headers: Map<String, String>) = httpRequest(url, body, contentType, headers, true)
    override fun download(url: String, headers: Map<String, String>, out: java.io.OutputStream, max: Long, anyType: Boolean) = downloadTo(url, headers, out, max, anyType)
}
/** Die Schule hat die Zugangsdaten abgelehnt. Wird nicht von selbst wiederholt, damit das Konto nicht gesperrt wird. */
internal class LoginRejected : IllegalStateException("Login failed")

/** Einzeln ladbare Schuldaten: [key] im Zwischenspeicher und Frist. */
internal enum class SchoolPart(val key: String, val policy: CachePolicy, val entity: Int = 0) {
    EXAMS("exams", CachePolicy.SCHOOL), HOMEWORK("homework", CachePolicy.SCHOOL), ABSENCES("absences", CachePolicy.SCHOOL),
    CLASSREG("classreg", CachePolicy.SCHOOL), EXAMS_YEAR("examsYear", CachePolicy.SCHOOL), GRADES("grades", CachePolicy.SCHOOL),
    MESSAGES("messages", CachePolicy.SCHOOL), NEWS("news", CachePolicy.SCHOOL),
    YEAR("schoolyear", CachePolicy.MASTER), GRID("timegrid", CachePolicy.MASTER), HOLIDAYS("holidays", CachePolicy.MASTER),
    APP_DATA("appData", CachePolicy.MASTER), PAGE_CONFIG("pageConfig", CachePolicy.MASTER),
    TEACHERS("teachers", CachePolicy.MASTER, 2), CLASSES("classes", CachePolicy.MASTER, 1),
    ROOMS("rooms", CachePolicy.MASTER, 4), SUBJECTS("subjects", CachePolicy.MASTER, 3);
}

/** Zugang eines Profils. Je Profil eine eigene Instanz, damit eine laufende Anfrage nie Daten eines anderen Profils liefert. */
class SchoolRepository internal constructor(private val account: Credentials?, private val http: SchoolHttp) {
    constructor(account: Credentials? = null) : this(account, Network)

    companion object { const val DISCUSSIONS_PER_PAGE = 50 }

    private fun request(url: String, body: String? = null, contentType: String? = null, headers: Map<String, String> = emptyMap(), singleSend: Boolean = false) =
        http.send(url, body, contentType, headers, singleSend)

    private class UntisSession(val cookie: String, val bearer: String?, val personId: Int, val personType: Int) {
        val headers get() = mapOf("Accept" to "application/json", "Cookie" to cookie) + (bearer?.let { mapOf("Authorization" to "Bearer $it") } ?: emptyMap())
    }
    private val loginLock = Any()
    @Volatile private var untis: UntisSession? = null
    @Volatile private var attempts = 0
    @Volatile private var failed: Exception? = null
    private data class EduvidualSession(val token: String, val userId: Long, val functions: Set<String>, val username: String = "")
    /** [token] nur nach der Anmeldung im Browser; dann gibt es kein Passwort, mit dem sich der Zugang erneuern ließe. */
    private class EduvidualConnection(val username: String, val password: String, val token: String = "") {
        val renewal = Mutex()
        @Volatile var session: EduvidualSession? = null
        @Volatile var rejected: LoginRejected? = null
    }
    @Volatile private var eduvidual: EduvidualConnection? = null
    private val eduWrites = Mutex()

    /**
     * Gültige Sitzung; meldet bei Bedarf an. Mehrere gleichzeitig abgelaufene Anfragen teilen sich eine Neuanmeldung: Wer mit
     * [expired] kommt und schon eine neuere Sitzung vorfindet, nimmt diese; scheitert sie, scheitern alle Wartenden mit.
     */
    private fun session(expired: UntisSession? = null): UntisSession {
        val seen = attempts
        return synchronized(loginLock) {
            untis?.takeIf { it !== expired } ?: run {
                failed?.let { if (attempts != seen || it is LoginRejected) throw it }
                attempts++
                failed = null
                try {
                    authenticate(account ?: error("Not connected")).also { untis = it }
                } catch (e: Exception) { failed = e; throw e }
            }
        }
    }
    private fun rpc(method: String, params: JSONObject): Any? {
        val c = account ?: error("Not connected")
        fun call(s: UntisSession): JSONObject? {
            val r = request("${base(c.server)}/WebUntis/jsonrpc.do?school=${encoded(c.school)}", JSONObject().put("id","1").put("jsonrpc","2.0").put("method",method).put("params",params).toString(), headers = mapOf("Cookie" to s.cookie))
            if (r.status == 401) return null
            if (r.status == 403) throw SchoolForbidden()
            check(r.status in 200..299) { "WebUntis unavailable" }
            return JSONObject(r.text).takeIf { it.optJSONObject("error")?.optInt("code") != -8520 }
        }
        val first = session()
        val response = call(first) ?: call(session(first)) ?: error("WebUntis session expired")
        val e = response.optJSONObject("error") ?: return response.opt("result")
        // -8509: kein Recht, -32601: Die Schule bietet die Funktion nicht an.
        if (e.optInt("code") == -8509 || e.optInt("code") == -32601) throw SchoolForbidden()
        error("WebUntis request failed")
    }
    private fun rest(path: String, params: Map<String, String> = emptyMap(), optional: Boolean = false): String {
        val c = account ?: error("Not connected")
        val query = if (params.isEmpty()) "" else "?" + form(params)
        fun call(s: UntisSession) = request("${base(c.server)}/WebUntis/api/$path$query", headers = s.headers)
        val first = session()
        val result = call(first).let { if (it.status == 401) call(session(first)) else it }
        if (result.status == 403 || optional && (result.status == 401 || result.status == 404)) throw SchoolForbidden()
        check(result.status in 200..299) { "WebUntis unavailable" }
        return result.text
    }
    private fun authenticate(c: Credentials): UntisSession {
        var personId: Int
        var personType: Int
        val cookie: String
        val host = base(c.server)
        if (c.secret.isNotBlank()) {
            val now = System.currentTimeMillis()
            val otp = try { UntisQr.totp(c.secret, now) } catch (_: Exception) { error("Invalid app secret") }
            val auth = JSONObject().put("clientTime", now).put("user", c.username).put("otp", otp)
            val body = JSONObject().put("id", "1").put("jsonrpc", "2.0").put("method", "getUserData2017")
                .put("params", JSONArray().put(JSONObject().put("auth", auth)))
            val r = request("$host/WebUntis/jsonrpc_intern.do?m=getUserData2017&school=${encoded(c.school)}&v=i2.2", body.toString(), headers = mapOf("Accept" to "application/json"))
            check(r.status in 200..299) { "Login failed" }
            val response = JSONObject(r.text)
            if (response.has("error")) throw LoginRejected()
            val userData = response.optJSONObject("result")?.optJSONObject("userData") ?: JSONObject()
            personId = userData.optInt("elemId")
            personType = when (val type = userData.opt("elemType")) {
                is Number -> type.toInt()
                else -> when (type?.toString()?.uppercase()) {
                    "KLASSE", "CLASS" -> 1
                    "TEACHER" -> 2
                    "SUBJECT" -> 3
                    "ROOM" -> 4
                    else -> 5
                }
            }
            cookie = r.cookies.joinToString("; ")
            check(r.cookies.any { it.substringBefore('=').equals("JSESSIONID", true) && it.substringAfter('=', "").isNotBlank() }) { "Login failed" }
        } else {
            val r = request("$host/WebUntis/jsonrpc.do?school=${encoded(c.school)}", JSONObject().put("id", "1").put("jsonrpc", "2.0").put("method", "authenticate").put("params", JSONObject().put("user", c.username).put("password", c.password)).toString())
            check(r.status in 200..299) { "Login failed" }
            val response = JSONObject(r.text); if (response.has("error")) throw LoginRejected()
            val result = response.getJSONObject("result")
            personId = result.optInt("personId"); personType = result.optInt("personType", 5).let { if (it == 0) 5 else it }
            cookie = r.cookies.joinToString("; ").ifEmpty { "JSESSIONID=${result.getString("sessionId")}" }
        }
        val bearer = try {
            val token = request("$host/WebUntis/api/token/new", headers = mapOf("Cookie" to cookie))
            if (token.status == 200) {
                val body = token.text.trim()
                val value = when {
                    body.startsWith("{") -> JSONObject(body).let { it.optString("token").ifBlank { it.optString("jwt").ifBlank { it.optString("result") } } }
                    body.startsWith("\"") -> JSONTokener(body).nextValue() as? String ?: ""
                    else -> body
                }
                value.trim().takeIf { it.isNotEmpty() }
            } else null
        } catch (_: Exception) { null }
        if (c.secret.isNotBlank() && personId == 0 && bearer != null) {
            try {
                val appData = request("$host/WebUntis/api/rest/view/v1/app/data", headers = mapOf("Accept" to "application/json", "Authorization" to "Bearer $bearer", "Cookie" to cookie))
                if (appData.status in 200..299) {
                    val user = JSONObject(appData.text).optJSONObject("user")
                    personId = user?.optJSONObject("person")?.optInt("id") ?: 0
                    val roles = user?.optJSONArray("roles")
                    if (roles != null && (0 until roles.length()).any { roles.optString(it).equals("TEACHER", true) }) personType = 2
                }
            } catch (_: Exception) { /* Keep the person data returned by login. */ }
        }
        return UntisSession(cookie, bearer, personId, personType)
    }
    /** Prüft die Zugangsdaten, sofern noch keine Sitzung besteht. */
    suspend fun login(): Unit = withContext(Dispatchers.IO) { session() }
    /** Die Zugangsdaten gelten nicht mehr; bis zu [retryLogin] wird nicht weiter versucht. */
    val loginRejected: Boolean get() = failed is LoginRejected
    /** Nur auf Wunsch des Nutzers wieder eine Anmeldung zulassen. Ohne Sperre, denn die hält eine laufende Anmeldung. */
    fun retryLogin() { failed = null; eduvidual?.rejected = null }

    /** A report is sent once, bound to the session the user confirmed; never renew or replay it. */
    internal suspend fun reportAbsence(confirmed: Credentials, report: NativeAbsenceReport.Data): NativeAbsenceReport.Result = withContext(Dispatchers.IO) {
        if (!report.valid()) return@withContext NativeAbsenceReport.Result.INVALID
        val c = account
        if (c == null || c.server != confirmed.server || c.school != confirmed.school || c.username != confirmed.username ||
            c.password != confirmed.password || c.secret != confirmed.secret) return@withContext NativeAbsenceReport.Result.AUTH
        // Anmelden darf vorher geschehen (die Seite ist auch aus dem Zwischenspeicher sichtbar), die Meldung selbst geht nur einmal hinaus.
        val s = try { session() } catch (_: Exception) { return@withContext NativeAbsenceReport.Result.AUTH }
        if (s.personId <= 0 || s.personType != 5 || s.cookie.isBlank()) return@withContext NativeAbsenceReport.Result.AUTH
        try {
            val response = request("${base(c.server)}/WebUntis/api/classreg/absences/students", report.json(s.personId).toString(), headers = s.headers, singleSend = true)
            NativeAbsenceReport.classify(response.status, response.text).also {
                if (it == NativeAbsenceReport.Result.AUTH) synchronized(loginLock) { if (untis === s) untis = null }
            }
        } catch (_: Exception) { NativeAbsenceReport.Result.UNCERTAIN }
    }
    /** Detail of one inbox message. WebUntis marks it as read on the server, so it is only fetched when opened. */
    internal suspend fun messageDetail(id: Long): JSONObject = withContext(Dispatchers.IO) {
        JSONTokener(rest("rest/view/v1/messages/$id")).nextValue() as? JSONObject ?: error("Invalid message")
    }
    private fun timetableFor(type: Int, id: Int, start: LocalDate, end: LocalDate): List<Lesson> {
        val fmt=DateTimeFormatter.BASIC_ISO_DATE
        val options=JSONObject().put("element",JSONObject().put("id",id).put("type",type)).put("startDate",start.format(fmt).toInt()).put("endDate",end.format(fmt).toInt()).put("showInfo",true).put("showSubstText",true).put("subjectFields",JSONArray(listOf("id","name","longname"))).put("roomFields",JSONArray(listOf("id","name","longname"))).put("teacherFields",JSONArray(listOf("id","name","longname")))
        return SchoolParsers.lessons(rpc("getTimetable",JSONObject().put("options",options)) as? JSONArray ?: error("Invalid timetable"))
    }
    suspend fun timetable(start: LocalDate, end: LocalDate): List<Lesson> = withContext(Dispatchers.IO) {
        session().let { timetableFor(it.personType, it.personId, start, end) }
    }
    suspend fun entityTimetable(type: Int, id: Int, start: LocalDate, end: LocalDate): List<Lesson> = withContext(Dispatchers.IO) {
        timetableFor(type, id, start, end)
    }

    /**
     * Lädt genau einen Teil als JSON-Text für den Zwischenspeicher. Ein Fehler wird geworfen und nie als leere Liste geliefert.
     * [yearStart] ist der Beginn des Schuljahres, soweit bekannt.
     */
    internal suspend fun part(part: SchoolPart, today: LocalDate, yearStart: LocalDate? = null): String = withContext(Dispatchers.IO) {
        fun day(date: LocalDate) = date.format(DateTimeFormatter.BASIC_ISO_DATE)
        fun rpcArray(method: String, params: JSONObject = JSONObject()) = (rpc(method, params) as? JSONArray ?: error("Invalid $method")).toString()
        fun records(path: String, params: Map<String, String>, vararg keys: String) =
            (ModuleParsers.records(rest(path, params), keys.toList()) ?: error("Invalid $path")).toString()
        fun json(path: String, params: Map<String, String> = emptyMap()) = JSONTokener(rest(path, params)).nextValue() as? JSONObject ?: error("Invalid $path")
        val ahead = mapOf("startDate" to day(today), "endDate" to day(today.plusMonths(6)))
        val start = yearStart ?: LocalDate.of(if (today.monthValue >= 9) today.year else today.year - 1, 9, 1)
        val year = mapOf("startDate" to day(minOf(start, today)), "endDate" to day(today))
        val person = session().personId
        val student = if (person > 0) mapOf("studentId" to person.toString()) else emptyMap()
        val examQuery = mapOf("klasseId" to "-1", "withGrades" to "true") + student
        when (part) {
            SchoolPart.EXAMS -> records("exams", ahead + examQuery, "exams", "items", "rows")
            SchoolPart.HOMEWORK -> (ModuleParsers.homework(rest("homeworks/lessons", ahead)) ?: error("Invalid homework")).toString()
            SchoolPart.ABSENCES -> { check(person > 0) { "No student" }; records("classreg/absences/students", year + student + ("excuseStatusId" to "-1"), "absences", "items", "rows") }
            // Klassenbuch wie WebUntisClient.getClassRegEvents in Flutter: 30 Tage zurück bis 7 Tage voraus.
            SchoolPart.CLASSREG -> try {
                rpcArray("getClassregEvents", JSONObject().put("startDate", day(today.minusDays(30)).toInt()).put("endDate", day(today.plusDays(7)).toInt()))
            } catch (_: SchoolForbidden) {
                val range = mapOf("startDate" to day(today.minusDays(30)), "endDate" to day(today.plusDays(7)))
                (ModuleParsers.records(untisRead("classreg/classregevents", range + student).toString(), listOf("classRegEvents", "classregevents", "events", "rows")) ?: error("Invalid events")).toString()
            }
            // Notenimport wie in Flutter: Prüfungen mit Noten ab Schuljahresbeginn und die freigegebene Notenliste (undokumentiert, als Wurzel in einem Array).
            SchoolPart.EXAMS_YEAR -> records("exams", year + examQuery, "exams", "items", "rows")
            SchoolPart.GRADES -> JSONArray().put(JSONTokener(rest("classreg/grade/gradeList", year + ("personId" to person.toString()))).nextValue()).toString()
            SchoolPart.MESSAGES -> (ModuleParsers.messages(rest("rest/view/v1/messages")) ?: error("Invalid messages")).toString()
            SchoolPart.NEWS -> records("public/news/newsWidgetData", mapOf("date" to day(today)), "messagesOfDay", "messages", "items")
            SchoolPart.YEAR -> (rpc("getCurrentSchoolyear", JSONObject()) as? JSONObject ?: error("Invalid school year")).toString()
            SchoolPart.GRID -> rpcArray("getTimegridUnits")
            SchoolPart.HOLIDAYS -> rpcArray("getHolidays")
            SchoolPart.APP_DATA -> NativeProfileDetails.slim(part, json("rest/view/v1/app/data")).toString()
            SchoolPart.PAGE_CONFIG -> NativeProfileDetails.slim(part, json("public/timetable/weekly/pageconfig", mapOf("type" to "1", "date" to today.toString(), "isMyTimetableSelected" to "true"))).toString()
            SchoolPart.TEACHERS -> rpcArray("getTeachers")
            SchoolPart.CLASSES -> rpcArray("getKlassen")
            SchoolPart.ROOMS -> rpcArray("getRooms")
            SchoolPart.SUBJECTS -> rpcArray("getSubjects")
        }
    }
    /** Merkt nur die Zugangsdaten; angemeldet wird mit der ersten Anfrage. */
    fun eduConnect(username: String, password: String) { eduvidual = EduvidualConnection(username, password) }
    suspend fun eduLogin(username: String, password: String) {
        eduConnect(username, password)
        eduRead { Unit }
    }
    /** Der gemerkte Zugang gilt nicht mehr; nur eine neue Anmeldung hilft. */
    val eduRejected get() = eduvidual?.rejected != null
    fun eduConnectToken(token: String) { eduvidual = EduvidualConnection("", "", token) }
    /** Zugang aus dem Browser prüfen; gibt den Anmeldenamen zurück. Eine bestehende Verbindung bleibt, wenn er nicht gilt. */
    suspend fun eduLoginToken(token: String): String {
        val before = eduvidual
        eduConnectToken(token)
        return try { eduRead { it.username.ifEmpty { it.userId.toString() } } } catch (e: Exception) { eduvidual = before; throw e }
    }
    /** Von Eduvidual freigegebene Funktionen dieses Kontos. */
    internal suspend fun eduFunctions(): Set<String> = eduRead { it.functions }

    suspend fun eduCourses(): List<SchoolEntry> = eduRead { session ->
        val courseFunction = "core_course_get_enrolled_courses_by_timeline_classification"
        val items = mutableListOf<SchoolEntry>()
        var offset = 0
        repeat(40) {
            coroutineContext.ensureActive()
            val page = eduCall(
                session, courseFunction,
                mapOf("classification" to "inprogress", "limit" to "50", "offset" to offset.toString()),
            ) as JSONObject
            items += SchoolParsers.courses(page)
            val next = page.optInt("nextoffset", -1)
            if (page.getJSONArray("courses").length() == 0 || next <= offset) return@eduRead items.distinctBy { it.id }
            offset = next
        }
        error("Eduvidual course pagination did not finish")
    }

    /** Alle offenen Fristen ab [from] über alle Kurse in einem Abruf (je 50 Einträge, wie Moodle es begrenzt). */
    internal suspend fun eduDeadlines(from: java.time.Instant): List<EduDeadline> = eduRead { session ->
        val found = mutableListOf<EduDeadline>()
        var after = 0L
        repeat(10) {
            coroutineContext.ensureActive()
            val page = eduCall(session, "core_calendar_get_action_events_by_timesort",
                mapOf("timesortfrom" to from.epochSecond.toString(), "limitnum" to "50") + if (after > 0) mapOf("aftereventid" to after.toString()) else emptyMap()) as JSONObject
            found += EduvidualActivities.deadlines(page)
            val rows = page.getJSONArray("events")
            val last = rows.optJSONObject(rows.length() - 1)?.optLong("id") ?: 0
            if (rows.length() < 50 || last <= 0 || last == after) return@eduRead found
            after = last
        }
        found
    }

    private fun eduAuthenticate(connection: EduvidualConnection): EduvidualSession {
        if (connection.token.isNotEmpty()) return try { eduSession(connection.token) } catch (_: EduvidualInvalidToken) { throw LoginRejected() }
        val (username, password) = connection.username to connection.password
        val login = request(
            "https://www.eduvidual.at/login/token.php",
            form(mapOf("username" to username, "password" to password, "service" to "moodle_mobile_app")),
            "application/x-www-form-urlencoded",
        )
        check(login.status == 200) { "Eduvidual login failed" }
        val tokenResponse = JSONObject(login.text)
        if (tokenResponse.isNull("token")) throw if (tokenResponse.optString("errorcode") == "invalidlogin") LoginRejected() else IllegalStateException("Eduvidual login failed")
        val token = tokenResponse.getString("token")
        check(token.isNotBlank()) { "Eduvidual login failed" }
        return eduSession(token)
    }
    private fun eduSession(token: String): EduvidualSession {
        val info = eduCall(token, "core_webservice_get_site_info") as JSONObject
        val functions = info.optJSONArray("functions")
        val names = (0 until (functions?.length() ?: 0)).mapNotNull { index ->
            functions?.optJSONObject(index)?.optString("name")?.takeIf(String::isNotBlank)
        }.toSet()
        val userId = info.optLong("userid")
        check(userId > 0) { "Invalid Eduvidual account" }
        return EduvidualSession(token, userId, names, info.str("username"))
    }

    internal suspend fun eduActivities(list: EduvidualList, id: Long, courseId: Long): EduActivityPage {
        val page = eduRead { session ->
            require(id > 0 || list == EduvidualList.NOTIFICATIONS)
            val response = eduCall(session, list.function, list.parameters(id, session.userId))
            val action = when (list) {
                EduvidualList.POSTS -> EduSocialAction.REPLY
                EduvidualList.NOTIFICATIONS -> EduSocialAction.READ
                else -> null
            }
            val actionIds = action?.takeIf { it.function in session.functions }?.available(response).orEmpty()
            EduActivityPage(EduvidualActivities.parse(list, response, id), actionIds)
        }
        if (list != EduvidualList.DISCUSSIONS || courseId <= 0) return page
        return try {
            val action = EduSocialAction.TOPIC
            val allowed = eduRead { current ->
                action.function in current.functions && id in action.available(
                    eduCall(current, action.source.function, action.source.parameters(courseId, current.userId))
                )
            }
            if (allowed) page.copy(actionIds = setOf(id)) else page
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            page
        }
    }

    /** Seite [page] der Diskussionen, ab 0; die neuesten 50 kommen über [eduActivities]. */
    internal suspend fun eduOlderDiscussions(forum: Long, page: Int): List<EduvidualItem> = eduRead { session ->
        val list = EduvidualList.DISCUSSIONS
        EduvidualActivities.parse(list, eduCall(session, list.function, list.parameters(forum, session.userId) + mapOf("page" to "$page", "perpage" to "$DISCUSSIONS_PER_PAGE")), forum)
    }

    internal suspend fun eduSocialWrite(action: EduSocialAction, scopeId: Long, id: Long, subject: String = "", text: String = "") {
        val fields = action.parameters(id, subject, text)
        require(scopeId > 0 || action == EduSocialAction.READ)
        eduWrites.withLock {
            val connection = eduvidual ?: throw EduvidualUnavailable()
            val session = eduRead { current ->
                if (action.function !in current.functions) throw EduvidualUnavailable()
                val source = action.source
                val response = eduCall(current, source.function, source.parameters(scopeId, current.userId))
                if (id !in action.available(response)) throw EduvidualUnavailable()
                current
            }
            if (connection !== eduvidual) throw EduvidualUnavailable()
            try {
                withContext(Dispatchers.IO) {
                    check(connection === eduvidual)
                    val response = eduCall(session.token, action.function, fields, singleSend = true)
                    check(action.confirms(response, id) && connection === eduvidual)
                }
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                throw EduWriteUncertain()
            }
        }
    }

    suspend fun eduSubmission(id: Long): EduvidualSubmission = eduRead { session ->
        require(id > 0)
        val response = eduCall(session, "mod_assign_get_submission_status", mapOf("assignid" to id.toString())) as JSONObject
        EduvidualActivities.submission(response)
    }

    private fun eduWriteState(session: EduvidualSession, courseId: Long, assignmentId: Long): EduWriteState {
        val assignments = eduCall(session, "mod_assign_get_assignments", mapOf("courseids[0]" to courseId.toString())) as JSONObject
        val status = eduCall(session, "mod_assign_get_submission_status", mapOf("assignid" to assignmentId.toString())) as JSONObject
        return EduWrite.parse(assignments, status, courseId, assignmentId)
    }

    internal suspend fun eduEditState(courseId: Long, assignmentId: Long): EduWriteState =
        eduRead { eduWriteState(it, courseId, assignmentId) }

    internal suspend fun eduWrite(courseId: Long, assignmentId: Long, text: String?, accepted: String?) = eduWrites.withLock {
        val connection = eduvidual ?: throw EduvidualUnavailable()
        require(courseId > 0 && assignmentId > 0 && (text == null || text.length <= 12000))
        // Reads may renew the token; the write itself is deliberately never retried.
        val (session, state) = eduRead { it to eduWriteState(it, courseId, assignmentId) }
        if (text != null) {
            check(state.textEnabled && state.writable)
        } else {
            check(state.authorizesSubmission(accepted))
        }
        val function = if (text != null) "mod_assign_save_submission" else "mod_assign_submit_for_grading"
        val fields = if (text != null) mapOf("assignmentid" to assignmentId.toString(), "plugindata[onlinetext_editor][text]" to EduWrite.html(text), "plugindata[onlinetext_editor][format]" to "1", "plugindata[onlinetext_editor][itemid]" to "0")
        else mapOf("assignmentid" to assignmentId.toString(), "acceptsubmissionstatement" to if (state.statement) "1" else "0")
        try {
            withContext(Dispatchers.IO) {
                check(eduvidual === connection)
                EduWrite.checkResponse(eduCall(session.token, function, fields, singleSend = true))
            }
            check(eduvidual === connection)
            val confirmed = eduRead { eduWriteState(it, courseId, assignmentId) }
            check(if (text != null) confirmed.state == confirmed.savedState && confirmed.html == EduWrite.html(text) else confirmed.state == "submitted")
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            throw EduWriteUncertain()
        }
    }

    private fun eduFileContext(session: EduvidualSession, courseId: Long, assignmentId: Long): Pair<EduWriteState, List<EduRemoteFile>> {
        val assignments = eduCall(session, "mod_assign_get_assignments", mapOf("courseids[0]" to courseId.toString())) as JSONObject
        val status = eduCall(session, "mod_assign_get_submission_status", mapOf("assignid" to assignmentId.toString())) as JSONObject
        return EduWrite.parse(assignments, status, courseId, assignmentId) to EduFiles.remote(status.getJSONObject("lastattempt")).orEmpty()
    }

    /**
     * Sets the file list of the draft: [keep] stays, [added] is new or replaces a file of the same name. Moodle replaces the
     * whole list on save, so kept files are downloaded and uploaded again. Never hands in. Failures before the upload are
     * plain errors; from the upload on the outcome is [EduWriteUncertain].
     */
    internal suspend fun eduSetFiles(courseId: Long, assignmentId: Long, keep: List<String>, added: List<EduFileAdd>) = eduWrites.withLock {
        val connection = eduvidual ?: throw EduvidualUnavailable()
        require(courseId > 0 && assignmentId > 0)
        val (session, context) = eduRead { it to eduFileContext(it, courseId, assignmentId) }
        val (state, remote) = context
        val files = state.files ?: throw EduvidualUnavailable()
        check(files.editable && state.writable)
        check(EduFiles.problem(keep, added, files.maxFiles, files.maxBytes) == null)
        val kept = keep.map { name -> remote.firstOrNull { it.name == name } ?: throw EduvidualUnavailable() }
        val all = withContext(Dispatchers.IO) {
            check(eduvidual === connection)
            kept.map { it.name to eduDownload(EduFiles.tokenFileUrl(it.url, session.token), it.size) } + added.map { it.name to it.bytes }
        }
        // ponytail: whole set is held in memory, so cap it well below 20 x 5 MiB.
        check(all.none { it.second.size > files.maxBytes } && all.sumOf { it.second.size } <= 25 * 1024 * 1024)
        try {
            val itemId = withContext(Dispatchers.IO) { check(eduvidual === connection); eduUpload(session.token, all) }
                .let { EduFiles.uploadItem(it, all.map { f -> f.first }) } ?: error("Unexpected upload response")
            val (fresh, freshRemote) = eduRead { eduFileContext(it, courseId, assignmentId) }
            check(eduvidual === connection && fresh.files?.editable == true &&
                EduFiles.sameFiles(freshRemote.map { EduFileInfo(it.name, it.size) }, remote.map { EduFileInfo(it.name, it.size) }))
            val writer = connection.session ?: session
            withContext(Dispatchers.IO) {
                check(eduvidual === connection)
                EduWrite.checkResponse(eduCall(writer.token, "mod_assign_save_submission", mapOf("assignmentid" to assignmentId.toString(), "plugindata[files_filemanager]" to itemId.toString()), singleSend = true))
            }
            val confirmed = eduRead { eduFileContext(it, courseId, assignmentId) }.second
            check(eduvidual === connection && EduFiles.sameFiles(confirmed.map { EduFileInfo(it.name, it.size) }, all.map { EduFileInfo(it.first, it.second.size.toLong()) }))
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            throw EduWriteUncertain()
        }
    }

    /** Saves one material file into [out]. The token only goes to the Eduvidual host over HTTPS (see [EduFiles.tokenFileUrl]). */
    internal suspend fun eduSaveMaterial(item: EduvidualItem, out: java.io.OutputStream): Long {
        require(EduFiles.canDownload(item.fileUrl, item.size))
        return eduRead { session -> http.download(EduFiles.tokenFileUrl(item.fileUrl, session.token), emptyMap(), out, EduFiles.MATERIAL_MAX_BYTES, false) }
    }

    /** Kapitel eines Buchs: eine HTML-Datei. Fehler liefert Moodle hier als JSON mit Status 200. */
    internal suspend fun eduChapter(item: EduvidualItem): String {
        val out = java.io.ByteArrayOutputStream()
        eduRead { session -> out.reset(); http.download(EduFiles.tokenFileUrl(item.fileUrl, session.token), emptyMap(), out, EduFiles.MAX_FILE_BYTES.toLong(), true) }
        return out.toString("UTF-8").also { check(!it.trimStart().startsWith("{")) { "Invalid chapter" } }
    }

    private suspend fun <T> eduRead(read: suspend (EduvidualSession) -> T): T {
        val connection = eduvidual ?: error("Eduvidual not connected")
        suspend fun authenticate(expired: EduvidualSession? = null): EduvidualSession = connection.renewal.withLock {
            check(eduvidual === connection)
            val current = connection.session
            if (current != null && current !== expired) return@withLock current

            connection.rejected?.let { throw it }
            val session = try {
                withContext(Dispatchers.IO) { eduAuthenticate(connection) }
            } catch (e: LoginRejected) { connection.rejected = e; throw e }
            check(eduvidual === connection && (expired == null || session.userId == expired.userId))
            connection.session = session
            session
        }
        val session = connection.session ?: authenticate()
        val result = try {
            withContext(Dispatchers.IO) { read(session) }
        } catch (_: EduvidualInvalidToken) {
            val renewed = authenticate(session)
            withContext(Dispatchers.IO) { read(renewed) }
        }
        check(eduvidual === connection)
        return result
    }

    private fun eduCall(session: EduvidualSession, function: String, parameters: Map<String, String>): Any {
        if (session.functions.isNotEmpty() && function !in session.functions) throw EduvidualUnavailable()
        return eduCall(session.token, function, parameters)
    }

    private fun eduCall(token: String, function: String, parameters: Map<String, String> = emptyMap(), singleSend: Boolean = false): Any {
        val fields = mapOf("wstoken" to token, "wsfunction" to function, "moodlewsrestformat" to "json") + parameters
        val response = request("https://www.eduvidual.at/webservice/rest/server.php", form(fields), "application/x-www-form-urlencoded", singleSend = singleSend)
        if (response.status == 401) throw EduvidualInvalidToken()
        if (response.status == 403 || response.status == 404) throw EduvidualUnavailable()
        check(response.status in 200..299) { "Eduvidual request failed" }
        val value = JSONTokener(response.text).nextValue()
        if (value is JSONObject && (value.has("exception") || value.has("errorcode"))) {
            when (value.optString("errorcode")) {
                "invalidtoken", "invalid_token" -> throw EduvidualInvalidToken()
                "accessexception", "nopermissions", "webservice_access_exception", "requireloginerror", "servicenotavailable", "errorcoursecontextnotvalid", "coursehidden" -> throw EduvidualUnavailable()
                else -> throw MoodleError(value.optString("errorcode"), value.str("message"))
            }
        }
        check(value is JSONObject || value is JSONArray || value === JSONObject.NULL || value is Number) { "Invalid Eduvidual response" }
        return value
    }

    /** Eine Lesefunktion von Moodle. Eine nicht freigegebene Funktion wird gar nicht erst aufgerufen. */
    internal suspend fun eduGet(function: String, params: Map<String, String> = emptyMap()): Any = eduRead { eduCall(it, function, params) }
    /** Wie [eduGet], mit der eigenen Nutzernummer in den Parametern. */
    internal suspend fun eduGetAs(function: String, params: (Long) -> Map<String, String>): Pair<Long, Any> = eduRead { it.userId to eduCall(it, function, params(it.userId)) }

    /**
     * Ein Schreibaufruf, nie wiederholt. [MoodleError] und [EduvidualUnavailable]: sicher nicht ausgeführt;
     * [EduWriteUncertain]: Es ist offen, ob er angekommen ist.
     */
    internal suspend fun eduPost(function: String, params: Map<String, String>): Any = eduWrites.withLock {
        val connection = eduvidual ?: throw EduvidualUnavailable()
        val session = eduRead { it }
        if (session.functions.isNotEmpty() && function !in session.functions) throw EduvidualUnavailable()
        withContext(Dispatchers.IO) {
            check(connection === eduvidual)
            try { eduCall(session.token, function, params, singleSend = true) }
            catch (rejected: MoodleError) { throw rejected }
            catch (unavailable: EduvidualUnavailable) { throw unavailable }
            catch (_: EduvidualInvalidToken) {
                // Abgelehnt und nicht ausgeführt; der nächste Aufruf holt einen neuen Zugang.
                if (connection.session === session) connection.session = null
                throw MoodleError("invalidtoken", "")
            } catch (_: Exception) { throw EduWriteUncertain() }
        }
    }

    // ---- Weitere Bereiche von WebUntis
    /** Eine Lesefunktion, die nicht jede Schule hat. 401 trotz neuer Anmeldung, 403, 404 und HTML statt JSON heißen „nicht freigegeben“. */
    internal suspend fun untisGet(path: String, params: Map<String, String> = emptyMap()): Any = withContext(Dispatchers.IO) { untisRead(path, params) }
    private fun untisRead(path: String, params: Map<String, String> = emptyMap()): Any {
        val body = rest(path, params, optional = true).trim()
        if (body.startsWith("<")) throw SchoolForbidden()
        return JSONTokener(body).nextValue()
    }
    internal data class Person(val id: Int, val type: Int)
    internal suspend fun person(): Person = withContext(Dispatchers.IO) { session().let { Person(it.personId, it.personType) } }

    private val untisWrites = Mutex()
    /** Ein Schreibaufruf, nie wiederholt; [files] nur mit dem JSON-Teil „request“ (multipart). Fehler wie bei [eduPost]. */
    internal suspend fun untisPost(path: String, body: JSONObject?, files: List<EduFileAdd>? = null): Unit = untisWrites.withLock {
        withContext(Dispatchers.IO) {
            val c = account ?: error("Not connected")
            // Eine abgelaufene Sitzung vorher mit einem Lesezugriff erneuern, damit der Schreibaufruf selbst nur einmal hinausgeht.
            try { rest("rest/view/v1/messages/status", optional = true) } catch (_: SchoolForbidden) {}
            val s = session()
            val url = "${base(c.server)}/WebUntis/api/$path"
            val result = try {
                if (files == null) request(url, body?.toString().orEmpty(), headers = s.headers, singleSend = true)
                else {
                    val boundary = "schulpult" + java.util.UUID.randomUUID().toString().replace("-", "")
                    http.sendBytes(url, untisMultipart(boundary, body.toString(), files), "multipart/form-data; boundary=$boundary", s.headers)
                }
            } catch (_: Exception) { throw EduWriteUncertain() }
            when (result.status) {
                in 200..299 -> Unit
                401, 403, 404 -> throw SchoolForbidden()
                in 400..499 -> error("WebUntis rejected the message")
                else -> throw EduWriteUncertain()
            }
        }
    }
    /** Anhang einer Nachricht: Zugang und Cookies gehen nur an WebUntis, an den Speicher nur die Kopfzeilen aus der Antwort. */
    internal suspend fun untisAttachment(id: String, out: java.io.OutputStream): Long = withContext(Dispatchers.IO) {
        require(UntisExtras.attachmentId.matches(id))
        val target = UntisExtras.attachmentTarget(untisRead("rest/view/v1/messages/$id/attachmentstorageurl")) ?: throw SchoolForbidden()
        http.download(target.url, target.headers, out, EduFiles.MATERIAL_MAX_BYTES, true)
    }

    fun eduDisconnect() { eduvidual = null }
}

internal fun untisMultipart(boundary: String, json: String, files: List<EduFileAdd>): ByteArray {
    val out = java.io.ByteArrayOutputStream()
    fun text(value: String) = out.write(value.toByteArray(Charsets.UTF_8))
    text("--$boundary\r\nContent-Disposition: form-data; name=\"request\"; filename=\"blob\"\r\nContent-Type: application/json\r\n\r\n$json\r\n")
    files.forEach { file ->
        text("--$boundary\r\nContent-Disposition: form-data; name=\"attachments\"; filename=\"${EduFiles.cleanName(file.name).replace("\"", "%22")}\"\r\nContent-Type: application/octet-stream\r\n\r\n")
        out.write(file.bytes)
        text("\r\n")
    }
    text("--$boundary--\r\n")
    return out.toByteArray()
}
