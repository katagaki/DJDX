package com.tsubuzaki.djdxgo.transfer

import java.security.MessageDigest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class LampTransferTest {

    private fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it) }

    private val identity = LampIdentity.fromPrivateKey(
        MessageDigest.getInstance("SHA-256").digest("lamp-test-vector".toByteArray())
    )!!

    @Test
    fun identityMatchesIOS() {
        assertEquals("cb78c0a2476068038a5bd04c5adb016f3e5f26baac47b0d30b5225c992e2925b", hex(identity.privateKey))
        assertEquals(
            "048369b3e2cc2b57f84e17373086b491b33a15e20d34d6effe410eca60ffd3e5f8" +
                "7db4a87cf9cf40947a55b7bf13b360fc09e6660142334af1e66e1df34113f876",
            hex(identity.publicKey)
        )
        assertEquals("tvHxYaElHEno22xrvtzZYw", identity.contributorId)
        assertEquals("MK51-DPYS-69NM-7335-7SYF-Z93P-1G", identity.deletionCode)
    }

    @Test
    fun transferCodeMatchesIOS() {
        assertEquals("DJDX-ID1:y3jAokdgaAOKW9BMWtsBbz5fJrqsR7DTC1IlyZLikls", identity.transferCode)
        assertEquals(identity, LampIdentity.fromTransferCode(identity.transferCode))
    }

    @Test
    fun rejectsOtherCodes() {
        assertNull(LampIdentity.fromTransferCode("https://djdx.ktgk.app"))
        assertNull(LampIdentity.fromTransferCode("DJDX-ID1:"))
        assertNull(LampIdentity.fromTransferCode("DJDX-ID1:not base64!"))
        assertNull(LampIdentity.fromTransferCode(identity.transferCode.dropLast(4)))
    }

    @Test
    fun qrCodeRoundTripsInEveryOrientation() {
        val code = QRCode.encode(identity.transferCode)
        repeat(4) { turn ->
            val scale = 6
            val margin = 40
            val side = code.width * scale + margin * 2
            val stride = side + 24
            val luminance = ByteArray(stride * side) { 230.toByte() }
            for (y in 0 until code.height * scale) {
                for (x in 0 until code.width * scale) {
                    if (!code[x / scale, y / scale]) continue
                    val last = side - 1
                    val px = x + margin
                    val py = y + margin
                    val (rx, ry) = when (turn) {
                        0 -> px to py
                        1 -> last - py to px
                        2 -> last - px to last - py
                        else -> py to last - px
                    }
                    luminance[ry * stride + rx] = 20
                }
            }
            assertEquals(identity.transferCode, QRCode.decode(luminance, stride, side, side))
        }
        assertNull(QRCode.decode(ByteArray(200 * 200), 200, 200, 200))
    }
}
