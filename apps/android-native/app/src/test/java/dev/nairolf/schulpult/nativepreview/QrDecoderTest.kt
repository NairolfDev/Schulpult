package dev.nairolf.schulpult.nativepreview

import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import java.nio.ByteBuffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class QrDecoderTest {
    @Test
    fun readsPaddedCameraPlane() {
        val payload = "untis://setschool?url=untis.example&school=Testschule&user=fixture"
        val code = QRCodeWriter().encode(payload, BarcodeFormat.QR_CODE, 240, 240)
        val pixelStride = 2
        val rowStride = code.width * pixelStride + 8
        val offset = 4
        val buffer = ByteBuffer.allocate(offset + rowStride * code.height)
        buffer.position(offset)
        val decoder = QrDecoder()
        assertNull(decoder.decode(buffer, code.width, code.height, rowStride, pixelStride))
        for (row in 0 until code.height) {
            for (column in 0 until code.width) {
                val luminance = if (code[column, row]) 0.toByte() else 255.toByte()
                buffer.put(offset + row * rowStride + column * pixelStride, luminance)
            }
        }
        assertEquals(payload, decoder.decode(buffer, code.width, code.height, rowStride, pixelStride))
    }
}
