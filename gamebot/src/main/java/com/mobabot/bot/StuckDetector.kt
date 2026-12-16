package com.mobabot.bot

import kotlin.math.abs

/**
 * نظام منع التعثر: كل ثانيتين يقارن صورة مصغرة رمادية لمنطقة من عالم اللعبة.
 * الكاميرا تتبع البطل، فإن كانت عصا التحكم مسحوبة طوال الفترة ولم تتغير الصورة تقريباً
 * فالبطل عالق في جدار.
 */
class StuckDetector(
    private val intervalMs: Long = 2000,
    private val threshold: Float = 3.5f,
) {
    private var prev: FloatArray? = null
    private var prevAt = 0L
    private var movingSince = -1L

    /** آخر فرق محسوب (للتشخيص والاختبارات). */
    var lastDiff = 0f
        private set

    fun reset() { prev = null; movingSince = -1 }

    /** @return true إذا اكتُشف التعثر في هذه اللحظة. */
    fun update(now: Long, thumb: FloatArray, moving: Boolean): Boolean {
        if (!moving) { movingSince = -1; prev = null; return false }
        if (movingSince < 0) movingSince = now
        val p = prev
        if (p == null || p.size != thumb.size) { prev = thumb; prevAt = now; return false }
        if (now - prevAt < intervalMs) return false
        var sum = 0f
        for (i in thumb.indices) sum += abs(thumb[i] - p[i])
        lastDiff = sum / thumb.size
        val heldWholeInterval = movingSince <= prevAt
        prev = thumb; prevAt = now
        return heldWholeInterval && lastDiff < threshold
    }

    companion object {
        /** صورة مصغرة رمادية (cols×rows) لمنطقة من الإطار، بمتوسط عينات كل خلية. */
        fun thumbnail(f: Frame, r: PctRect, cols: Int = 24, rows: Int = 8): FloatArray {
            val out = FloatArray(cols * rows)
            val x0 = (r.left * f.width).toInt(); val x1 = (r.right * f.width).toInt()
            val y0 = (r.top * f.height).toInt(); val y1 = (r.bottom * f.height).toInt()
            val cw = (x1 - x0) / cols; val ch = (y1 - y0) / rows
            if (cw <= 0 || ch <= 0) return out
            for (row in 0 until rows) for (col in 0 until cols) {
                var s = 0; var n = 0
                var y = y0 + row * ch
                while (y < y0 + (row + 1) * ch) {
                    var x = x0 + col * cw
                    while (x < x0 + (col + 1) * cw) {
                        s += (f.r(x, y) * 3 + f.g(x, y) * 6 + f.b(x, y)) / 10; n++
                        x += 4
                    }
                    y += 4
                }
                out[row * cols + col] = if (n > 0) s.toFloat() / n else 0f
            }
            return out
        }
    }
}
