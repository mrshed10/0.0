package com.tgstickers.wa.convert

import java.io.ByteArrayOutputStream

/**
 * يجمّع إطارات WebP ثابتة (ناتجة من Bitmap.compress) في ملف WebP متحرك
 * وفق مواصفة حاوية RIFF/WebP (VP8X + ANIM + ANMF) دون أي مكتبة أصلية.
 *
 * كل إطار يجب أن يكون بحجم اللوحة كاملة؛ نستخدم "عدم المزج" حتى يستبدل كل إطار سابقه
 * تماماً مع الحفاظ على الشفافية.
 */
object AnimatedWebpMuxer {

    class Frame(val webp: ByteArray, val durationMs: Int)

    fun mux(frames: List<Frame>, width: Int, height: Int, loopCount: Int = 0): ByteArray {
        require(frames.isNotEmpty()) { "no frames" }
        val body = ByteArrayOutputStream()
        body.write("WEBP".toByteArray(Charsets.US_ASCII))

        // VP8X: علم الشفافية (0x10) + علم الحركة (0x02)
        val vp8x = ByteArrayOutputStream().apply {
            write(0x10 or 0x02); write(0); write(0); write(0)
            writeLe24(width - 1); writeLe24(height - 1)
        }
        body.writeChunk("VP8X", vp8x.toByteArray())

        // ANIM: لون خلفية شفاف + عدد مرات التكرار (0 = بلا نهاية)
        val anim = ByteArrayOutputStream().apply {
            write(0); write(0); write(0); write(0)
            write(loopCount and 0xFF); write((loopCount shr 8) and 0xFF)
        }
        body.writeChunk("ANIM", anim.toByteArray())

        for (frame in frames) {
            val anmf = ByteArrayOutputStream().apply {
                writeLe24(0); writeLe24(0) // X/2 , Y/2
                writeLe24(width - 1); writeLe24(height - 1)
                writeLe24(frame.durationMs.coerceIn(1, 0xFFFFFF))
                write(0x02) // blending = لا مزج، disposal = لا شيء
                write(extractImageChunks(frame.webp))
            }
            body.writeChunk("ANMF", anmf.toByteArray())
        }

        val bodyBytes = body.toByteArray()
        return ByteArrayOutputStream(bodyBytes.size + 8).apply {
            write("RIFF".toByteArray(Charsets.US_ASCII))
            writeLe32(bodyBytes.size)
            write(bodyBytes)
        }.toByteArray()
    }

    /** يعيد مقاطع ALPH و VP8 / VP8L (مع ترويساتها) من ملف WebP ثابت. */
    fun extractImageChunks(webp: ByteArray): ByteArray {
        require(webp.size >= 12 && String(webp, 0, 4, Charsets.US_ASCII) == "RIFF" &&
            String(webp, 8, 4, Charsets.US_ASCII) == "WEBP") { "not a WebP file" }
        val out = ByteArrayOutputStream()
        var pos = 12
        var foundImage = false
        while (pos + 8 <= webp.size) {
            val fourcc = String(webp, pos, 4, Charsets.US_ASCII)
            val size = readLe32(webp, pos + 4)
            val padded = size + (size and 1)
            val end = minOf(webp.size, pos + 8 + padded)
            if (fourcc == "ALPH" || fourcc == "VP8 " || fourcc == "VP8L") {
                out.write(webp, pos, end - pos)
                if (fourcc != "ALPH") foundImage = true
            }
            pos += 8 + padded
        }
        require(foundImage) { "WebP without image data" }
        return out.toByteArray()
    }

    private fun readLe32(b: ByteArray, o: Int): Int =
        (b[o].toInt() and 0xFF) or ((b[o + 1].toInt() and 0xFF) shl 8) or
            ((b[o + 2].toInt() and 0xFF) shl 16) or ((b[o + 3].toInt() and 0xFF) shl 24)

    private fun ByteArrayOutputStream.writeLe24(v: Int) {
        write(v and 0xFF); write((v shr 8) and 0xFF); write((v shr 16) and 0xFF)
    }

    private fun ByteArrayOutputStream.writeLe32(v: Int) {
        writeLe24(v); write((v shr 24) and 0xFF)
    }

    private fun ByteArrayOutputStream.writeChunk(fourcc: String, payload: ByteArray) {
        write(fourcc.toByteArray(Charsets.US_ASCII))
        writeLe32(payload.size)
        write(payload)
        if (payload.size % 2 == 1) write(0)
    }
}
