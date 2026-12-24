package com.murshedalsalehi.arabic_pdf_editor

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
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
import android.text.style.RelativeSizeSpan
import android.text.style.StrikethroughSpan
import android.text.style.SubscriptSpan
import android.text.style.SuperscriptSpan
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
    private var bottomBase = 0f
    // Lowest y for content: above the footnotes placed on this page.
    private val bottom get() = bottomBase - notesH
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

    // Footnotes: texts by id, those placed on the current page and the room
    // they take at its bottom (separator included).
    private var footnotes: Map<*, *> = emptyMap<Any, Any>()
    private var noteBase: Map<*, *>? = null
    private val noteLayouts = HashMap<String, StaticLayout>()
    private val pageNotes = ArrayList<String>()
    private val placedNotes = HashSet<String>()
    private var notesH = 0f
    private val noteGap = 10f

    // Clickable areas: web links and table-of-contents entries.
    private val links = ArrayList<Map<String, Any>>()

    // Page and y of every heading listed in the table of contents, from the
    // measuring pass (the real pass prints them before reaching the headings).
    private var tocTargets = HashMap<Int, Pair<Int, Float>>()
    private var tocFound = HashMap<Int, Pair<Int, Float>>()

    // Measuring only (page count): nothing is drawn or written.
    private var dry = false
    private var open = false
    private val blank by lazy { Canvas() }

    private val canvas: Canvas get() = if (dry) blank else page!!.canvas

    private fun finishPage() {
        if (!open) return
        if (!dry) {
            drawNotes()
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
        pageNotes.clear()
        notesH = 0f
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
        bottomBase = pageH - marginBottomPt
        side = (args["marginSide"] as Number).toFloat()
        background = (args["background"] as? Number)?.toLong()?.toInt()
        border = args["border"] as? Map<*, *>
        watermark = args["watermark"] as? Map<*, *>
        decor = args["decor"] as? Map<*, *>
        slots = (decor?.get("slots") as? List<*>)?.map { it as Map<*, *> } ?: emptyList()
        footnotes = args["footnotes"] as? Map<*, *> ?: emptyMap<Any, Any>()
        noteBase = args["noteBase"] as? Map<*, *>
        val measure = args["measure"] == true
        val hasToc = (args["blocks"] as List<*>).any { (it as Map<*, *>)["type"] == "toc" }
        totalPages = 0
        tocTargets = HashMap()
        if (measure || hasToc || slots.any { (it["text"] as? String)?.contains("{pages}") == true }) {
            totalPages = pass(args, true)
            tocTargets = HashMap(tocFound)
            if (measure) return mapOf("pages" to totalPages, "tocPages" to tocPages())
        }
        pass(args, false)
        return mapOf(
            "pages" to pageNo,
            "images" to images.toList(),
            "lines" to lines.toList(),
            "links" to links.toList(),
            "tocPages" to tocPages(),
        )
    }

    private fun tocPages(): Map<String, Int> = tocFound.entries.associate { it.key.toString() to it.value.first }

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
        links.clear()
        tocFound = HashMap()
        pageNotes.clear()
        placedNotes.clear()
        notesH = 0f
        noteLayouts.clear()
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
                    "table" -> table(b, lineHeight)
                    "shape" -> shape(b)
                    "toc" -> toc(b)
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
            when (r["script"] as? String) {
                "sup" -> {
                    sb.setSpan(SuperscriptSpan(), start, end, flags)
                    sb.setSpan(RelativeSizeSpan(0.68f), start, end, flags)
                }
                "sub" -> {
                    sb.setSpan(SubscriptSpan(), start, end, flags)
                    sb.setSpan(RelativeSizeSpan(0.68f), start, end, flags)
                }
            }
            (r["link"] as? String)?.let { linkRanges.add(Triple(start, end, it)) }
            (r["note"] as? String)?.let { noteRefs.add(Pair(start, it)) }
        }
        return sb
    }

    // Filled by buildText for the block being laid out.
    private val linkRanges = ArrayList<Triple<Int, Int, String>>()
    private val noteRefs = ArrayList<Pair<Int, String>>()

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

    private fun textBlock(b: Map<*, *>, docLineHeight: Float) {
        val runs = (b["runs"] as List<*>).map { it as Map<*, *> }
        val base = b["base"] as Map<*, *>
        val rtl = b["dir"] == "rtl"
        val lineHeight = (b["lineHeight"] as? Number)?.toFloat() ?: docLineHeight
        val box = b["box"] as? Map<*, *>
        if (box != null) return textBox(b, box, lineHeight)
        val indent = (b["indent"] as? Number)?.toFloat() ?: 0f
        val shade = (b["shade"] as? Number)?.toLong()?.toInt()
        val frame = (b["boxBorder"] as? Number)?.toLong()?.toInt()
        val pad = if (shade != null || frame != null) 4f else 0f
        spaceBefore(b)
        if (floatWidth > 0f && y >= floatBottom) floatWidth = 0f
        val narrow = if (floating) floatWidth else 0f
        val shift = if (floating && floatOnLeft) floatWidth else 0f
        val widthPt = pageW - 2 * side - indent - narrow - 2 * pad
        val paint = basePaint(base)
        linkRanges.clear()
        noteRefs.clear()
        val text = buildText(runs, base)
        val links = ArrayList(linkRanges)
        val notes = ArrayList(noteRefs)
        val layout = layout(text, paint, (widthPt * k).toInt(), b["align"] as? String ?: "start", rtl, lineHeight)
        // Text box x (left edge): the indent is on the start side.
        val x = (if (rtl) side else side + indent) + shift + pad
        val frameBox = if (pad > 0f) Frame(x - pad, x + widthPt + pad, shade, frame) else null

        val firstLineH = (layout.getLineBottom(0) - layout.getLineTop(0)) / k + 2 * pad
        // Keep headings with the next lines; never start a block with too little room.
        val needed = if (b["keepWithNext"] == true) firstLineH + 40f else firstLineH
        if (y + needed + notesFor(layout, notes, 0) > bottom && !atPageTop) newPage()
        (b["toc"] as? Number)?.toInt()?.let { tocFound[it] = Pair(pageNo, y) }
        if (pad > 0f) y += pad

        val prefix = b["prefix"] as? String
        val quote = b["quote"] == true
        var segStart = 0
        var line = 0
        val n = layout.lineCount
        while (line < n) {
            val segTopPx = layout.getLineTop(segStart)
            val lineBottomPx = layout.getLineBottom(line)
            val h = (lineBottomPx - segTopPx) / k + (if (line == n - 1) pad else 0f)
            val extra = notesFor(layout, notes, line)
            if (y + h + extra > bottom && line > segStart) {
                drawSegment(layout, x, segStart, line - 1, prefix, quote, rtl, indent, paint, lineHeight, links, frameBox, pad)
                newPage()
                segStart = line
                continue
            }
            if (y + h + extra > bottom && !atPageTop) {
                newPage()
                continue
            }
            placeNotes(layout, notes, line)
            line++
        }
        drawSegment(layout, x, segStart, n - 1, prefix, quote, rtl, indent, paint, lineHeight, links, frameBox, pad)
        if (pad > 0f) y += pad
        spaceAfter(b)
    }

    /** Shading and outline drawn behind a paragraph's lines. */
    private class Frame(val left: Float, val right: Float, val fill: Int?, val stroke: Int?)

    private fun drawFrame(f: Frame, top: Float, bottom: Float) {
        val c = canvas
        f.fill?.let { c.drawRect(f.left, top, f.right, bottom, Paint().apply { color = it }) }
        f.stroke?.let {
            c.drawRect(
                f.left, top, f.right, bottom,
                Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = 0.8f
                    color = it
                },
            )
        }
    }

    private fun basePaint(base: Map<*, *>) = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
        textSize = (base["size"] as Number).toFloat() * k
        typeface = typeface(base["fontPath"] as? String, base["fakeBold"] == true)
        color = (base["color"] as Number).toLong().toInt()
    }

    // ------------------------------------------------------------ footnotes

    private fun noteLayout(id: String): StaticLayout? {
        noteLayouts[id]?.let { return it }
        val note = footnotes[id] as? Map<*, *> ?: return null
        val nb = noteBase ?: return null
        val rtl = note["rtl"] == true
        val mark = note["mark"] as? String ?: ""
        val sb = SpannableStringBuilder()
        sb.append(mark)
        sb.setSpan(SuperscriptSpan(), 0, mark.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        sb.setSpan(RelativeSizeSpan(0.75f), 0, mark.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        sb.append(" ").append((note["text"] as? String).orEmpty().ifEmpty { " " })
        val l = layout(sb, basePaint(nb), ((pageW - 2 * side) * k).toInt(), "start", rtl, 1.2f)
        noteLayouts[id] = l
        return l
    }

    private fun noteH(id: String) = (noteLayout(id)?.height ?: 0) / k + 2f

    private fun lineNotes(layout: StaticLayout, notes: List<Pair<Int, String>>, line: Int): List<String> {
        if (notes.isEmpty()) return emptyList()
        val s = layout.getLineStart(line)
        val e = layout.getLineEnd(line)
        return notes.filter { it.first in s until e && it.second !in placedNotes && footnotes.containsKey(it.second) }
            .map { it.second }.distinct()
    }

    /** Room the footnotes referenced on [line] still need on this page. */
    private fun notesFor(layout: StaticLayout, notes: List<Pair<Int, String>>, line: Int): Float {
        val ids = lineNotes(layout, notes, line)
        if (ids.isEmpty()) return 0f
        return ids.sumOf { noteH(it).toDouble() }.toFloat() + (if (pageNotes.isEmpty()) noteGap else 0f)
    }

    private fun placeNotes(layout: StaticLayout, notes: List<Pair<Int, String>>, line: Int) {
        val ids = lineNotes(layout, notes, line)
        if (ids.isEmpty()) return
        if (pageNotes.isEmpty()) notesH += noteGap
        for (id in ids) {
            pageNotes.add(id)
            placedNotes.add(id)
            notesH += noteH(id)
        }
    }

    /** The footnotes of this page under a short rule, above the bottom margin. */
    private fun drawNotes() {
        if (pageNotes.isEmpty()) return
        val c = canvas
        var ny = bottomBase - notesH
        val contentW = pageW - 2 * side
        val rtl = (footnotes[pageNotes.first()] as? Map<*, *>)?.get("rtl") == true
        val rule = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = 0xFF9E9E9E.toInt()
            strokeWidth = 0.6f
        }
        val ruleY = ny + noteGap / 2
        if (rtl) c.drawLine(pageW - side - contentW / 3, ruleY, pageW - side, ruleY, rule)
        else c.drawLine(side, ruleY, side + contentW / 3, ruleY, rule)
        ny += noteGap
        for (id in pageNotes) {
            val l = noteLayout(id) ?: continue
            c.save()
            c.translate(side, ny)
            c.scale(1 / k, 1 / k)
            l.draw(c)
            c.restore()
            TextLines.add(pageLines, l, 0, l.lineCount - 1, side, ny, k)
            ny += noteH(id)
        }
    }

    // ------------------------------------------------------------- text box

    /** A framed box of text, kept on one page; inline or with text beside it. */
    private fun textBox(b: Map<*, *>, box: Map<*, *>, lineHeight: Float) {
        val runs = (b["runs"] as List<*>).map { it as Map<*, *> }
        val base = b["base"] as Map<*, *>
        val rtl = b["dir"] == "rtl"
        val contentW = pageW - 2 * side
        val boxW = minOf((box["width"] as Number).toFloat(), contentW)
        val pad = 6f
        val paint = basePaint(base)
        linkRanges.clear()
        noteRefs.clear()
        val text = buildText(runs, base)
        val links = ArrayList(linkRanges)
        val align = b["align"] as? String ?: "start"
        val layout = layout(text, paint, ((boxW - 2 * pad) * k).toInt(), align, rtl, lineHeight)
        val boxH = layout.height / k + 2 * pad
        spaceBefore(b)
        if (y + boxH > bottom && !atPageTop) newPage()
        val wrap = box["wrap"] as? String
        val bx = when {
            wrap == "textRight" -> side
            wrap == "textLeft" -> pageW - side - boxW
            align == "center" -> side + (contentW - boxW) / 2
            align == "end" -> if (rtl) side else pageW - side - boxW
            else -> if (rtl) pageW - side - boxW else side
        }
        val frame = Frame(
            bx, bx + boxW,
            (b["shade"] as? Number)?.toLong()?.toInt(),
            (b["boxBorder"] as? Number)?.toLong()?.toInt(),
        )
        drawFrame(frame, y, y + boxH)
        val tx = bx + pad
        val ty = y + pad
        val c = canvas
        c.save()
        c.translate(tx, ty)
        c.scale(1 / k, 1 / k)
        c.clipRect(0f, 0f, layout.width.toFloat(), layout.height.toFloat())
        layout.draw(c)
        c.restore()
        TextLines.add(pageLines, layout, 0, layout.lineCount - 1, tx, ty, k)
        addLinks(layout, 0, layout.lineCount - 1, tx, ty, 0f, links)
        if (wrap == "textRight" || wrap == "textLeft") {
            clearFloat()
            floatOnLeft = wrap == "textRight"
            floatWidth = boxW + 10f
            floatBottom = y + boxH + ((b["spaceAfter"] as? Number)?.toFloat() ?: 0f)
            return
        }
        y += boxH
        spaceAfter(b)
    }

    // ---------------------------------------------------------------- table

    private fun table(b: Map<*, *>, lineHeight: Float) {
        val rows = (b["rows"] as List<*>).map { (it as List<*>).map { c -> c?.toString() ?: "" } }
        if (rows.isEmpty()) return
        val cols = rows.maxOf { it.size }.coerceAtLeast(1)
        val rtl = b["dir"] == "rtl"
        val header = b["header"] == true
        val base = basePaint(b["base"] as Map<*, *>)
        val bold = basePaint(b["bold"] as Map<*, *>)
        val borderColor = (b["borderColor"] as Number).toLong().toInt()
        val headShade = (b["headerShade"] as Number).toLong().toInt()
        val contentW = pageW - 2 * side
        val colW = contentW / cols
        val pad = 4f
        val cellLh = minOf(lineHeight, 1.3f)
        spaceBefore(b)
        fun rowLayouts(r: Int): List<StaticLayout> = (0 until cols).map { ci ->
            val t = rows[r].getOrElse(ci) { "" }.ifEmpty { " " }
            val p = if (header && r == 0) bold else base
            val heuristic = if (rtl) TextDirectionHeuristics.FIRSTSTRONG_RTL else TextDirectionHeuristics.FIRSTSTRONG_LTR
            val builder = StaticLayout.Builder.obtain(t, 0, t.length, p, max(1, ((colW - 2 * pad) * k).toInt()))
                .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                .setTextDirection(heuristic)
                .setLineSpacing(0f, cellLh)
                .setIncludePad(false)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) builder.setUseLineSpacingFromFallbacks(true)
            builder.build()
        }
        val border = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 0.7f
            color = borderColor
        }
        val headLayouts = if (header) rowLayouts(0) else null
        fun drawRow(r: Int, ls: List<StaticLayout>) {
            val h = ls.maxOf { it.height } / k + 2 * pad
            val c = canvas
            if (header && r == 0) c.drawRect(side, y, side + contentW, y + h, Paint().apply { color = headShade })
            for (ci in 0 until cols) {
                // First column on the start side.
                val cx = if (rtl) side + (cols - 1 - ci) * colW else side + ci * colW
                c.drawRect(cx, y, cx + colW, y + h, border)
                val l = ls[ci]
                c.save()
                c.translate(cx + pad, y + pad)
                c.scale(1 / k, 1 / k)
                l.draw(c)
                c.restore()
                TextLines.add(pageLines, l, 0, l.lineCount - 1, cx + pad, y + pad, k)
            }
            y += h
        }
        for (r in rows.indices) {
            val ls = if (r == 0 && headLayouts != null) headLayouts else rowLayouts(r)
            val h = ls.maxOf { it.height } / k + 2 * pad
            if (y + h > bottom && !atPageTop) {
                newPage()
                // Repeat the header row on the new page.
                if (headLayouts != null && r > 0) drawRow(0, headLayouts)
            }
            drawRow(r, ls)
        }
        spaceAfter(b)
    }

    // ---------------------------------------------------------------- shape

    private fun shape(b: Map<*, *>) {
        spaceBefore(b)
        val contentW = pageW - 2 * side
        val w = minOf((b["width"] as Number).toFloat(), contentW)
        val h = minOf((b["height"] as Number).toFloat(), bottomBase - top)
        if (y + h > bottom && !atPageTop) newPage()
        val rtl = b["dir"] == "rtl"
        val x = when (b["align"] as? String ?: "center") {
            "start", "justify" -> if (rtl) pageW - side - w else side
            "end" -> if (rtl) side else pageW - side - w
            else -> side + (contentW - w) / 2
        }
        val sw = (b["strokeWidth"] as? Number)?.toFloat() ?: 1.5f
        val kind = b["kind"] as? String ?: "rectangle"
        val inset = sw / 2
        val l = x + inset
        val t = y + inset
        val r = x + w - inset
        val btm = y + h - inset
        val path = Path()
        when (kind) {
            "rounded" -> path.addRoundRect(RectF(l, t, r, btm), minOf(w, h) * 0.18f, minOf(w, h) * 0.18f, Path.Direction.CW)
            "ellipse" -> path.addOval(RectF(l, t, r, btm), Path.Direction.CW)
            "triangle" -> {
                path.moveTo((l + r) / 2, t); path.lineTo(r, btm); path.lineTo(l, btm); path.close()
            }
            "diamond" -> {
                path.moveTo((l + r) / 2, t); path.lineTo(r, (t + btm) / 2); path.lineTo((l + r) / 2, btm)
                path.lineTo(l, (t + btm) / 2); path.close()
            }
            "star" -> {
                val cx = (l + r) / 2
                val cy = (t + btm) / 2
                for (i in 0 until 10) {
                    val a = Math.toRadians(-90.0 + i * 36.0)
                    val rad = if (i % 2 == 0) 1f else 0.42f
                    val px = cx + (r - l) / 2 * rad * kotlin.math.cos(a).toFloat()
                    val py = cy + (btm - t) / 2 * rad * kotlin.math.sin(a).toFloat()
                    if (i == 0) path.moveTo(px, py) else path.lineTo(px, py)
                }
                path.close()
            }
            "line", "arrow" -> {
                val my = (t + btm) / 2
                // Arrows point in the reading direction.
                val from = if (rtl) r else l
                val to = if (rtl) l else r
                path.moveTo(from, my); path.lineTo(to, my)
            }
            else -> path.addRect(RectF(l, t, r, btm), Path.Direction.CW)
        }
        val c = canvas
        val line = kind == "line" || kind == "arrow"
        (b["fill"] as? Number)?.let {
            if (!line) c.drawPath(path, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = it.toLong().toInt() })
        }
        val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = sw
            strokeJoin = Paint.Join.ROUND
            strokeCap = Paint.Cap.ROUND
            color = (b["stroke"] as Number).toLong().toInt()
        }
        c.drawPath(path, stroke)
        if (kind == "arrow") {
            val my = (t + btm) / 2
            val tip = if (rtl) l else r
            val back = if (rtl) tip + sw * 4 + 6 else tip - sw * 4 - 6
            val head = Path().apply {
                moveTo(tip, my); lineTo(back, my - sw * 2.5f - 4); lineTo(back, my + sw * 2.5f + 4); close()
            }
            c.drawPath(head, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = stroke.color })
        }
        y += h
        spaceAfter(b)
    }

    // ------------------------------------------------------------------ TOC

    /** Table of contents: heading, dot leader, page number; each entry is a link. */
    private fun toc(b: Map<*, *>) {
        val entries = (b["entries"] as List<*>).map { it as Map<*, *> }
        val rtl = b["dir"] == "rtl"
        val base = basePaint(b["base"] as Map<*, *>)
        val bold = basePaint(b["bold"] as Map<*, *>)
        val arabicDigits = b["arabicDigits"] == true
        val size = (b["size"] as Number).toFloat()
        val contentW = pageW - 2 * side
        val numW = size * 3f
        spaceBefore(b)
        for (e in entries) {
            val idx = (e["index"] as Number).toInt()
            val level = (e["level"] as Number).toInt()
            val indent = (level - 1) * size * 1.5f
            val p = if (level == 1) bold else base
            val text = (e["text"] as? String).orEmpty().ifEmpty { " " }
            val textW = contentW - indent - numW
            val tl = StaticLayout.Builder.obtain(text, 0, text.length, p, max(1, (textW * k).toInt()))
                .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                .setTextDirection(if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR)
                .setIncludePad(false)
                .setMaxLines(1)
                .setEllipsize(android.text.TextUtils.TruncateAt.END)
                .build()
            val target = tocTargets[idx]
            val n = target?.first?.toString() ?: "0"
            val num = if (arabicDigits) n.map { '٠' + (it - '0') }.joinToString("") else n
            val nl = StaticLayout.Builder.obtain(num, 0, num.length, base, max(1, (numW * k).toInt()))
                .setAlignment(Layout.Alignment.ALIGN_OPPOSITE)
                .setTextDirection(if (rtl) TextDirectionHeuristics.RTL else TextDirectionHeuristics.LTR)
                .setIncludePad(false)
                .build()
            val rowH = tl.height / k + size * 0.45f
            if (y + rowH > bottom && !atPageTop) newPage()
            val tx = if (rtl) side + numW else side + indent
            val nx = if (rtl) side else side + contentW - numW
            val c = canvas
            c.save(); c.translate(tx, y); c.scale(1 / k, 1 / k); tl.draw(c); c.restore()
            c.save(); c.translate(nx, y); c.scale(1 / k, 1 / k); nl.draw(c); c.restore()
            TextLines.add(pageLines, tl, 0, 0, tx, y, k)
            TextLines.add(pageLines, nl, 0, 0, nx, y, k)
            // Dot leader between the text's end and the number.
            val baseline = y + tl.getLineBaseline(0) / k
            val textEnd = if (rtl) tx + tl.getLineLeft(0) / k else tx + tl.getLineRight(0) / k
            val numStart = if (rtl) nx + nl.getLineRight(0) / k else nx + nl.getLineLeft(0) / k
            val from = (if (rtl) numStart else textEnd) + 4f
            val to = (if (rtl) textEnd else numStart) - 4f
            val dot = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = 0xFF9E9E9E.toInt() }
            var dx = from
            while (dx < to) {
                c.drawCircle(dx, baseline - 1f, 0.6f, dot)
                dx += 3.5f
            }
            if (target != null && !dry) {
                links.add(
                    mapOf(
                        "page" to pageNo, "x" to side.toDouble(), "y" to y.toDouble(),
                        "w" to contentW.toDouble(), "h" to rowH.toDouble(),
                        "toPage" to target.first, "toY" to target.second.toDouble(),
                    ),
                )
            }
            y += rowH
        }
        spaceAfter(b)
    }

    /** Link areas of [ranges] on lines [first]..[last] drawn at ([x], [y]). */
    private fun addLinks(layout: StaticLayout, first: Int, last: Int, x: Float, y: Float, topPx: Float, ranges: List<Triple<Int, Int, String>>) {
        if (dry || ranges.isEmpty()) return
        val segStart = layout.getLineStart(first)
        val segEnd = layout.getLineEnd(last)
        for ((s, e, url) in ranges) {
            for (i in first..last) {
                val ls = maxOf(s, layout.getLineStart(i), segStart)
                val le = minOf(e, layout.getLineEnd(i), segEnd)
                if (ls >= le) continue
                val path = Path()
                layout.getSelectionPath(ls, le, path)
                val r = RectF()
                path.computeBounds(r, true)
                if (r.width() <= 0f) continue
                links.add(
                    mapOf(
                        "page" to pageNo,
                        "x" to (x + r.left / k).toDouble(),
                        "y" to (y + (r.top - topPx) / k).toDouble(),
                        "w" to (r.width() / k).toDouble(),
                        "h" to (r.height() / k).toDouble(),
                        "url" to url,
                    ),
                )
            }
        }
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
        links: List<Triple<Int, Int, String>> = emptyList(),
        frame: Frame? = null,
        pad: Float = 0f,
    ) {
        val topPx = layout.getLineTop(first).toFloat()
        val bottomPx = layout.getLineBottom(last).toFloat()
        val lineH = (layout.getLineBottom(first) - layout.getLineTop(first)).toFloat()
        // Let marks and descenders overflow unless that would show a line that
        // belongs to the previous or next page.
        val clipTop = if (first == 0) topPx - lineH else topPx
        val clipBottom = if (last == layout.lineCount - 1) bottomPx + lineH else bottomPx
        val c = canvas
        if (frame != null) {
            val segH = (bottomPx - topPx) / k
            drawFrame(frame, y - (if (first == 0) pad else 0f), y + segH + (if (last == layout.lineCount - 1) pad else 0f))
        }
        c.save()
        c.translate(x, y)
        c.scale(1 / k, 1 / k)
        c.translate(0f, -topPx)
        c.clipRect(-200f, clipTop, layout.width + 200f, clipBottom)
        layout.draw(c)
        c.restore()
        TextLines.add(pageLines, layout, first, last, x, y, k, topPx)
        addLinks(layout, first, last, x, y, topPx, links)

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
