package com.murshedalsalehi.arabic_pdf_editor

import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.text.Layout
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.ceil
import kotlin.math.max

/**
 * Native Arabic text engine.
 *
 * Text is laid out with Android's own text stack (Minikin + HarfBuzz for
 * OpenType shaping, ICU for the Unicode BiDi algorithm, automatic system font
 * fallback for missing glyphs) and drawn into an [android.graphics.pdf.PdfDocument],
 * whose Skia PDF backend writes vector glyphs and embeds a subset of the font.
 * The resulting single-page PDF is stamped onto the target page on the Dart side.
 */
class ArabicTextEngine : MethodChannel.MethodCallHandler {
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val typefaces = HashMap<String, Typeface>()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(true)
            "renderTextPdf" -> {
                val args = call.arguments as Map<*, *>
                executor.execute {
                    try {
                        val out = renderTextPdf(args)
                        mainHandler.post { result.success(out) }
                    } catch (t: Throwable) {
                        mainHandler.post { result.error("render_failed", t.message, t.stackTraceToString()) }
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun typeface(path: String?, bold: Boolean): Typeface {
        val base = if (path.isNullOrEmpty() || !File(path).exists()) {
            Typeface.DEFAULT
        } else {
            typefaces.getOrPut(path) { Typeface.createFromFile(path) }
        }
        return if (bold) Typeface.create(base, Typeface.BOLD) else base
    }

    private fun renderTextPdf(args: Map<*, *>): Map<String, Any> {
        val text = (args["text"] as? String).orEmpty()
        val fontSize = (args["fontSize"] as Number).toFloat()
        val color = (args["color"] as Number).toLong().toInt()
        val align = args["align"] as? String ?: "start"
        val direction = args["direction"] as? String ?: "auto"
        val bold = args["bold"] as? Boolean ?: false
        val lineHeight = (args["lineHeight"] as? Number)?.toFloat() ?: 1f
        val requestedWidth = (args["width"] as? Number)?.toFloat()

        // Lay out at 4x and scale the canvas down: gives sub-point precision
        // because StaticLayout widths are integers.
        val k = 4f
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            textSize = fontSize * k
            this.color = color
            typeface = typeface(args["fontPath"] as? String, bold)
        }
        val heuristic = when (direction) {
            "rtl" -> TextDirectionHeuristics.RTL
            "ltr" -> TextDirectionHeuristics.LTR
            else -> TextDirectionHeuristics.FIRSTSTRONG_RTL
        }
        val alignment = when (align) {
            "center" -> Layout.Alignment.ALIGN_CENTER
            "end" -> Layout.Alignment.ALIGN_OPPOSITE
            else -> Layout.Alignment.ALIGN_NORMAL
        }
        val layoutWidth = if (requestedWidth != null && requestedWidth > 0) {
            ceil(requestedWidth * k).toInt()
        } else {
            var w = 1f
            for (line in text.split('\n')) w = max(w, Layout.getDesiredWidth(line, paint))
            ceil(w).toInt() + 2
        }
        val builder = StaticLayout.Builder.obtain(text, 0, text.length, paint, layoutWidth)
            .setAlignment(alignment)
            .setTextDirection(heuristic)
            .setLineSpacing(0f, lineHeight)
            .setIncludePad(false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) builder.setUseLineSpacingFromFallbacks(true)
        val layout = builder.build()

        val widthPt = max(1, ceil(layoutWidth / k).toInt())
        val heightPt = max(1, ceil(layout.height / k).toInt())
        val doc = PdfDocument()
        try {
            val page = doc.startPage(PdfDocument.PageInfo.Builder(widthPt, heightPt, 1).create())
            val canvas = page.canvas
            canvas.scale(1f / k, 1f / k)
            layout.draw(canvas)
            doc.finishPage(page)
            val bos = ByteArrayOutputStream()
            doc.writeTo(bos)
            return mapOf(
                "pdf" to bos.toByteArray(),
                "width" to widthPt.toDouble(),
                "height" to heightPt.toDouble(),
            )
        } finally {
            doc.close()
        }
    }
}
