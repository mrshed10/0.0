package com.mobabot.root

import com.mobabot.bot.Frame
import java.io.EOFException
import java.io.InputStream

/**
 * يلتقط الشاشة عبر `screencap` الخام (بدون PNG) داخل جلسة su دائمة،
 * ويقرأ البايتات مباشرة من الأنبوب إلى مخزن مؤقت في الذاكرة يُعاد استخدامه في كل إطار
 * (لا ملفات، لا ضغط، لا Bitmap، ولا ضغط على جامع القمامة).
 *
 * صيغة الإخراج الخام: [w:int32][h:int32][format:int32]([dataspace:int32] في الإصدارات الحديثة) ثم w*h*4 بايت.
 */
class ScreenCapturer {

    private var shell: RootShell? = null
    private var extraHeader = -1          // 0 أو 4 حسب إصدار أندرويد
    private var buffer = ByteArray(0)
    private val header = ByteArray(12)

    @Synchronized
    fun start() {
        if (shell?.isAlive() == true) return
        calibrate()
        shell = RootShell.open()
    }

    @Synchronized
    fun stop() {
        shell?.close()
        shell = null
    }

    /** معايرة لمرة واحدة: نعرف حجم الترويسة من الفرق بين الحجم الكلي وحجم البكسلات. */
    private fun calibrate() {
        if (extraHeader >= 0) return
        val p = ProcessBuilder("su", "-c", "screencap").start()
        val all = p.inputStream.readBytes()
        p.waitFor()
        require(all.size > 16) { "screencap لم يُرجع بيانات" }
        val w = le(all, 0); val h = le(all, 4)
        val extra = all.size - 12 - w * h * 4
        require(extra == 0 || extra == 4) { "صيغة screencap غير مدعومة (حجم=${all.size}, ${w}x$h)" }
        extraHeader = extra
    }

    /** يلتقط إطاراً واحداً. الإطار المُرجع صالح حتى الاستدعاء التالي (مخزن مُعاد استخدامه). */
    @Synchronized
    fun capture(): Frame {
        val sh = shell ?: error("ScreenCapturer غير مُشغّل")
        sh.write("screencap 2>/dev/null")
        val input = sh.stdout
        readFully(input, header, 0, 12)
        val w = le(header, 0)
        val h = le(header, 4)
        val format = le(header, 8)
        val payload = extraHeader + w * h * 4
        if (buffer.size < payload) buffer = ByteArray(payload)
        readFully(input, buffer, 0, payload)
        // الصيغة 5 = BGRA_8888 (بعض المحاكيات)، والبقية RGBA/RGBX
        return Frame(w, h, buffer, offset = extraHeader, bgra = format == 5)
    }

    private fun readFully(input: InputStream, dst: ByteArray, off: Int, len: Int) {
        var read = 0
        while (read < len) {
            val n = input.read(dst, off + read, len - read)
            if (n < 0) throw EOFException("انقطعت جلسة su أثناء التقاط الشاشة")
            read += n
        }
    }

    private fun le(b: ByteArray, i: Int): Int =
        (b[i].toInt() and 0xff) or ((b[i + 1].toInt() and 0xff) shl 8) or
            ((b[i + 2].toInt() and 0xff) shl 16) or ((b[i + 3].toInt() and 0xff) shl 24)
}
