package dev.nairolf.schulpult.nativepreview

import dev.nairolf.schulpult.nativepreview.platform.UntisQr
import org.junit.Assert.*
import org.junit.Test

class UntisQrTest {
    private val secret = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
    @Test fun parsesPastedLinkAndAliases() {
        val q = UntisQr.parse("Code: UNTIS://setschool?URL=https%3A%2F%2Funtis.example%2FWebUntis&schoolname=Demo%20School&username=demo&secret=$secret")!!
        assertEquals("untis.example", q.server); assertEquals("Demo School", q.school); assertEquals("demo", q.username); assertEquals(secret, q.secret)
    }
    @Test fun rejectsIncompleteForeignAndInvalidSecrets() {
        assertNull(UntisQr.parse("https://example.invalid/?key=$secret"))
        assertNull(UntisQr.parse("untis://setschool?url=untis.example&school=s&user=u&key=BAD!"))
        assertNull(UntisQr.parse("untis://setschool?url=untis.example&school=s&key=$secret"))
        assertNull(UntisQr.parse("untis://setschool?url=user%40untis.example&school=s&user=u&key=$secret"))
    }
    @Test fun rfc6238SixDigitVectors() {
        assertEquals(287082, UntisQr.totp(secret, 59_000)); assertEquals(81804, UntisQr.totp(secret, 1111111109_000)); assertEquals(5924, UntisQr.totp(secret, 1234567890_000))
    }
}
