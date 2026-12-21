package com.murshedalsalehi.arabic_pdf_editor

import android.text.Layout

/**
 * Where each line of native text was drawn, with its logical text.
 *
 * Skia's PDF backend writes shaped Arabic glyphs (contextual forms, and
 * fonts such as Noto Naskh that build letters from a shared skeleton plus
 * dot glyphs) without a usable Unicode mapping, so copy, search and text
 * export of native text returned garbage. The Dart side hides those glyphs
 * from text extraction and lays an invisible, correctly ordered text layer
 * over each reported line (see `lib/core/pdf/text_layer.dart`).
 */
object TextLines {
    /**
     * Adds lines [first]..[last] of [layout], drawn with its top-left at
     * ([x], [y]) points after skipping [skipPx] layout pixels, scaled 1/[k].
     */
    fun add(out: MutableList<Map<String, Any>>, layout: Layout, first: Int, last: Int, x: Float, y: Float, k: Float, skipPx: Float = 0f) {
        val text = layout.text
        for (i in first..last) {
            val logical = text.subSequence(layout.getLineStart(i), layout.getLineEnd(i)).toString()
                .trimEnd('\n', '\r', ' ', '\u2028', '\u2029')
            if (logical.isBlank()) continue
            val left = layout.getLineLeft(i)
            val right = layout.getLineRight(i)
            val top = layout.getLineTop(i) - skipPx
            val bottom = layout.getLineBottom(i) - skipPx
            out.add(line(logical, x + left / k, y + top / k, (right - left) / k, (bottom - top) / k,
                layout.getParagraphDirection(i) == Layout.DIR_RIGHT_TO_LEFT))
        }
    }

    fun line(text: String, left: Float, top: Float, width: Float, height: Float, rtl: Boolean): Map<String, Any> = mapOf(
        "t" to text,
        "x" to left.toDouble(),
        "y" to top.toDouble(),
        "w" to width.toDouble(),
        "h" to height.toDouble(),
        "rtl" to rtl,
    )
}
