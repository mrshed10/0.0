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
            "renderTextPdf", "renderTextPdfBatch" -> {
                val args = call.arguments as Map<*, *>
                val batch = call.method == "renderTextPdfBatch"
                executor.execute {
                    try {
                        val out = if (batch) {
                            renderBatch((args["items"] as List<*>).map { it as Map<*, *> })
                        } else {
                            renderBatch(listOf(args)).let { r ->
                                val size = (r["sizes"] as List<*>)[0] as List<*>
                                mapOf(
                                    "pdf" to r["pdf"]!!, "width" to size[0]!!, "height" to size[1]!!,
                                    "lines" to (r["lines"] as List<*>)[0]!!, "pad" to (r["pads"] as List<*>)[0]!!,
                                )
                            }
                        }
                        mainHandler.post { result.success(out) }
                    } catch (t: Throwable) {
                        mainHandler.post { result.error("render_failed", t.message, t.stackTraceToString()) }
                    }
                }
            }
            "renderDocument" -> {
                val args = call.arguments as Map<*, *>
                executor.execute {
                    try {
                        val out = DocumentRenderer { path, bold -> typeface(path, bold) }.render(args)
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

    /**
     * [pad] is a margin around the layout box, in points. Glyph parts can
     * reach past the font's declared ascent and descent (Tajawal's hamza and
     * tanween go well above it), and the page would clip them.
     */
    private class Block(val layout: StaticLayout, val widthPt: Int, val heightPt: Int, val pad: Int)

    private val k = 4f // lay out at 4x for sub-point precision (StaticLayout widths are ints)

    private fun layout(args: Map<*, *>): Block {
        val text = (args["text"] as? String).orEmpty()
        val fontSize = (args["fontSize"] as Number).toFloat()
        val color = (args["color"] as Number).toLong().toInt()
        val align = args["align"] as? String ?: "start"
        val direction = args["direction"] as? String ?: "auto"
        val bold = args["bold"] as? Boolean ?: false
        val lineHeight = (args["lineHeight"] as? Number)?.toFloat() ?: 1f
        val letterSpacing = (args["letterSpacing"] as? Number)?.toFloat() ?: 0f
        val requestedWidth = (args["width"] as? Number)?.toFloat()

        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            textSize = fontSize * k
            this.color = color
            typeface = typeface(args["fontPath"] as? String, bold)
            // Em units, like Flutter's letterSpacing / fontSize.
            if (letterSpacing != 0f) this.letterSpacing = letterSpacing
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
        val pad = ceil(fontSize * 0.6f).toInt() + 2
        return Block(layout, max(1, ceil(layoutWidth / k).toInt()), max(1, ceil(layout.height / k).toInt()), pad)
    }

    /**
     * Renders every block as one page of a single PDF. Skia shares the font
     * objects between pages, so the stamped document embeds each font once.
     */
    private fun renderBatch(items: List<Map<*, *>>): Map<String, Any> {
        val doc = PdfDocument()
        try {
            val sizes = ArrayList<List<Double>>()
            val pads = ArrayList<Double>()
            val lines = ArrayList<List<Map<String, Any>>>()
            items.forEachIndexed { i, args ->
                val block = layout(args)
                val p = block.pad
                val page = doc.startPage(
                    PdfDocument.PageInfo.Builder(block.widthPt + 2 * p, block.heightPt + 2 * p, i + 1).create(),
                )
                page.canvas.translate(p.toFloat(), p.toFloat())
                page.canvas.scale(1f / k, 1f / k)
                block.layout.draw(page.canvas)
                doc.finishPage(page)
                sizes.add(listOf(block.widthPt.toDouble(), block.heightPt.toDouble()))
                pads.add(p.toDouble())
                // Line boxes for the searchable text layer (block coordinates, points).
                val blockLines = ArrayList<Map<String, Any>>()
                if (block.layout.lineCount > 0) TextLines.add(blockLines, block.layout, 0, block.layout.lineCount - 1, 0f, 0f, k)
                lines.add(blockLines)
            }
            val bos = ByteArrayOutputStream()
            doc.writeTo(bos)
            return mapOf("pdf" to bos.toByteArray(), "sizes" to sizes, "pads" to pads, "lines" to lines)
        } finally {
            doc.close()
        }
    }
}
