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
private data class HttpResult(val status: Int, val text: String, val cookies: List<String>)
private fun request(url: String, body: String? = null, contentType: String? = null, headers: Map<String,String> = emptyMap(), singleSend: Boolean = false): HttpResult {
    val connection = URL(url).openConnection() as HttpURLConnection
    connection.instanceFollowRedirects = false; connection.connectTimeout = 25000; connection.readTimeout = 25000
    try {
        headers.forEach { (k,v) -> connection.setRequestProperty(k,v) }
        if (body != null) {
            val payload = body.toByteArray(Charsets.UTF_8)
            connection.requestMethod = "POST"
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", contentType ?: "application/json")
            if (singleSend) connection.setFixedLengthStreamingMode(payload.size)
            connection.outputStream.use { it.write(payload) }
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

/** Streams a course file into [out]. No redirects, not a web page or JSON error, never more than [max] bytes. Returns the byte count. */
private fun eduDownloadTo(url: String, out: java.io.OutputStream, max: Long): Long {
    val connection = URL(url).openConnection() as HttpURLConnection
    connection.instanceFollowRedirects = false; connection.connectTimeout = 25000; connection.readTimeout = 60000
    try {
        check(connection.responseCode == 200 && !Regex("json|html", RegexOption.IGNORE_CASE).containsMatchIn(connection.contentType.orEmpty())) { "Download failed" }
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

class SchoolRepository {
    private var credentials: Credentials? = null
    private var cookie = ""; private var bearer: String? = null; private var personId = 0; private var personType = 5
    private data class EduvidualSession(val token: String, val userId: Long, val functions: Set<String>)
    private class EduvidualConnection(val username: String, val password: String) {
        val renewal = Mutex()
        var session: EduvidualSession? = null
    }
    private var eduvidual: EduvidualConnection? = null
    private val eduWrites = Mutex()
    private fun rpc(method: String, params: JSONObject, retry: Boolean = true): Any? {
        val c = credentials ?: error("Not connected")
        val r = request("${base(c.server)}/WebUntis/jsonrpc.do?school=${encoded(c.school)}", JSONObject().put("id","1").put("jsonrpc","2.0").put("method",method).put("params",params).toString(), headers=if(cookie.isNotEmpty()) mapOf("Cookie" to cookie) else emptyMap())
        if(r.status == 401 && retry) { loginSync(c); return rpc(method,params,false) }
        check(r.status in 200..299) { "WebUntis unavailable" }
        val response = JSONObject(r.text)
        val e = response.optJSONObject("error")
        if(e != null) { if(e.optInt("code") == -8520 && retry) { loginSync(c); return rpc(method,params,false) }; error("WebUntis request failed") }
        return response.opt("result")
    }
    @Synchronized private fun loginSync(c: Credentials) {
        credentials = c; cookie = ""; bearer = null
        personId = 0; personType = 5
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
            check(!response.has("error")) { "Login failed" }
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
            val response = JSONObject(r.text); check(!response.has("error")) { "Login failed" }
            val result = response.getJSONObject("result")
            personId = result.optInt("personId"); personType = result.optInt("personType", 5).let { if (it == 0) 5 else it }
            cookie = r.cookies.joinToString("; "); if (cookie.isEmpty()) cookie = "JSESSIONID=${result.getString("sessionId")}"
        }
        bearer = try {
            val token = request("${base(c.server)}/WebUntis/api/token/new", headers = mapOf("Cookie" to cookie))
            if (token.status == 200) {
                val body = token.text.trim()
                val value = when {
                    body.startsWith("{") -> JSONObject(body).let { it.optString("token").ifBlank { it.optString("jwt").ifBlank { it.optString("result") } } }
                    body.startsWith("\"") -> org.json.JSONTokener(body).nextValue() as? String ?: ""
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
    }
    suspend fun login(c: Credentials) = withContext(Dispatchers.IO) { loginSync(c) }
    /** A report is sent once, bound to the session the user confirmed; never renew or replay it. */
    internal suspend fun reportAbsence(confirmed: Credentials, report: NativeAbsenceReport.Data): NativeAbsenceReport.Result = withContext(Dispatchers.IO) {
        synchronized(this@SchoolRepository) {
            if (!report.valid()) return@synchronized NativeAbsenceReport.Result.INVALID
            val c = credentials
            if (c == null || c.server != confirmed.server || c.school != confirmed.school || c.username != confirmed.username ||
                c.password != confirmed.password || c.secret != confirmed.secret || personId <= 0 || personType != 5 || cookie.isBlank())
                return@synchronized NativeAbsenceReport.Result.AUTH
            val headers = mutableMapOf("Accept" to "application/json", "Cookie" to cookie)
            bearer?.let { headers["Authorization"] = "Bearer $it" }
            try {
                val response = request("${base(c.server)}/WebUntis/api/classreg/absences/students", report.json(personId).toString(), headers = headers, singleSend = true)
                NativeAbsenceReport.classify(response.status, response.text)
            } catch (_: Exception) { NativeAbsenceReport.Result.UNCERTAIN }
        }
    }
    /** Detail of one inbox message. WebUntis marks it as read on the server. Null if unavailable. */
    internal suspend fun messageDetail(id: Long): JSONObject? = withContext(Dispatchers.IO) {
        val c = credentials ?: error("Not connected")
        fun call(): HttpResult {
            val headers = mutableMapOf("Accept" to "application/json", "Cookie" to cookie)
            bearer?.let { headers["Authorization"] = "Bearer $it" }
            return request("${base(c.server)}/WebUntis/api/rest/view/v1/messages/$id", headers = headers)
        }
        var result = call()
        if (result.status == 401) { loginSync(c); result = call() }
        if (result.status !in 200..299) null else org.json.JSONTokener(result.text).nextValue() as? JSONObject
    }
    private fun timetableFor(type: Int, id: Int, start: LocalDate, end: LocalDate): List<Lesson> {
        val fmt=DateTimeFormatter.BASIC_ISO_DATE
        val options=JSONObject().put("element",JSONObject().put("id",id).put("type",type)).put("startDate",start.format(fmt).toInt()).put("endDate",end.format(fmt).toInt()).put("showInfo",true).put("showSubstText",true).put("subjectFields",JSONArray(listOf("id","name","longname"))).put("roomFields",JSONArray(listOf("id","name","longname"))).put("teacherFields",JSONArray(listOf("id","name","longname")))
        return SchoolParsers.lessons(rpc("getTimetable",JSONObject().put("options",options)) as? JSONArray ?: JSONArray())
    }
    suspend fun timetable(start: LocalDate, end: LocalDate): List<Lesson> = withContext(Dispatchers.IO) {
        timetableFor(personType, personId, start, end)
    }
    suspend fun entityTimetable(type: Int, id: Int, start: LocalDate, end: LocalDate): List<Lesson> = withContext(Dispatchers.IO) {
        timetableFor(type, id, start, end)
    }
    internal suspend fun entities(): Map<Int, List<SchoolEntity>> = withContext(Dispatchers.IO) {
        fun load(method: String, type: Int): List<SchoolEntity> = try {
            val arr = rpc(method, JSONObject()) as? JSONArray ?: return emptyList()
            (0 until arr.length()).mapNotNull { arr.optJSONObject(it) }.mapNotNull { o ->
                val id = o.optInt("id").takeIf { it > 0 } ?: return@mapNotNull null
                val name = o.optString("name").ifBlank { return@mapNotNull null }
                SchoolEntity(id, name, o.optString("longName").ifBlank { o.optString("longname") }, type)
            }.sortedBy { it.name.lowercase() }
        } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled } catch (_: Exception) { emptyList() }
        mapOf(
            2 to load("getTeachers", 2),
            1 to load("getKlassen", 1),
            4 to load("getRooms", 4),
            3 to load("getSubjects", 3),
        )
    }
    internal suspend fun timegridUnits(): List<Pair<Int, Int>> = withContext(Dispatchers.IO) {
        try {
            val arr = rpc("getTimegridUnits", JSONObject()) as? JSONArray ?: return@withContext emptyList()
            (0 until arr.length()).mapNotNull { arr.optJSONObject(it) }
                .flatMap { row ->
                    val units = row.optJSONArray("timeUnits")
                    if (units != null) (0 until units.length()).mapNotNull { units.optJSONObject(it) } else listOf(row)
                }
                .mapNotNull { u ->
                    val s = u.optInt("startTime")
                    val e = u.optInt("endTime")
                    if (e > s && s in 0..2359 && e in 0..2359) s to e else null
                }.distinct().sortedBy { it.first }
        } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled } catch (_: Exception) { emptyList() }
    }
    /** Optional REST modules are fetched independently. A null result means unavailable, not empty. */
    suspend fun modules(today: LocalDate, absenceOnly: Boolean = false): Map<String, JSONArray?> = withContext(Dispatchers.IO) {
        val c = credentials ?: error("Not connected")
        val format = DateTimeFormatter.BASIC_ISO_DATE
        val dates = mapOf("startDate" to today.format(format), "endDate" to today.plusMonths(6).format(format))
        val defaultYear = LocalDate.of(if (today.monthValue >= 9) today.year else today.year - 1, 9, 1)
        fun calendarData(method: String): Any? = try {
            rpc(method, JSONObject())
        } catch (_: Exception) { null }
        val schoolYear = if (absenceOnly) calendarData("getCurrentSchoolyear") as? JSONObject else null
        val grid = if (absenceOnly) calendarData("getTimegridUnits") as? JSONArray else null
        val holidays = if (absenceOnly) calendarData("getHolidays") as? JSONArray else null
        val calendar = NativeAbsenceStats.calendar(today, schoolYear, grid, holidays)
        fun rest(path: String, params: Map<String, String>): HttpResult {
            val query = params.entries.joinToString("&") { "${encoded(it.key)}=${encoded(it.value)}" }
            fun call(): HttpResult {
                val headers = mutableMapOf("Accept" to "application/json", "Cookie" to cookie)
                bearer?.let { headers["Authorization"] = "Bearer $it" }
                return request("${base(c.server)}/WebUntis/api/$path?$query", headers = headers)
            }
            val first = call()
            if (first.status != 401) return first
            loginSync(c)
            return call()
        }
        fun fetch(path: String, params: Map<String, String>, keys: List<String>): JSONArray? = try {
            val result = rest(path, params)
            if (result.status !in 200..299) null else ModuleParsers.records(result.text, keys)
        } catch (_: Exception) { null }
        val exams = if (absenceOnly) null else fetch("exams", dates + mapOf("klasseId" to "-1", "withGrades" to "true") + (if (personId > 0) mapOf("studentId" to personId.toString()) else emptyMap()), listOf("exams", "items", "rows"))
        // Homework lesson-to-subject mappings require the complete response, handled separately below.
        val homework = if (absenceOnly) null else try {
            val result = rest("homeworks/lessons", dates)
            if (result.status !in 200..299) null else ModuleParsers.homework(result.text)
        } catch (_: Exception) { null }
        val start = if (absenceOnly) calendar.start else defaultYear
        val end = if (absenceOnly) maxOf(start, minOf(today, calendar.end)) else today
        val absences = if (personId <= 0) null else fetch("classreg/absences/students", mapOf("startDate" to start.format(format), "endDate" to end.format(format), "studentId" to personId.toString(), "excuseStatusId" to "-1"), listOf("absences", "items", "rows"))
        if (absenceOnly) {
            // Schuldaten für die Entschuldigung (Name, Schule, Klasse, Klassenlehrkraft); jeder Teil ist freiwillig.
            fun object_(path: String, params: Map<String, String> = emptyMap()): JSONObject? = try {
                rest(path, params).takeIf { it.status in 200..299 }?.let { org.json.JSONTokener(it.text).nextValue() as? JSONObject }
            } catch (_: Exception) { null }
            val context = JSONObject().put("year", schoolYear).put("grid", grid).put("holidays", holidays)
                .put("appData", object_("rest/view/v1/app/data"))
                .put("pageConfig", object_("public/timetable/weekly/pageconfig", mapOf("type" to "1", "date" to today.toString(), "isMyTimetableSelected" to "true")))
            return@withContext mapOf("absence_ledger" to absences, "absence_calendar" to JSONArray().put(context))
        }
        // Klassenbuch wie WebUntisClient.getClassRegEvents in Flutter: JSON-RPC, 30 Tage zurück bis 7 Tage voraus; null = nicht angeboten.
        val classreg = try {
            rpc("getClassregEvents", JSONObject().put("startDate", today.minusDays(30).format(format).toInt()).put("endDate", today.plusDays(7).format(format).toInt())) as? JSONArray
        } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled } catch (_: Exception) { null }
        // Notenimport wie in Flutter: Prüfungen mit Noten ab Schuljahresbeginn und die freigegebene Notenliste (undokumentiert, tolerant gelesen; als Wurzel in einem Array).
        val yearExams = fetch("exams", mapOf("startDate" to defaultYear.format(format), "endDate" to today.format(format), "klasseId" to "-1", "withGrades" to "true") + (if (personId > 0) mapOf("studentId" to personId.toString()) else emptyMap()), listOf("exams", "items", "rows"))
        val grades = try {
            val result = rest("classreg/grade/gradeList", mapOf("personId" to personId.toString(), "startDate" to defaultYear.format(format), "endDate" to today.format(format)))
            if (result.status !in 200..299) null else JSONArray().put(org.json.JSONTokener(result.text).nextValue())
        } catch (_: Exception) { null }
        // Startkarten Nachrichten, Ferien und Neuigkeiten wie in Flutter (getMessages, getHolidays, getNews); jede Quelle ist freiwillig.
        val messages = fetch("rest/view/v1/messages", emptyMap(), listOf("incomingMessages", "messages", "items", "rows"))
        val schoolHolidays = try { rpc("getHolidays", JSONObject()) as? JSONArray } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled } catch (_: Exception) { null }
        val news = fetch("public/news/newsWidgetData", mapOf("date" to today.format(format)), listOf("messagesOfDay", "messages", "items"))
        mapOf("exams" to exams, "homework" to homework, "absences" to absences, "classreg" to classreg, "examsYear" to yearExams, "grades" to grades,
            "messages" to messages, "holidays" to schoolHolidays, "news" to news)
    }
    suspend fun eduLogin(username: String, password: String) {
        eduvidual = EduvidualConnection(username, password)
        eduRead { Unit }
    }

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

    private fun eduAuthenticate(username: String, password: String): EduvidualSession {
        val login = request(
            "https://www.eduvidual.at/login/token.php",
            form(mapOf("username" to username, "password" to password, "service" to "moodle_mobile_app")),
            "application/x-www-form-urlencoded",
        )
        check(login.status == 200) { "Eduvidual login failed" }
        val tokenResponse = JSONObject(login.text)
        check(!tokenResponse.isNull("token")) { "Eduvidual login failed" }
        val token = tokenResponse.getString("token")
        check(token.isNotBlank()) { "Eduvidual login failed" }
        val info = eduCall(token, "core_webservice_get_site_info") as JSONObject
        val functions = info.optJSONArray("functions")
        val names = (0 until (functions?.length() ?: 0)).mapNotNull { index ->
            functions?.optJSONObject(index)?.optString("name")?.takeIf(String::isNotBlank)
        }.toSet()
        val userId = info.optLong("userid")
        check(userId > 0) { "Invalid Eduvidual account" }
        return EduvidualSession(token, userId, names)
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
            check(state.drafts && state.textEnabled && state.canEdit)
        } else {
            check(state.authorizesSubmission(accepted))
        }
        val function = if (text != null) "mod_assign_save_submission" else "mod_assign_submit_for_grading"
        val fields = if (text != null) mapOf("assignmentid" to assignmentId.toString(), "plugindata[onlinetext_editor][text]" to EduWrite.html(text), "plugindata[onlinetext_editor][format]" to "1", "plugindata[onlinetext_editor][itemid]" to "0")
        else mapOf("assignmentid" to assignmentId.toString(), "acceptsubmissionstatement" to if (state.statement) "1" else "0")
        try {
            withContext(Dispatchers.IO) {
                check(eduvidual === connection)
                EduWrite.checkResponse(eduCall(session, function, fields))
            }
            check(eduvidual === connection)
            val confirmed = eduRead { eduWriteState(it, courseId, assignmentId) }
            check(if (text != null) confirmed.state == "draft" && confirmed.html == EduWrite.html(text) else confirmed.state == "submitted")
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
        check(files.editable && state.drafts)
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
        return eduRead { session -> eduDownloadTo(EduFiles.tokenFileUrl(item.fileUrl, session.token), out, EduFiles.MATERIAL_MAX_BYTES) }
    }

    private suspend fun <T> eduRead(read: suspend (EduvidualSession) -> T): T {
        val connection = eduvidual ?: throw EduvidualUnavailable()
        suspend fun authenticate(expired: EduvidualSession? = null): EduvidualSession = connection.renewal.withLock {
            check(eduvidual === connection)
            val current = connection.session
            if (current != null && current !== expired) return@withLock current

            val session = withContext(Dispatchers.IO) { eduAuthenticate(connection.username, connection.password) }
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
                "accessexception", "nopermissions", "webservice_access_exception" -> throw EduvidualUnavailable()
                else -> error("Eduvidual request failed")
            }
        }
        check(value is JSONObject || value is JSONArray || value === JSONObject.NULL) { "Invalid Eduvidual response" }
        return value
    }

    fun eduDisconnect() { eduvidual = null }
    fun clear() { credentials=null; cookie=""; bearer=null; eduDisconnect() }
}
