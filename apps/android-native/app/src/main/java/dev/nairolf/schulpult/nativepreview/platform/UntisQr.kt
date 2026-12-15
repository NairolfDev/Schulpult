package dev.nairolf.schulpult.nativepreview.platform

import java.net.URI
import java.net.URLDecoder
import java.nio.ByteBuffer
import java.util.Locale
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/** A user-provided WebUntis app key. Never print or log this object. */
class UntisQrData(val server: String, val school: String, val username: String, val secret: String)

object UntisQr {
    private const val ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

    /** Reads the standard setschool link in pasted text. */
    fun parse(raw: String): UntisQrData? {
        return try {
        val match = Regex("untis://setschool\\S*", RegexOption.IGNORE_CASE).find(raw.trim()) ?: return null
        val uri = URI(match.value)
        if (!uri.scheme.equals("untis", true) || !uri.host.equals("setschool", true) || uri.userInfo != null || uri.port != -1) return null
        val params = linkedMapOf<String, String>()
        uri.rawQuery?.split('&')?.forEach { part ->
            val p = part.split('=', limit = 2)
            if (p.size == 2) params.putIfAbsent(URLDecoder.decode(p[0], "UTF-8").lowercase(Locale.ROOT), URLDecoder.decode(p[1], "UTF-8").trim())
        }
        fun param(vararg keys: String) = params.entries.firstOrNull { it.key in keys }?.value.orEmpty()
        val input = param("url", "server").replace(Regex("^https?://", RegexOption.IGNORE_CASE), "").substringBefore('/').trim()
        val hostUri = URI("https://$input")
        if (hostUri.host.isNullOrBlank() || hostUri.userInfo != null || hostUri.rawQuery != null || hostUri.fragment != null || hostUri.path.orEmpty().isNotEmpty()) return null
        val school = param("school", "schoolname")
        val username = param("user", "username")
        val secret = param("key", "secret").replace(" ", "").uppercase(Locale.ROOT)
        if (school.isBlank() || username.isBlank() || decode(secret).size < 10) return null
        UntisQrData(input, school, username, secret)
        } catch (_: Exception) { null }
    }

    /** RFC 6238, HMAC-SHA1, 30-second step and six digits. */
    fun totp(secret: String, epochMillis: Long): Int {
        require(epochMillis >= 0)
        val key = decode(secret)
        require(key.isNotEmpty())
        val mac = Mac.getInstance("HmacSHA1")
        mac.init(SecretKeySpec(key, "HmacSHA1"))
        val hash = mac.doFinal(ByteBuffer.allocate(8).putLong(epochMillis / 1000 / 30).array())
        val i = hash.last().toInt() and 15
        val binary = ((hash[i].toInt() and 127) shl 24) or ((hash[i + 1].toInt() and 255) shl 16) or ((hash[i + 2].toInt() and 255) shl 8) or (hash[i + 3].toInt() and 255)
        return binary % 1_000_000
    }

    private fun decode(secret: String): ByteArray {
        val bytes = ArrayList<Byte>()
        var buffer = 0
        var bits = 0
        for (c in secret.uppercase(Locale.ROOT)) {
            if (c.isWhitespace() || c == '=' || c == '-') continue
            val value = ALPHABET.indexOf(c)
            require(value >= 0)
            buffer = (buffer shl 5) or value
            bits += 5
            if (bits >= 8) {
                bits -= 8
                bytes.add((buffer shr bits).toByte())
                buffer = buffer and ((1 shl bits) - 1)
            }
        }
        return bytes.toByteArray()
    }
}
