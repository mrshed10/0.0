package com.tgstickers.wa.convert

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.media.MediaMetadataRetriever
import android.os.Build
import com.airbnb.lottie.LottieComposition
import com.airbnb.lottie.LottieCompositionFactory
import com.airbnb.lottie.LottieDrawable
import com.tgstickers.wa.convert.WhatsAppSpec.ANIMATED_MAX_BYTES
import com.tgstickers.wa.convert.WhatsAppSpec.MAX_ANIMATION_MS
import com.tgstickers.wa.convert.WhatsAppSpec.MIN_FRAME_MS
import com.tgstickers.wa.convert.WhatsAppSpec.STATIC_MAX_BYTES
import com.tgstickers.wa.convert.WhatsAppSpec.STICKER_SIZE
import com.tgstickers.wa.convert.WhatsAppSpec.TRAY_MAX_BYTES
import com.tgstickers.wa.convert.WhatsAppSpec.TRAY_SIZE
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.Closeable
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.util.zip.GZIPInputStream
import kotlin.math.ceil
import kotlin.math.min

/** ملصق جاهز لواتساب + صورة مصغّرة 96×96 تصلح أيقونةً للحزمة. */
class ConvertedSticker(val webp: ByteArray, val animated: Boolean, val tray: Bitmap)

/**
 * يحوّل ملصقات تيليجرام (WebP ثابت، TGS متحرك، WebM فيديو) إلى WebP مطابق لشروط واتساب:
 * 512×512 بخلفية شفافة مع الحفاظ على الأبعاد، وحجم أقل من 100KB (ثابت) أو 500KB (متحرك).
 */
class StickerConverter(private val cacheDir: File) {

    fun convertStatic(bytes: ByteArray): ConvertedSticker {
        val src = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            ?: throw IOException("تعذّرت قراءة صورة الملصق")
        val canvas = newCanvasBitmap()
        drawFitted(src, canvas)
        src.recycle()
        val webp = encodeStatic(canvas)
        val tray = Bitmap.createScaledBitmap(canvas, TRAY_SIZE, TRAY_SIZE, true)
        canvas.recycle()
        return ConvertedSticker(webp, animated = false, tray = tray)
    }

    fun convertTgs(bytes: ByteArray): ConvertedSticker = LottieFrameSource(bytes).use { encodeAnimated(it) }

    fun convertWebm(bytes: ByteArray): ConvertedSticker {
        val tmp = File.createTempFile("sticker", ".webm", cacheDir)
        try {
            tmp.writeBytes(bytes)
            return VideoFrameSource(tmp).use { encodeAnimated(it) }
        } finally {
            tmp.delete()
        }
    }

    /** يجرّب الضغط بلا فقد أولاً، ثم يخفّض الجودة تدريجياً حتى يصبح الحجم أقل من 100KB. */
    private fun encodeStatic(bmp: Bitmap): ByteArray {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val lossless = compress(bmp, Bitmap.CompressFormat.WEBP_LOSSLESS, 100)
            if (lossless.size <= STATIC_MAX_BYTES) return lossless
        }
        for (q in intArrayOf(92, 85, 78, 70, 60, 50, 40, 30, 20, 10, 5)) {
            val data = encodeLossy(bmp, q)
            if (data.size <= STATIC_MAX_BYTES) return data
        }
        throw IOException("تعذّر ضغط الملصق إلى أقل من 100KB")
    }

    /** محاولات (إطار/ثانية، جودة) من الأفضل إلى الأصغر حجماً حتى يصبح الملف أقل من 500KB. */
    private fun encodeAnimated(source: FrameSource): ConvertedSticker {
        val duration = source.durationMs.coerceIn(100, MAX_ANIMATION_MS - 100)
        val canvas = newCanvasBitmap()
        try {
            source.render(duration / 3, canvas)
            val tray = Bitmap.createScaledBitmap(canvas, TRAY_SIZE, TRAY_SIZE, true)

            for ((fps, quality) in ATTEMPTS) {
                val frameMs = maxOf(MIN_FRAME_MS, 1000 / fps)
                val count = maxOf(1, ceil(duration / frameMs.toDouble()).toInt())
                val encoded = ArrayList<ByteArray>()
                val durations = ArrayList<Int>()
                var total = 0
                var tooBig = false
                for (i in 0 until count) {
                    val t = i * frameMs
                    val d = if (i == count - 1) maxOf(MIN_FRAME_MS, duration - t) else frameMs
                    source.render(t, canvas)
                    val data = encodeLossy(canvas, quality)
                    // دمج الإطارات المتطابقة لتوفير الحجم
                    if (encoded.isNotEmpty() && encoded.last().contentEquals(data)) {
                        durations[durations.size - 1] += d
                        continue
                    }
                    encoded += data; durations += d
                    total += data.size
                    if (total > ANIMATED_MAX_BYTES) { tooBig = true; break }
                }
                if (tooBig) continue
                // واتساب يتطلب أكثر من إطار في الملصق المتحرك
                if (encoded.size == 1) {
                    val half = maxOf(MIN_FRAME_MS, durations[0] / 2)
                    encoded += encoded[0]; durations[0] = half; durations += half
                }
                val frames = encoded.indices.map { AnimatedWebpMuxer.Frame(encoded[it], durations[it]) }
                val webp = AnimatedWebpMuxer.mux(frames, STICKER_SIZE, STICKER_SIZE)
                if (webp.size <= ANIMATED_MAX_BYTES) return ConvertedSticker(webp, animated = true, tray = tray)
            }
            tray.recycle()
            throw IOException("تعذّر ضغط الملصق المتحرك إلى أقل من 500KB")
        } finally {
            canvas.recycle()
        }
    }

    // ---------------- مصادر الإطارات ----------------

    private interface FrameSource : Closeable {
        val durationMs: Int
        /** يرسم الإطار عند الزمن المحدد داخل لوحة 512×512 شفافة. */
        fun render(timeMs: Int, out: Bitmap)
    }

    /** TGS = ملف Lottie JSON مضغوط بـ gzip. */
    private class LottieFrameSource(bytes: ByteArray) : FrameSource {
        private val composition: LottieComposition
        private val drawable = LottieDrawable()

        init {
            val stream: InputStream = if (bytes.size > 2 && bytes[0] == 0x1f.toByte() && bytes[1] == 0x8b.toByte()) {
                GZIPInputStream(ByteArrayInputStream(bytes))
            } else ByteArrayInputStream(bytes)
            val result = LottieCompositionFactory.fromJsonInputStreamSync(stream, null)
            composition = result.value ?: throw IOException("ملف TGS غير صالح", result.exception)
            drawable.setComposition(composition)
            val b = composition.bounds
            val scale = min(STICKER_SIZE.toFloat() / b.width(), STICKER_SIZE.toFloat() / b.height())
            val w = (b.width() * scale).toInt()
            val h = (b.height() * scale).toInt()
            val left = (STICKER_SIZE - w) / 2
            val top = (STICKER_SIZE - h) / 2
            drawable.setBounds(left, top, left + w, top + h)
        }

        override val durationMs: Int = composition.duration.toInt()

        override fun render(timeMs: Int, out: Bitmap) {
            out.eraseColor(Color.TRANSPARENT)
            drawable.progress = (timeMs / composition.duration).coerceIn(0f, 0.9999f)
            drawable.draw(Canvas(out))
        }

        override fun close() = drawable.clearComposition()
    }

    /**
     * WebM (VP9). ملاحظة: مفكّكات الفيديو في أندرويد لا تدعم قناة الشفافية في VP9،
     * لذا قد تظهر خلفية ملصقات الفيديو سوداء.
     */
    private class VideoFrameSource(file: File) : FrameSource {
        private val retriever = MediaMetadataRetriever().apply { setDataSource(file.absolutePath) }
        override val durationMs: Int =
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toIntOrNull() ?: 3000

        override fun render(timeMs: Int, out: Bitmap) {
            val us = timeMs * 1000L
            val frame = retriever.getFrameAtTime(us, MediaMetadataRetriever.OPTION_CLOSEST)
                ?: retriever.getFrameAtTime(us, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: return // نُبقي الإطار السابق
            drawFitted(frame, out)
            frame.recycle()
        }

        override fun close() = retriever.release()
    }

    companion object {
        private val ATTEMPTS = listOf(
            20 to 80, 20 to 65, 15 to 60, 15 to 45, 12 to 40, 10 to 30, 10 to 20, 8 to 10,
        )

        private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

        fun newCanvasBitmap(): Bitmap =
            Bitmap.createBitmap(STICKER_SIZE, STICKER_SIZE, Bitmap.Config.ARGB_8888)

        /** يرسم الصورة في المنتصف بأكبر مقاس ممكن مع الحفاظ على النسبة وخلفية شفافة. */
        fun drawFitted(src: Bitmap, out: Bitmap) {
            out.eraseColor(Color.TRANSPARENT)
            val scale = min(out.width.toFloat() / src.width, out.height.toFloat() / src.height)
            val w = src.width * scale
            val h = src.height * scale
            val left = (out.width - w) / 2f
            val top = (out.height - h) / 2f
            Canvas(out).drawBitmap(src, null, RectF(left, top, left + w, top + h), paint)
        }

        fun compress(bmp: Bitmap, format: Bitmap.CompressFormat, quality: Int): ByteArray =
            ByteArrayOutputStream().also { bmp.compress(format, quality, it) }.toByteArray()

        @Suppress("DEPRECATION")
        fun encodeLossy(bmp: Bitmap, quality: Int): ByteArray =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                compress(bmp, Bitmap.CompressFormat.WEBP_LOSSY, quality)
            } else {
                // قبل API 30: WEBP بجودة < 100 يعني ضغطاً مع فقد
                compress(bmp, Bitmap.CompressFormat.WEBP, quality.coerceAtMost(99))
            }

        /** أيقونة الحزمة: PNG بمقاس 96×96 وأقل من 50KB. */
        fun encodeTray(tray: Bitmap): ByteArray {
            val icon = if (tray.width == TRAY_SIZE && tray.height == TRAY_SIZE) tray
            else Bitmap.createScaledBitmap(tray, TRAY_SIZE, TRAY_SIZE, true)
            // أقصى حجم خام لصورة 96×96 RGBA هو ~37KB، لذا PNG دائماً أقل من 50KB
            val png = compress(icon, Bitmap.CompressFormat.PNG, 100)
            check(png.size <= TRAY_MAX_BYTES) { "tray too large" }
            return png
        }
    }
}
