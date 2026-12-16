package com.mobabot.bot

import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

/** هدف مكتشف على الشاشة (بالبكسل) مع بعده عن مركز الشاشة كنسبة من العرض. */
data class Target(val x: Float, val y: Float, val distance: Float, val weight: Int)

data class Analysis(
    /** نسبة الصحة 0..1، أو null إن لم يظهر شريط البطل (ميت/متجر مفتوح/تحميل). */
    val hp: Float?,
    /** حافة الشاشة حمراء (تحذير انخفاض الصحة في اللعبة). */
    val lowHpVignette: Boolean,
    val enemy: Target?,
    val ally: Target?,
    /** مركز أيقونة الشراء السريع بالبكسل إن ظهرت. */
    val buyIcon: Pair<Float, Float>?,
)

/**
 * تحليل الإطار بالألوان فقط (بدون تعلم آلة) وبأخذ عينات متباعدة من البكسلات لتخفيف الحمل على المعالج.
 */
class ScreenAnalyzer(var layout: GameLayout = GameLayout()) {

    fun analyze(f: Frame): Analysis {
        val hp = readHp(f)
        return Analysis(
            hp = hp,
            lowHpVignette = redVignette(f),
            enemy = findCluster(f, ::isEnemyRed),
            ally = findCluster(f, ::isAllyBlue),
            buyIcon = findBuyIcon(f),
        )
    }

    // ---------------------------------------------------------------- الصحة

    /**
     * يبحث في منطقة رأس البطل عن الصف الذي يحتوي أكبر عدد من البكسلات الخضراء،
     * ثم يقيس طول الجزء الأخضر مقارنة بطول الشريط كاملاً (الأخضر + الجزء الفارغ الداكن بعده).
     */
    fun readHp(f: Frame): Float? {
        val r = layout.hpBarRegion
        val x0 = (r.left * f.width).toInt(); val x1 = (r.right * f.width).toInt()
        val y0 = (r.top * f.height).toInt(); val y1 = (r.bottom * f.height).toInt()
        val minBar = max(6, (f.width * 0.012f).toInt())

        var bestCount = 0; var bestY = -1; var bestStart = 0; var bestEnd = 0
        var redCount = 0; var sampled = 0
        for (y in y0 until y1) {
            var count = 0; var start = -1; var end = -1
            for (x in x0 until x1) {
                val rr = f.r(x, y); val gg = f.g(x, y); val bb = f.b(x, y)
                if (isHpGreen(rr, gg, bb)) {
                    count++
                    if (start < 0) start = x
                    end = x
                }
                if (x % 3 == 0) { sampled++; if (isEnemyRed(rr, gg, bb)) redCount++ }
            }
            if (count > bestCount) { bestCount = count; bestY = y; bestStart = start; bestEnd = end }
        }

        if (bestY < 0 || bestCount < minBar) {
            // لا يوجد أخضر: إذا كان الشريط أحمر بكثافة نعتبر الصحة منخفضة جداً
            return if (sampled > 0 && redCount.toFloat() / sampled > 0.02f) 0.15f else null
        }

        // نمدّ نهاية الشريط عبر الجزء الفارغ الداكن (الصحة المفقودة) مع سماحية صغيرة للفواصل
        var barEnd = bestEnd
        var gap = 0
        var x = bestEnd + 1
        val limit = min(x1 + (f.width * 0.05f).toInt(), f.width - 1)
        while (x <= limit) {
            val rr = f.r(x, bestY); val gg = f.g(x, bestY); val bb = f.b(x, bestY)
            if (isBarEmpty(rr, gg, bb) || isHpGreen(rr, gg, bb)) { barEnd = x; gap = 0 }
            else if (++gap > 3) break
            x++
        }
        val green = (bestEnd - bestStart + 1).toFloat()
        val total = (barEnd - bestStart + 1).toFloat()
        return (green / total).coerceIn(0f, 1f)
    }

    private fun redVignette(f: Frame): Boolean {
        val strip = max(2, (f.width * 0.025f).toInt())
        var red = 0; var n = 0
        var y = (f.height * 0.15f).toInt()
        val yEnd = (f.height * 0.60f).toInt()
        while (y < yEnd) {
            var x = 0
            while (x < strip) {
                for (xx in intArrayOf(x, f.width - 1 - x)) {
                    n++
                    val rr = f.r(xx, y); val gg = f.g(xx, y); val bb = f.b(xx, y)
                    if (rr > 120 && rr - gg > 70 && rr - bb > 70) red++
                }
                x += 2
            }
            y += 4
        }
        return n > 0 && red.toFloat() / n > 0.35f
    }

    // ---------------------------------------------------------------- الأعداء والحلفاء

    /**
     * يقسم منطقة المسح إلى شبكة خلايا، ويعدّ البكسلات المطابقة للون في كل خلية (بعينات كل 3 بكسل)،
     * ثم يختار أقرب تجمّع كثيف إلى مركز الشاشة (البطل).
     */
    fun findCluster(f: Frame, match: (Int, Int, Int) -> Boolean): Target? {
        val r = layout.scanRegion
        val ex = layout.selfExclusion
        val cell = max(8, f.width / 40)
        val step = 3
        val x0 = (r.left * f.width).toInt(); val x1 = (r.right * f.width).toInt()
        val y0 = (r.top * f.height).toInt(); val y1 = (r.bottom * f.height).toInt()
        val cols = (x1 - x0) / cell + 1
        val rows = (y1 - y0) / cell + 1
        val counts = IntArray(cols * rows)
        val sumX = LongArray(cols * rows)
        val sumY = LongArray(cols * rows)

        var y = y0
        while (y < y1) {
            val yPct = y.toFloat() / f.height
            var x = x0
            while (x < x1) {
                if (!ex.contains(x.toFloat() / f.width, yPct) && match(f.r(x, y), f.g(x, y), f.b(x, y))) {
                    val i = ((y - y0) / cell) * cols + (x - x0) / cell
                    counts[i]++; sumX[i] += x.toLong(); sumY[i] += y.toLong()
                }
                x += step
            }
            y += step
        }

        // حد أدنى: ما يعادل شريط صحة قصير (~1.5% من العرض بعينات كل 3 بكسل)
        val minHits = max(4, (f.width * 0.015f / step).toInt())
        val cx = f.width / 2f; val cy = f.height / 2f
        var best: Target? = null
        for (row in 0 until rows) for (col in 0 until cols) {
            // مجموع جوار 3x3 لربط الشريط المقطوع بين خليتين
            var n = 0; var sx = 0L; var sy = 0L
            for (dr in -1..1) for (dc in -1..1) {
                val rr = row + dr; val cc = col + dc
                if (rr !in 0 until rows || cc !in 0 until cols) continue
                val i = rr * cols + cc
                n += counts[i]; sx += sumX[i]; sy += sumY[i]
            }
            if (counts[row * cols + col] == 0 || n < minHits) continue
            val tx = sx.toFloat() / n
            val ty = sy.toFloat() / n + layout.barToBodyOffset * f.height // من الشريط إلى جسم الوحدة
            val d = hypot(tx - cx, ty - cy) / f.width
            if (best == null || d < best.distance) best = Target(tx, ty, d, n)
        }
        return best
    }

    // ---------------------------------------------------------------- الشراء

    fun findBuyIcon(f: Frame): Pair<Float, Float>? {
        for (r in layout.buyRegions) {
            val x0 = (r.left * f.width).toInt(); val x1 = (r.right * f.width).toInt()
            val y0 = (r.top * f.height).toInt(); val y1 = (r.bottom * f.height).toInt()
            var n = 0; var hit = 0; var sx = 0L; var sy = 0L
            var y = y0
            while (y < y1) {
                var x = x0
                while (x < x1) {
                    n++
                    if (isGold(f.r(x, y), f.g(x, y), f.b(x, y))) { hit++; sx += x; sy += y }
                    x += 3
                }
                y += 3
            }
            if (n > 0 && hit.toFloat() / n > 0.06f) return sx.toFloat() / hit to sy.toFloat() / hit
        }
        return null
    }

    companion object {
        fun isHpGreen(r: Int, g: Int, b: Int) = g > 150 && r < 150 && b < 130 && g - r > 50 && g - b > 60
        fun isEnemyRed(r: Int, g: Int, b: Int) = r > 180 && g < 85 && b < 85 && r - g > 120
        fun isAllyBlue(r: Int, g: Int, b: Int) = b > 170 && r < 100 && g in 80..210 && b - r > 90
        fun isBarEmpty(r: Int, g: Int, b: Int) = r < 75 && g < 75 && b < 75
        fun isGold(r: Int, g: Int, b: Int) = r > 200 && g > 150 && b < 90 && r - b > 120
    }
}
