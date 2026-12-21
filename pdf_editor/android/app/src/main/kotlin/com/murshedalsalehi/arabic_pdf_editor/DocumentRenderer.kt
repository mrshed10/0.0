package com.murshedalsalehi.arabic_pdf_editor

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.os.Build
import android.text.Layout
import android.text.SpannableStringBuilder
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextDirectionHeuristics
import android.text.TextPaint
import android.text.style.BackgroundColorSpan
import android.text.style.ForegroundColorSpan
import android.text.style.MetricAffectingSpan
import android.text.style.StrikethroughSpan
import android.text.style.UnderlineSpan
import java.io.File
import java.io.FileOutputStream
import kotlin.math.ceil
import kotlin.math.roundToInt
import kotlin.math.max

/**
 * Lays out a rich-text document on A4 pages with Android's text stack
 * (HarfBuzz shaping, ICU BiDi, font fallback) and writes it as a vector PDF.
 *
 * Images are not drawn here: their boxes are reserved and returned so the
 * Dart side can place them as JPEG streams (much smaller than Skia's
 * lossless bitmaps).
 */
class DocumentRenderer(private val typeface: (String?, Boolean) -> Typeface) {

    /** Sets typeface, size, fake bold and slant for a range of text. */
    private class FontSpan(
        private val tf: Typeface,
        private val sizePx: Float,
        private val fakeBold: Boolean,
        private val italic: Boolean,
    ) : MetricAffectingSpan() {
        override fun updateMeasureState(p: TextPaint) = apply(p)
        override fun updateDrawState(p: TextPaint) = apply(p)
        private fun apply(p: TextPaint) {
            p.typeface = tf
            p.textSize = sizePx
            p.isFakeBoldText = fakeBold
            if (italic) p.textSkewX = -0.22f
        }
    }

    private val k = 4f // layout scale (StaticLayout widths are integers)

    private lateinit var doc: PdfDocument
    private var page: PdfDocument.Page? = null
    private var pageNo = 0
    private var pageW = 595.28f
    private var pageH = 841.89f
    private var top = 0f
    private var bottom = 0f
    private var side = 0f
    private var y = 0f
    private val images = ArrayList<Map<String, Any>>()
    // Line boxes per page for the searchable text layer (see TextLines).
    private val lines = ArrayList<List<Map<String, Any>>>()
    private var pageLines = ArrayList<Map<String, Any>>()

    // A picture with text wrapped beside it: text blocks are narrowed until
    // y passes floatBottom (on the same page).
    private var floatBottom = 0f
    private var floatWidth = 0f
    private var floatOnLeft = false
    private val floating get() = floatWidth > 0f && y < floatBottom

    private fun clearFloat() {
        if (floatWidth > 0f && y < floatBottom) y = floatBottom
        floatWidth = 0f
    }
    private var numbers: Map<*, *>? = null

    private val canvas: Canvas get() = page!!.canvas

    private fun finishPage() {
        val p = page ?: return
        numbers?.let { drawPageNumber(it) }
        doc.finishPage(p)
        page = null
        lines.add(pageLines)
        pageLines = ArrayList()
    }

    /** Footer page number, drawn with the document's font so it is embedded once. */
    private fun drawPageNumber(o: Map<*, *>) {
        var label = pageNo.toString()
        if (o["arabicDigits"] == true) label = label.map { if (it in '0'..'9') '\u0660' + (it - '0') else it }.joinToString("")
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = (o["size"] as Number).toFloat() * k
            typeface = typeface(o["fontPath"] as? String, false)
            color = (o["color"] as Number).toLong().toInt()
        }
        val w = paint.measureText(label) / k
        val margin = (o["margin"] as Number).toFloat()
        val x = when (o["position"] as? String) {
            "left" -> side
            "right" -> pageW - side - w
            else -> (pageW - w) / 2
        }
        val baseline = pageH - margin
        val size = (o["size"] as Number).toFloat()
        pageLines.add(TextLines.line(label, x, baseline - size, w, size * 1.3f, false))
        canvas.save()
        canvas.translate(x, baseline)
        canvas.scale(1 / k, 1 / k)
        canvas.drawText(label, 0f, 0f, paint)
        canvas.restore()
    }

    private fun newPage() {
        floatWidth = 0f
        finishPage()
        pageNo++
        page = doc.startPage(
            // Whole points only: A4 595.28 × 841.89 → the standard 595 × 842.
            PdfDocument.PageInfo.Builder(pageW.roundToInt(), pageH.roundToInt(), pageNo).create(),
        )
        y = top
    }

    private fun ensurePage() {
        if (page == null) newPage()
    }

    private val atPageTop get() = y <= top + 0.01f

    fun render(args: Map<*, *>): Map<String, Any> {
        pageW = (args["pageWidth"] as Number).toFloat()
        pageH = (args["pageHeight"] as Number).toFloat()
        top = (args["marginTop"] as Number).toFloat()
        bottom = pageH - (args["marginBottom"] as Number).toFloat()
        side = (args["marginSide"] as Number).toFloat()
        val lineHeight = (args["lineHeight"] as Number).toFloat()
        val outPath = args["outPath"] as String
        val blocks = (args["blocks"] as List<*>).map { it as Map<*, *> }

        doc = PdfDocument()
        page = null
        pageNo = 0
        images.clear()
        lines.clear()
        pageLines = ArrayList()
        numbers = args["pageNumbers"] as? Map<*, *>
        try {
            newPage()
            blocks.forEachIndexed { index, b ->
                val type = b["type"] as String
                if (type != "text") clearFloat()
                when (type) {
                    "pageBreak" -> if (!atPageTop) newPage()
                    "divider" -> divider(b)
                    "image" -> image(b, index)
                    else -> textBlock(b, lineHeight)
                }
            }
            finishPage()
            FileOutputStream(File(outPath)).use { doc.writeTo(it) }
            return mapOf("pages" to pageNo, "images" to images.toList(), "lines" to lines.toList())
        } finally {
            doc.close()
        }
    }

    private fun spaceBefore(b: Map<*, *>) {
        val s = (b["spaceBefore"] as? Number)?.toFloat() ?: 0f
        if (!atPageTop) y += s
    }

    private fun spaceAfter(b: Map<*, *>) {
        y += (b["spaceAfter"] as? Number)?.toFloat() ?: 0f
    }

    private fun divider(b: Map<*, *>) {
        spaceBefore(b)
        if (y + 12 > bottom) newPage()
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = (b["color"] as? Number)?.toLong()?.toInt() ?: 0xFFB0BEC5.toInt()
            strokeWidth = 0.8f
        }
        canvas.drawLine(side, y + 6, pageW - side, y + 6, paint)
        y += 12
        spaceAfter(b)
    }

    private fun image(b: Map<*, *>, index: Int) {
        spaceBefore(b)
        var w = (b["width"] as Number).toFloat()
        var h = (b["height"] as Number).toFloat()
        val contentH = bottom - top
        if (h > contentH) {
            w *= contentH / h
            h = contentH
        }
        if (y + h > bottom && !atPageTop) newPage()
        val contentW = pageW - 2 * side
        val rtl = b["dir"] == "rtl"
        val wrap = b["wrap"] as? String
        if (wrap == "textRight" || wrap == "textLeft") {
            // Picture on one side; the next text blocks flow beside it.
            floatOnLeft = wrap == "textRight"
            val fx = if (floatOnLeft) side else pageW - side - w
            images.add(
                mapOf(
                    "block" to index,
                    "page" to pageNo,
                    "x" to fx.toDouble(),
                    "y" to y.toDouble(),
                    "w" to w.toDouble(),
                    "h" to h.toDouble(),
                ),
            )
            floatWidth = w + 10f
            floatBottom = y + h + ((b["spaceAfter"] as? Number)?.toFloat() ?: 0f)
            return
        }
        val x = when (b["align"] as? String ?: "center") {
            "start", "justify" -> if (rtl) pageW - side - w else side
            "end" -> if (rtl) side else pageW - side - w
            else -> side + (contentW - w) / 2
        }
        images.add(
            mapOf(
                "block" to index,
                "page" to pageNo,
                "x" to x.toDouble(),
                "y" to y.toDouble(),
                "w" to w.toDouble(),
                "h" to h.toDouble(),
            ),
        )
        y += h
        spaceAfter(b)
    }

    private fun buildText(runs: List<Map<*, *>>, fallback: Map<*, *>): SpannableStringBuilder {
        val sb = SpannableStringBuilder()
        val list = if (runs.all { ((it["text"] as? String) ?: "").isEmpty() }) listOf(fallback + ("text" to " ")) else runs
        for (r in list) {
            val text = (r["text"] as? String).orEmpty()
            if (text.isEmpty()) continue
            val start = sb.length
            sb.append(text)
            val end = sb.length
            val flags = Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
            val tf = typeface(r["fontPath"] as? String, false)
            sb.setSpan(
                FontSpan(
                    tf,
                    (r["size"] as Number).toFloat() * k,
                    r["fakeBold"] == true,
                    r["italic"] == true,
                ),
                start,
                end,
                flags,
            )
            sb.setSpan(ForegroundColorSpan((r["color"] as Number).toLong().toInt()), start, end, flags)
            if (r["underline"] == true) sb.setSpan(UnderlineSpan(), start, end, flags)
            if (r["strike"] == true) sb.setSpan(StrikethroughSpan(), start, end, flags)
            (r["highlight"] as? Number)?.let {
                sb.setSpan(BackgroundColorSpan(it.toLong().toInt()), start, end, flags)
            }
        }
        return sb
    }

    private fun layout(text: CharSequence, base: TextPaint, widthPx: Int, align: String, rtl: Boolean, lineHeight: Float): StaticLayout {
        val alignment = when (align) {
            "center" -> Layout.Alignment.ALIGN_CENTER
            "end" -> Layout.Alignment.ALIGN_OPPOSITE
            else -> Layout.Alignment.ALIGN_NORMAL
        }
        val builder = StaticLayout.Builder.obtain(text, 0, text.length, base, max(1, widthPx))
            .setAlignment(alignment)
            .setTextDirection(if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR)
            .setLineSpacing(0f, lineHeight)
            .setIncludePad(false)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) builder.setUseLineSpacingFromFallbacks(true)
        if (align == "justify" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            builder.setJustificationMode(Layout.JUSTIFICATION_MODE_INTER_WORD)
        }
        return builder.build()
    }

    private fun textBlock(b: Map<*, *>, lineHeight: Float) {
        val runs = (b["runs"] as List<*>).map { it as Map<*, *> }
        val base = b["base"] as Map<*, *>
        val rtl = b["dir"] == "rtl"
        val indent = (b["indent"] as? Number)?.toFloat() ?: 0f
        spaceBefore(b)
        if (floatWidth > 0f && y >= floatBottom) floatWidth = 0f
        val narrow = if (floating) floatWidth else 0f
        val shift = if (floating && floatOnLeft) floatWidth else 0f
        val widthPt = pageW - 2 * side - indent - narrow
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            textSize = (base["size"] as Number).toFloat() * k
            typeface = typeface(base["fontPath"] as? String, false)
            color = (base["color"] as Number).toLong().toInt()
        }
        val text = buildText(runs, base)
        val layout = layout(text, paint, (widthPt * k).toInt(), b["align"] as? String ?: "start", rtl, lineHeight)
        // Text box x (left edge): the indent is on the start side.
        val x = (if (rtl) side else side + indent) + shift

        val firstLineH = (layout.getLineBottom(0) - layout.getLineTop(0)) / k
        // Keep headings with the next lines; never start a block with too little room.
        val needed = if (b["keepWithNext"] == true) firstLineH + 40f else firstLineH
        if (y + needed > bottom && !atPageTop) newPage()

        val prefix = b["prefix"] as? String
        val quote = b["quote"] == true
        var segStart = 0
        var line = 0
        val n = layout.lineCount
        while (line < n) {
            val segTopPx = layout.getLineTop(segStart)
            val lineBottomPx = layout.getLineBottom(line)
            val h = (lineBottomPx - segTopPx) / k
            if (y + h > bottom && line > segStart) {
                drawSegment(layout, x, segStart, line - 1, prefix, quote, rtl, indent, paint, lineHeight)
                newPage()
                segStart = line
                continue
            }
            if (y + h > bottom && !atPageTop) {
                newPage()
                continue
            }
            line++
        }
        drawSegment(layout, x, segStart, n - 1, prefix, quote, rtl, indent, paint, lineHeight)
        spaceAfter(b)
    }

    /** Draws lines [first]..[last] of [layout] at the current y, then advances y. */
    private fun drawSegment(
        layout: StaticLayout,
        x: Float,
        first: Int,
        last: Int,
        prefix: String?,
        quote: Boolean,
        rtl: Boolean,
        indent: Float,
        paint: TextPaint,
        lineHeight: Float,
    ) {
        val topPx = layout.getLineTop(first).toFloat()
        val bottomPx = layout.getLineBottom(last).toFloat()
        val lineH = (layout.getLineBottom(first) - layout.getLineTop(first)).toFloat()
        // Let marks and descenders overflow unless that would show a line that
        // belongs to the previous or next page.
        val clipTop = if (first == 0) topPx - lineH else topPx
        val clipBottom = if (last == layout.lineCount - 1) bottomPx + lineH else bottomPx
        val c = canvas
        c.save()
        c.translate(x, y)
        c.scale(1 / k, 1 / k)
        c.translate(0f, -topPx)
        c.clipRect(-200f, clipTop, layout.width + 200f, clipBottom)
        layout.draw(c)
        c.restore()
        TextLines.add(pageLines, layout, first, last, x, y, k, topPx)

        if (quote) {
            val bar = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFFB0BEC5.toInt() }
            val bx = if (rtl) x + layout.width / k + indent - 3f else x - indent
            c.drawRect(bx, y, bx + 3f, y + (bottomPx - topPx) / k, bar)
        }
        if (prefix != null && first == 0) {
            val p = TextPaint(paint)
            val pl = layout(prefix, p, ceil(indent * k).toInt(), "end", rtl, lineHeight)
            // Align the prefix baseline with the first line's baseline.
            val dy = (layout.getLineBaseline(0) - pl.getLineBaseline(0)) / k
            val px = if (rtl) x + layout.width / k else x - indent
            c.save()
            c.translate(px, y + dy)
            c.scale(1 / k, 1 / k)
            // Leave a small gap between the marker and the text.
            c.translate(if (rtl) indent * 0.25f * k else -indent * 0.25f * k, 0f)
            pl.draw(c)
            c.restore()
            TextLines.add(pageLines, pl, 0, pl.lineCount - 1, px + (if (rtl) indent * 0.25f else -indent * 0.25f), y + dy, k)
        }
        y += (bottomPx - topPx) / k
    }
}
