package dev.nairolf.schulpult.nativepreview

import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64

/**
 * Anmeldung im Browser wie die Moodle-App: Eduvidual schickt `moodlemobile://token=…` mit einer Unterschrift über den eigenen
 * [passport]. Ein Link ohne passende Unterschrift (fremde Seite, alte Anmeldung) wird verworfen.
 */
internal object EduvidualSso {
    const val SCHEME = "moodlemobile"
    fun passport(): String = ByteArray(16).also(SecureRandom()::nextBytes).joinToString("") { "%02x".format(it) }
    fun launchUrl(passport: String) = "${EduFiles.HOST}/admin/tool/mobile/launch.php?service=moodle_mobile_app&passport=$passport&urlscheme=$SCHEME"

    fun token(link: String, passport: String): String? {
        if (passport.isEmpty()) return null
        val code = Regex("^$SCHEME://.*token=([A-Za-z0-9+/=_-]+)").find(link)?.groupValues?.get(1) ?: return null
        val parts = try {
            String(Base64.getDecoder().decode(code.replace('-', '+').replace('_', '/').trimEnd('=')), Charsets.UTF_8).split(":::")
        } catch (_: IllegalArgumentException) { return null }
        val signed = listOf(EduFiles.HOST, EduFiles.HOST.replace("www.", "")).any { md5(it + passport) == parts[0] }
        return parts.getOrNull(1)?.takeIf { signed && Regex("\\w+").matches(it) }
    }
    /** Nur für die Unterschrift von Moodle. */
    private fun md5(value: String) = MessageDigest.getInstance("MD5").digest(value.toByteArray()).joinToString("") { "%02x".format(it) }
}
