package com.murshedalsalehi.arabic_pdf_editor

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Offline text recognition with Tesseract (LSTM "fast" models for Arabic and
 * English, bundled with the app). Everything runs on the device: no network.
 *
 * recognize(path, dataPath, lang, psm) -> {text, confidence}
 * dataPath is the folder that contains "tessdata/<lang>.traineddata".
 */
class OcrEngine : MethodChannel.MethodCallHandler {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    @Volatile private var current: TessBaseAPI? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)
            "cancel" -> {
                current?.stop()
                result.success(null)
            }
            "recognize" -> {
                val args = call.arguments as Map<*, *>
                executor.execute {
                    try {
                        val out = recognize(
                            args["path"] as String,
                            args["dataPath"] as String,
                            args["lang"] as String,
                            (args["psm"] as Number?)?.toInt() ?: TessBaseAPI.PageSegMode.PSM_AUTO,
                        )
                        mainHandler.post { result.success(out) }
                    } catch (t: Throwable) {
                        mainHandler.post { result.error("ocr_failed", t.message, t.stackTraceToString()) }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun recognize(path: String, dataPath: String, lang: String, psm: Int): Map<String, Any> {
        val bitmap = decode(path) ?: throw IllegalArgumentException("Cannot read image")
        val api = TessBaseAPI()
        try {
            if (!api.init(dataPath, lang, TessBaseAPI.OEM_LSTM_ONLY)) {
                throw IllegalStateException("Tesseract init failed for $lang")
            }
            api.pageSegMode = psm
            // Keep inter-word spaces so Arabic words are not glued together.
            api.setVariable("preserve_interword_spaces", "1")
            api.setImage(bitmap)
            current = api
            val text = api.getUTF8Text() ?: ""
            val confidence = api.meanConfidence()
            return mapOf("text" to text, "confidence" to confidence)
        } finally {
            current = null
            api.recycle()
            bitmap.recycle()
        }
    }

    /** Decodes the image, downscaling very large photos (Tesseract is slow above ~4000 px). */
    private fun decode(path: String): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(File(path).absolutePath, bounds)
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 4200) sample *= 2
        val opts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        return BitmapFactory.decodeFile(path, opts)
    }
}
