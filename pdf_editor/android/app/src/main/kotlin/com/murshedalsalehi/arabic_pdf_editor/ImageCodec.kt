package com.murshedalsalehi.arabic_pdf_editor

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.media.ExifInterface
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Fast on-device image encoding for the image compressor (JPEG, PNG and
 * WebP via android.graphics). No network.
 *
 * encode(bytes, format: jpg|png|webp, quality 1..100, maxSide) ->
 *   {bytes, width, height}
 */
class ImageCodec : MethodChannel.MethodCallHandler {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    // The last decoded source, so a size search decodes the photo once.
    private var cacheKey = 0
    private var cacheLen = -1
    private var cached: Bitmap? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)
            "release" -> {
                executor.execute { cached?.recycle(); cached = null; cacheLen = -1 }
                result.success(null)
            }
            "encode" -> {
                val args = call.arguments as Map<*, *>
                executor.execute {
                    try {
                        val out = encode(
                            args["bytes"] as ByteArray,
                            args["format"] as String,
                            (args["quality"] as Number).toInt(),
                            (args["maxSide"] as Number).toInt(),
                        )
                        mainHandler.post { result.success(out) }
                    } catch (e: Throwable) {
                        mainHandler.post { result.error("encode", e.message, null) }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun source(bytes: ByteArray): Bitmap {
        val key = bytes.contentHashCode()
        cached?.let { if (key == cacheKey && bytes.size == cacheLen) return it }
        cached?.recycle()
        cached = null
        var bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            ?: throw IllegalArgumentException("not an image")
        val orientation = try {
            ExifInterface(ByteArrayInputStream(bytes))
                .getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } catch (_: Throwable) {
            ExifInterface.ORIENTATION_NORMAL
        }
        val m = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> m.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> m.postRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> m.postScale(1f, -1f)
        }
        if (!m.isIdentity) {
            val r = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, m, true)
            if (r != bmp) bmp.recycle()
            bmp = r
        }
        cached = bmp
        cacheKey = key
        cacheLen = bytes.size
        return bmp
    }

    private fun encode(bytes: ByteArray, format: String, quality: Int, maxSide: Int): Map<String, Any> {
        val src = source(bytes)
        val longest = max(src.width, src.height)
        val scale = if (maxSide in 1 until longest) maxSide.toFloat() / longest else 1f
        val w = max(1, (src.width * scale).roundToInt())
        val h = max(1, (src.height * scale).roundToInt())
        var bmp = if (scale < 1f) Bitmap.createScaledBitmap(src, w, h, true) else src
        if (format == "jpg" && bmp.hasAlpha()) {
            // JPEG has no transparency: put it on white instead of black.
            val flat = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            Canvas(flat).apply {
                drawColor(Color.WHITE)
                drawBitmap(bmp, 0f, 0f, Paint(Paint.FILTER_BITMAP_FLAG))
            }
            if (bmp != src) bmp.recycle()
            bmp = flat
        }
        val fmt = when (format) {
            "png" -> Bitmap.CompressFormat.PNG
            "webp" -> if (Build.VERSION.SDK_INT >= 30) {
                if (quality >= 100) Bitmap.CompressFormat.WEBP_LOSSLESS else Bitmap.CompressFormat.WEBP_LOSSY
            } else {
                @Suppress("DEPRECATION") Bitmap.CompressFormat.WEBP
            }
            else -> Bitmap.CompressFormat.JPEG
        }
        val out = ByteArrayOutputStream()
        bmp.compress(fmt, quality.coerceIn(1, 100), out)
        if (bmp != src) bmp.recycle()
        return mapOf("bytes" to out.toByteArray(), "width" to w, "height" to h)
    }
}
