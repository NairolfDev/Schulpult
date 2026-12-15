package dev.nairolf.schulpult.nativepreview

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

/** Schulpult credentials and tokens are kept in memory only. */
class FirebaseLanguageClient {
    enum class Reason { DISCONNECTED, BUSY, REQUEST_FAILED, INVALID_RESPONSE, CONFLICT }
    class ClientException(val reason: Reason) : Exception(reason.name)
    private class Conflict : Exception()
    private val lock = Any()
    private var generation = 0
    private var uid = ""
    private var idToken = ""
    private var refreshToken = ""
    private var expiresAt = 0L
    private var state = LanguageSync.State()
    private var running = false
    private var active: HttpURLConnection? = null

    fun disconnect() = synchronized(lock) {
        generation++
        active?.disconnect(); active = null
        uid = ""; idToken = ""; refreshToken = ""; expiresAt = 0
        state = LanguageSync.State(); running = false
    }

    suspend fun connect(email: String, password: String, local: LanguageSync.Language): LanguageSync.Language = withContext(Dispatchers.IO) {
        disconnect()
        val current = synchronized(lock) { generation }
        try {
            val body = JSONObject().put("email", email.trim()).put("password", password).put("returnSecureToken", true)
            val obj = json(request("$AUTH?key=$KEY", "POST", body.toString(), "application/json", null, false, current).first)
            val newUid = obj.optString("localId", "")
            val token = obj.optString("idToken", "")
            val refresh = obj.optString("refreshToken", "")
            if (newUid.isEmpty() || newUid.contains('/') || token.isEmpty() || refresh.isEmpty()) fail(Reason.INVALID_RESPONSE)
            synchronized(lock) {
                check(current); uid = newUid; idToken = token; refreshToken = refresh; expiresAt = expiry(obj.opt("expiresIn"))
            }
            syncInternal(local, current)
        } catch (e: Exception) {
            synchronized(lock) { if (generation == current) disconnect() }
            if (e is ClientException) throw e
            throw ClientException(Reason.REQUEST_FAILED)
        }
    }

    suspend fun sync(local: LanguageSync.Language): LanguageSync.Language = withContext(Dispatchers.IO) {
        val current = synchronized(lock) { generation }
        syncInternal(local, current)
    }
    private fun syncInternal(local: LanguageSync.Language, current: Int): LanguageSync.Language {
        val mine: LanguageSync.Entry?
        val user: String
        synchronized(lock) {
            check(current)
            if (uid.isEmpty()) fail(Reason.DISCONNECTED)
            if (running) fail(Reason.BUSY)
            running = true; user = uid; mine = state.prepare(local, System.currentTimeMillis())
        }
        try {
            val base = "projects/$PROJECT/databases/(default)/documents"
            val name = "$base/users/$user/schulpult/settings"
            val encoded = URLEncoder.encode(user, "UTF-8").replace("+", "%20")
            repeat(4) { attempt ->
                val token = token(current)
                val (body, status) = request("$FIRESTORE/$base/users/$encoded/schulpult/settings", "GET", null, null, token, true, current)
                val doc = if (status == 404) JSONObject() else json(body)
                val remote = LanguageSync.read(doc)
                val merged = LanguageSync.merge(mine, remote)
                val write = LanguageSync.commit(name, doc, merged, remote)
                if (write != null) {
                    try { request("$FIRESTORE/$base:commit", "POST", write.toString(), "application/json", token, false, current) }
                    catch (_: Conflict) { if (attempt < 3) return@repeat else fail(Reason.CONFLICT) }
                }
                return synchronized(lock) { check(current); state.finish(merged, local) }
            }
            fail(Reason.CONFLICT)
        } finally { synchronized(lock) { if (generation == current) running = false } }
    }
    internal fun userId(): String? = synchronized(lock) { uid.takeIf { it.isNotEmpty() } }

    internal suspend fun syncProfile(
        expectedUid: String,
        profileId: String,
        entries: Map<String, NativeProfileSync.Entry>,
        accept: (String) -> Boolean = NativeProfileSync::isField,
    ): Map<String, NativeProfileSync.Entry> = withContext(Dispatchers.IO) {
        val current = synchronized(lock) {
            if (uid != expectedUid || uid.isEmpty()) fail(Reason.DISCONNECTED)
            if (running) fail(Reason.BUSY)
            running = true
            generation
        }
        try {
            val base = "projects/$PROJECT/databases/(default)/documents"
            val name = "$base/users/$expectedUid/schulpult/$profileId"
            val encoded = URLEncoder.encode(expectedUid, "UTF-8").replace("+", "%20")
            repeat(4) { attempt ->
                val token = token(current)
                val (body, status) = request("$FIRESTORE/$base/users/$encoded/schulpult/$profileId", "GET", null, null, token, true, current)
                val doc = if (status == 404) JSONObject() else json(body)
                val remote = NativeProfileSync.read(doc, accept)
                val merged = NativeProfileSync.merge(entries, remote)
                val write = NativeProfileSync.commit(name, doc, merged, remote, accept)
                if (write != null) {
                    try {
                        request("$FIRESTORE/$base:commit", "POST", write.toString(), "application/json", token, false, current)
                    } catch (_: Conflict) {
                        if (attempt < 3) return@repeat
                        fail(Reason.CONFLICT)
                    }
                }
                return@withContext synchronized(lock) { check(current); merged }
            }
            fail(Reason.CONFLICT)
        } finally {
            synchronized(lock) { if (generation == current) running = false }
        }
    }

    private fun token(current: Int): String {
        val refresh: String
        synchronized(lock) {
            check(current)
            if (idToken.isNotEmpty() && System.currentTimeMillis() < expiresAt) return idToken
            refresh = refreshToken
        }
        if (refresh.isEmpty()) fail(Reason.DISCONNECTED)
        val body = "grant_type=refresh_token&refresh_token=" + URLEncoder.encode(refresh, "UTF-8")
        val obj = json(request("$TOKEN?key=$KEY", "POST", body, "application/x-www-form-urlencoded", null, false, current).first)
        val token = obj.optString("id_token", "")
        if (token.isEmpty()) fail(Reason.INVALID_RESPONSE)
        synchronized(lock) {
            check(current); idToken = token
            obj.optString("refresh_token", "").takeIf { it.isNotEmpty() }?.let { refreshToken = it }
            expiresAt = expiry(obj.opt("expires_in"))
        }
        return token
    }
    private fun request(url: String, method: String, body: String?, contentType: String?, token: String?, notFound: Boolean, current: Int): Pair<String, Int> {
        var connection: HttpURLConnection? = null
        try {
            val conn = URL(url).openConnection() as HttpURLConnection
            connection = conn
            synchronized(lock) { check(current); active = conn }
            conn.instanceFollowRedirects = false
            conn.connectTimeout = 20000; conn.readTimeout = 20000; conn.useCaches = false
            conn.requestMethod = method
            if (contentType != null) conn.setRequestProperty("Content-Type", contentType)
            if (token != null) conn.setRequestProperty("Authorization", "Bearer $token")
            if (body != null) { conn.doOutput = true; conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) } }
            val status = conn.responseCode
            val data = (if (status in 200..299) conn.inputStream else conn.errorStream)?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
            synchronized(lock) { check(current) }
            if (status in 200..299 || (notFound && status == 404)) return data to status
            val errorStatus = try { JSONObject(data).optJSONObject("error")?.optString("status") } catch (_: Exception) { null }
            if (url.endsWith(":commit") && errorStatus in setOf("FAILED_PRECONDITION", "ALREADY_EXISTS", "ABORTED")) throw Conflict()
            fail(Reason.REQUEST_FAILED)
        } catch (e: Conflict) { throw e }
        catch (e: ClientException) { throw e }
        catch (_: Exception) { synchronized(lock) { check(current) }; fail(Reason.REQUEST_FAILED) }
        finally { synchronized(lock) { if (active === connection) active = null }; connection?.disconnect() }
    }
    private fun json(raw: String): JSONObject = try { JSONObject(raw) } catch (_: Exception) { fail(Reason.INVALID_RESPONSE) }
    private fun expiry(raw: Any?): Long {
        val seconds = raw?.toString()?.toDoubleOrNull()?.takeIf { it.isFinite() } ?: 3600.0
        return System.currentTimeMillis() + ((seconds - 300).coerceIn(0.0, 86400.0 * 365) * 1000).toLong()
    }
    private fun check(current: Int) { if (current != generation) fail(Reason.DISCONNECTED) }
    private fun fail(reason: Reason): Nothing = throw ClientException(reason)
    companion object {
        private const val KEY = "AIzaSyDyLJRt_s14KXhpGhBcDU9i035BXJTorrU"
        private const val PROJECT = "tradinggame-austria-prod"
        private const val AUTH = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword"
        private const val TOKEN = "https://securetoken.googleapis.com/v1/token"
        private const val FIRESTORE = "https://firestore.googleapis.com/v1"
    }
}
