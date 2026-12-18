package com.tgstickers.wa

import com.tgstickers.wa.convert.AnimatedWebpMuxer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.ByteArrayOutputStream

class AnimatedWebpMuxerTest {
    private fun le32(v: Int) = byteArrayOf(v.toByte(), (v shr 8).toByte(), (v shr 16).toByte(), (v shr 24).toByte())
    private fun chunk(fourcc: String, payload: ByteArray) = ByteArrayOutputStream().apply {
        write(fourcc.toByteArray()); write(le32(payload.size)); write(payload); if (payload.size % 2 == 1) write(0)
    }.toByteArray()

    private fun webp(vararg chunks: ByteArray): ByteArray {
        val body = ByteArrayOutputStream().apply { write("WEBP".toByteArray()); chunks.forEach { write(it) } }.toByteArray()
        return "RIFF".toByteArray() + le32(body.size) + body
    }

    private fun readLe(b: ByteArray, o: Int, n: Int) = (0 until n).sumOf { (b[o + it].toInt() and 0xFF) shl (8 * it) }

    @Test fun extractsAlphaAndImageChunksOnly() {
        val alph = chunk("ALPH", byteArrayOf(1, 2, 3))
        val vp8 = chunk("VP8 ", byteArrayOf(4, 5, 6, 7))
        val file = webp(chunk("VP8X", ByteArray(10)), alph, vp8, chunk("EXIF", byteArrayOf(9)))
        assertArrayEquals(alph + vp8, AnimatedWebpMuxer.extractImageChunks(file))
    }

    @Test fun producesValidContainer() {
        val f1 = webp(chunk("VP8L", byteArrayOf(1, 2, 3)))
        val f2 = webp(chunk("VP8 ", byteArrayOf(4, 5)))
        val out = AnimatedWebpMuxer.mux(listOf(AnimatedWebpMuxer.Frame(f1, 50), AnimatedWebpMuxer.Frame(f2, 70)), 512, 512)

        assertEquals("RIFF", String(out, 0, 4))
        assertEquals(out.size - 8, readLe(out, 4, 4))
        assertEquals("WEBP", String(out, 8, 4))
        assertEquals("VP8X", String(out, 12, 4))
        assertEquals(0x12, out[20].toInt()) // alpha + animation
        assertEquals(511, readLe(out, 24, 3))
        assertEquals(511, readLe(out, 27, 3))
        assertEquals("ANIM", String(out, 30, 4))

        // اجتياز المقاطع: يجب أن تكون ANMF مرتين بالمدد الصحيحة
        var pos = 30
        val durations = mutableListOf<Int>()
        while (pos < out.size) {
            val fourcc = String(out, pos, 4)
            val size = readLe(out, pos + 4, 4)
            if (fourcc == "ANMF") durations += readLe(out, pos + 8 + 12, 3)
            pos += 8 + size + (size and 1)
        }
        assertEquals(out.size, pos)
        assertEquals(listOf(50, 70), durations)
    }
}
