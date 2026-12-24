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
    // Page decorations (see PageDecor in Dart).
    private var background: Int? = null
    private var border: Map<*, *>? = null
    private var watermark: Map<*, *>? = null
    private var slots: List<Map<*, *>> = emptyList()
    private var decor: Map<*, *>? = null
    private var marginTopPt = 0f
    private var marginBottomPt = 0f
    private var totalPages = 0

    // Measuring only (page count): nothing is drawn or written.
    private var dry = false
    private var open = false
    private val blank by lazy { Canvas() }

    private val canvas: Canvas get() = if (dry) blank else page!!.canvas

    private fun finishPage() {
        if (!open) return
        if (!dry) {
            drawSlots()
            doc.finishPage(page!!)
        }
        page = null
        open = false
        lines.add(pageLines)
        pageLines = ArrayList()
    }

    /** Arabic-Indic digits on right-to-left lines when the document asks for them. */
    private fun digits(n: Int, rtl: Boolean): String {
        val s = n.toString()
        return if (rtl && decor?.get("arabicDigits") == true) s.map { '\u0660' + (it - '0') }.joinToString("") else s
    }

    /** Header, footer and page number lines in the top and bottom margins. */
    private fun drawSlots() {
        val d = decor ?: return
        if (slots.isEmpty() || (pageNo == 1 && d["skipFirst"] == true)) return
        val size = (d["size"] as Number).toFloat()
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
            textSize = size * k
            typeface = typeface(d["fontPath"] as? String, false)
            color = (d["color"] as Number).toLong().toInt()
        }
        val widthPt = pageW - 2 * side
        for (slot in slots) {
            val rtl = slot["rtl"] == true
            val text = (slot["text"] as String).replace("{pages}", digits(totalPages, rtl)).replace("{page}", digits(pageNo, rtl))
            val align = when (slot["side"] as? String) {
                "left" -> if (rtl) "end" else "start"
                "right" -> if (rtl) "start" else "end"
                else -> "center"
            }
            val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, max(1, (widthPt * k).toInt()))
                .setAlignment(
                    when (align) {
                        "center" -> Layout.Alignment.ALIGN_CENTER
                        "end" -> Layout.Alignment.ALIGN_OPPOSITE
                        else -> Layout.Alignment.ALIGN_NORMAL
                    },
                )
                .setTextDirection(if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR)
                .setIncludePad(false)
                .setMaxLines(1)
                .setEllipsize(android.text.TextUtils.TruncateAt.END)
                .build()
            val h = layout.height / k
            val center = if (slot["top"] == true) {
                (d["topCenter"] as? Number)?.toFloat() ?: (marginTopPt / 2)
            } else {
                (d["bottomCenter"] as? Number)?.toFloat() ?: (pageH - marginBottomPt / 2)
            }
            val ly = center - h / 2
            val c = canvas
            c.save()
            c.translate(side, ly)
            c.scale(1 / k, 1 / k)
            layout.draw(c)
            c.restore()
            TextLines.add(pageLines, layout, 0, layout.lineCount - 1, side, ly, k)
        }
    }

    /** Paper color, watermark and border, under the content. */
    private fun drawBackground() {
        val c = canvas
        background?.let { c.drawColor(it) }
        watermark?.let { drawWatermark(c, it) }
        border?.let { drawBorder(c, it) }
    }

    private fun drawWatermark(c: Canvas, w: Map<*, *>) {
        val text = (w["text"] as? String)?.trim().orEmpty()
        if (text.isEmpty()) return
        val angle = (w["angle"] as Number).toFloat()
        var size = (w["size"] as Number).toFloat()
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = typeface(w["fontPath"] as? String, false)
            color = (w["color"] as Number).toLong().toInt()
            textSize = size * k
        }
        // Fit the line inside the page along the chosen angle.
        val rad = Math.toRadians(angle.toDouble())
        val cos = kotlin.math.abs(kotlin.math.cos(rad)).toFloat()
        val sin = kotlin.math.abs(kotlin.math.sin(rad)).toFloat()
        val room = 0.85f * minOf(if (cos > 0.01f) pageW / cos else Float.MAX_VALUE, if (sin > 0.01f) pageH / sin else Float.MAX_VALUE)
        val natural = paint.measureText(text) / k
        if (natural > room) {
            size *= room / natural
            paint.textSize = size * k
        }
        val widthPx = ceil(paint.measureText(text)).toInt() + 2
        val rtl = w["rtl"] == true
        val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, max(1, widthPx))
            .setAlignment(Layout.Alignment.ALIGN_CENTER)
            .setTextDirection(if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR)
            .setIncludePad(false)
            .build()
        c.save()
        c.translate(pageW / 2, pageH / 2)
        c.rotate(angle)
        c.scale(1 / k, 1 / k)
        c.translate(-layout.width / 2f, -layout.height / 2f)
        layout.draw(c)
        c.restore()
    }

    private fun drawBorder(c: Canvas, b: Map<*, *>) {
        val width = (b["width"] as Number).toFloat()
        val inset = (b["inset"] as Number).toFloat()
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = width
            color = (b["color"] as Number).toLong().toInt()
        }
        when (b["style"] as? String) {
            "dashed" -> paint.pathEffect = android.graphics.DashPathEffect(floatArrayOf(width * 4, width * 3), 0f)
            "double" -> {
                val gap = width * 2.5f
                c.drawRect(inset + gap, inset + gap, pageW - inset - gap, pageH - inset - gap, paint)
            }
        }
        c.drawRect(inset, inset, pageW - inset, pageH - inset, paint)
    }

    private fun newPage() {
        floatWidth = 0f
        finishPage()
        pageNo++
        if (!dry) {
            page = doc.startPage(
                // Whole points only: A4 595.28 × 841.89 → the standard 595 × 842.
                PdfDocument.PageInfo.Builder(pageW.roundToInt(), pageH.roundToInt(), pageNo).create(),
            )
        }
        open = true
        if (!dry) drawBackground()
        y = top
    }

    private val atPageTop get() = y <= top + 0.01f

    /**
     * Lays the document out and writes the PDF to `outPath`; with `measure`
     * only counts the pages. A `{pages}` field in a header or footer takes
     * a measuring pass first.
     */
    fun render(args: Map<*, *>): Map<String, Any> {
        pageW = (args["pageWidth"] as Number).toFloat()
        pageH = (args["pageHeight"] as Number).toFloat()
        marginTopPt = (args["marginTop"] as Number).toFloat()
        marginBottomPt = (args["marginBottom"] as Number).toFloat()
        top = marginTopPt
        bottom = pageH - marginBottomPt
        side = (args["marginSide"] as Number).toFloat()
        background = (args["background"] as? Number)?.toLong()?.toInt()
        border = args["border"] as? Map<*, *>
        watermark = args["watermark"] as? Map<*, *>
        decor = args["decor"] as? Map<*, *>
        slots = (decor?.get("slots") as? List<*>)?.map { it as Map<*, *> } ?: emptyList()
        val measure = args["measure"] == true
        totalPages = 0
        if (measure || slots.any { (it["text"] as? String)?.contains("{pages}") == true }) {
            totalPages = pass(args, true)
            if (measure) return mapOf("pages" to totalPages)
        }
        pass(args, false)
        return mapOf("pages" to pageNo, "images" to images.toList(), "lines" to lines.toList())
    }

    private fun pass(args: Map<*, *>, measuring: Boolean): Int {
        val lineHeight = (args["lineHeight"] as Number).toFloat()
        val blocks = (args["blocks"] as List<*>).map { it as Map<*, *> }
        dry = measuring
        if (!dry) doc = PdfDocument()
        page = null
        open = false
        pageNo = 0
        floatWidth = 0f
        images.clear()
        lines.clear()
        pageLines = ArrayList()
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
            if (!dry) FileOutputStream(File(args["outPath"] as String)).use { doc.writeTo(it) }
            return pageNo
        } finally {
            if (!dry) doc.close()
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
