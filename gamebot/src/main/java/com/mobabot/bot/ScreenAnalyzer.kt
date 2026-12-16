package com.mobabot.bot

import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

/** شريط صحة أفقي مكتشف (بالبكسل). */
data class Bar(
    val x0: Int, val x1: Int, val y0: Int, val y1: Int,
    /** عدد الفواصل الداكنة داخل الشريط (أشرطة الأبطال مقسّمة لخانات). */
    val dividers: Int,
) {
    val length get() = x1 - x0 + 1
    val cx get() = (x0 + x1) / 2f
    val cy get() = (y0 + y1) / 2f
}

/** هدف مكتشف (بالبكسل) مع بعده عن مركز الشاشة كنسبة من العرض. */
data class Target(val x: Float, val y: Float, val distance: Float, val isHero: Boolean, val bar: Bar)

data class HpReading(val hp: Float, val y: Int, val x0: Int, val x1: Int)

data class Analysis(
    /** نسبة الصحة 0..1، أو null إن لم يظهر شريط البطل (ميت/متجر مفتوح/تحميل). */
    val hp: Float?,
    val lowHpVignette: Boolean,
    /** أقرب عدو (بطل أو جندي) — الوحوش العملاقة مستبعدة. */
    val enemy: Target?,
    val ally: Target?,
    val allyCount: Int,
    /** هل ظهرت أرضية حمراء ساطعة حول البطل (نطاق برج العدو). */
    val towerDanger: Boolean,
    /** عدد الأشرطة العملاقة المتجاهلة (Lord/Turtle) — للتشخيص. */
    val bossesIgnored: Int,
    val buyIcon: Pair<Float, Float>?,
    /** صورة مصغرة لنظام منع التعثر. */
    val thumb: FloatArray,
)

/**
 * تحليل الإطار بالألوان وبالشكل (أشرطة أفقية رفيعة) بدون تعلم آلة.
 */
class ScreenAnalyzer(var layout: GameLayout = GameLayout()) {

    /** مستطيلات بالبكسل تُستثنى من التحليل (مثل النافذة العائمة نفسها). */
    @Volatile var exclusions: List<IntArray> = emptyList() // [l, t, r, b]

    private fun excluded(x: Int, y: Int): Boolean {
        for (e in exclusions) if (x >= e[0] && x < e[2] && y >= e[1] && y < e[3]) return true
        return false
    }

    fun analyze(f: Frame): Analysis {
        val hp = readHp(f)
        val bars = findBars(f)
        val cx = f.width / 2f; val cy = f.height / 2f
        val selfR = layout.selfIgnoreRadius * f.width
        val l = layout

        fun usable(b: Bar): Boolean {
            if (hypot(b.cx - cx, b.cy - cy) < selfR) return false     // مؤثرات البطل نفسه
            // شريط المانا الأزرق تحت شريط صحتنا مباشرة
            if (hp != null && b.y0 in hp.y - 2..hp.y + (0.03f * f.height).toInt() &&
                b.x1 >= hp.x0 && b.x0 <= hp.x1) return false
            return true
        }

        fun toTarget(b: Bar): Target {
            val ty = b.cy + l.barToBodyOffset * f.height
            return Target(
                b.cx, ty, hypot(b.cx - cx, ty - cy) / f.width,
                isHero = b.length >= l.heroBarLen * f.width || b.dividers >= 3,
                bar = b,
            )
        }

        val bossLen = l.bossBarLen * f.width
        val reds = bars.red.filter(::usable)
        val enemies = reds.filter { it.length < bossLen }.map(::toTarget)
        val allies = bars.blue.filter { usable(it) && it.length < bossLen }.map(::toTarget)

        return Analysis(
            hp = hp?.hp,
            lowHpVignette = redVignette(f),
            enemy = enemies.minByOrNull { it.distance },
            ally = allies.minByOrNull { it.distance },
            allyCount = allies.size,
            towerDanger = towerGround(f, bars.red + bars.blue),
            bossesIgnored = reds.count { it.length >= bossLen },
            buyIcon = findBuyIcon(f),
            thumb = StuckDetector.thumbnail(f, l.stuckProbeRegion),
        )
    }

    // ---------------------------------------------------------------- الصحة

    /**
     * يجد الصف الأكثر خضرة في منطقة رأس البطل، ثم يتتبع الشريط أفقياً يساراً ويميناً
     * (أخضر + فواصل + جزء فارغ داكن) لقياس نسبة الأخضر من الطول الكامل.
     */
    fun readHp(f: Frame): HpReading? {
        val r = layout.hpSeedRegion
        val x0 = (r.left * f.width).toInt(); val x1 = (r.right * f.width).toInt()
        val y0 = (r.top * f.height).toInt(); val y1 = (r.bottom * f.height).toInt()
        val minGreen = max(5, (f.width * 0.008f).toInt())

        var bestCount = 0; var bestY = -1; var bestX = 0
        for (y in y0 until y1) {
            var count = 0; var anyX = -1
            for (x in x0 until x1) {
                if (excluded(x, y)) continue
                if (isHpGreen(f.r(x, y), f.g(x, y), f.b(x, y))) { count++; if (anyX < 0) anyX = x }
            }
            if (count > bestCount) { bestCount = count; bestY = y; bestX = anyX }
        }
        if (bestY < 0 || bestCount < minGreen) return null

        val y = bestY
        val tol = 3
        // يساراً: بداية الشريط
        var start = bestX; var gap = 0; var x = bestX - 1
        val leftLimit = max(0, x0 - (f.width * 0.08f).toInt())
        while (x >= leftLimit) {
            if (isHpGreen(f.r(x, y), f.g(x, y), f.b(x, y))) { start = x; gap = 0 } else if (++gap > tol) break
            x--
        }
        // يميناً: آخر أخضر ثم الجزء الفارغ
        var lastGreen = bestX; var end = bestX; gap = 0; x = bestX + 1
        val rightLimit = min(f.width - 1, x1 + (f.width * 0.10f).toInt())
        while (x <= rightLimit) {
            val rr = f.r(x, y); val gg = f.g(x, y); val bb = f.b(x, y)
            when {
                isHpGreen(rr, gg, bb) -> { lastGreen = x; end = x; gap = 0 }
                isBarEmpty(rr, gg, bb) -> { end = x; gap = 0 }
                ++gap > tol -> break
            }
            x++
        }
        val hp = (lastGreen - start + 1).toFloat() / (end - start + 1)
        return HpReading(hp.coerceIn(0f, 1f), y, start, end)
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
                    if (excluded(xx, y)) continue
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

    // ---------------------------------------------------------------- أشرطة الصحة

    class Bars(val red: List<Bar>, val blue: List<Bar>)

    private class Open(var x0: Int, var x1: Int, val y0: Int, var y1: Int, var dividers: Int)

    /**
     * يبحث عن "أشرطة": مقاطع أفقية من نفس اللون (مع السماح بفواصل داكنة قصيرة)، تتراكب عبر صفوف متجاورة،
     * ورفيعة (سماكة صغيرة وطول ≥ 3× السماكة). هذا يستبعد بقع المؤثرات والدروع الحمراء.
     */
    fun findBars(f: Frame): Bars {
        val r = layout.scanRegion
        val x0 = (r.left * f.width).toInt(); val x1 = (r.right * f.width).toInt()
        val y0 = (r.top * f.height).toInt(); val y1 = (r.bottom * f.height).toInt()
        val minRun = max(6, (layout.minBarLen * f.width).toInt())
        val rowStep = 2
        val maxGap = 4
        val open = arrayOf(ArrayList<Open>(), ArrayList<Open>())
        val done = arrayOf(ArrayList<Bar>(), ArrayList<Bar>())

        fun close(c: Int, o: Open) { done[c] += Bar(o.x0, o.x1, o.y0, o.y1, o.dividers) }

        fun addRun(c: Int, y: Int, s: Int, e: Int, div: Int) {
            val list = open[c]
            val len = e - s + 1
            for (o in list) {
                if (y - o.y1 > rowStep * 2) continue
                val ov = min(e, o.x1) - max(s, o.x0) + 1
                if (ov >= len / 2 || ov >= (o.x1 - o.x0 + 1) / 2) {
                    o.x0 = min(o.x0, s); o.x1 = max(o.x1, e); o.y1 = y; o.dividers = max(o.dividers, div)
                    return
                }
            }
            list += Open(s, e, y, y, div)
        }

        var y = y0
        while (y < y1) {
            // إغلاق الأشرطة التي انتهت
            for (c in 0..1) open[c].removeAll { o -> (y - o.y1 > rowStep * 2).also { if (it) close(c, o) } }

            var cur = 0; var start = 0; var last = 0; var gap = 0; var div = 0
            var x = x0
            while (x <= x1) {
                val c = if (x == x1 || excluded(x, y)) 0 else classify(f.r(x, y), f.g(x, y), f.b(x, y))
                if (cur != 0 && c == cur) {
                    if (gap > 0) div++
                    gap = 0; last = x
                } else if (cur != 0 && c == 0 && ++gap <= maxGap) {
                    // فاصل داكن محتمل داخل الشريط
                } else {
                    if (cur != 0 && last - start + 1 >= minRun) addRun(cur - 1, y, start, last, div)
                    cur = c; start = x; last = x; gap = 0; div = 0
                }
                x++
            }
            y += rowStep
        }
        for (c in 0..1) open[c].forEach { close(c, it) }

        val maxThick = layout.maxBarThickness * f.height
        fun thin(b: Bar) = (b.y1 - b.y0) <= maxThick && b.length >= 3 * (b.y1 - b.y0 + 1)
        return Bars(done[0].filter(::thin), done[1].filter(::thin))
    }

    // ---------------------------------------------------------------- نطاق البرج

    /** أرضية حمراء ساطعة بعيداً عن البطل (خارج دائرة مؤثراته) وخارج أشرطة الصحة = نطاق برج العدو. */
    fun towerGround(f: Frame, bars: List<Bar>): Boolean {
        val r = layout.scanRegion
        val x0 = (r.left * f.width).toInt(); val x1 = (r.right * f.width).toInt()
        val y0 = (r.top * f.height).toInt(); val y1 = (r.bottom * f.height).toInt()
        val cx = f.width / 2f; val cy = f.height / 2f
        val ignore = layout.towerIgnoreRadius * f.width
        val pad = (0.01f * f.width).toInt()
        var n = 0; var red = 0
        var y = y0
        while (y < y1) {
            var x = x0
            while (x < x1) {
                if (hypot(x - cx, y - cy) > ignore && !excluded(x, y) &&
                    bars.none { x >= it.x0 - pad && x <= it.x1 + pad && y >= it.y0 - pad && y <= it.y1 + pad }
                ) {
                    n++
                    if (isGroundRed(f.r(x, y), f.g(x, y), f.b(x, y))) red++
                }
                x += 4
            }
            y += 4
        }
        return n > 0 && red.toFloat() / n > 0.006f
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
                    if (!excluded(x, y)) {
                        n++
                        if (isGold(f.r(x, y), f.g(x, y), f.b(x, y))) { hit++; sx += x; sy += y }
                    }
                    x += 3
                }
                y += 3
            }
            if (n > 0 && hit.toFloat() / n > 0.06f) return sx.toFloat() / hit to sy.toFloat() / hit
        }
        return null
    }

    companion object {
        /** 1 = أحمر شريط عدو، 2 = أزرق شريط حليف، 0 = غير ذلك. */
        fun classify(r: Int, g: Int, b: Int) = when {
            isEnemyRed(r, g, b) -> 1
            isAllyBlue(r, g, b) -> 2
            else -> 0
        }
        fun isHpGreen(r: Int, g: Int, b: Int) = g > 150 && r < 170 && b < 130 && g - r > 40 && g - b > 60
        /** لون أشرطة صحة العدو حصراً: R>200, G<50, B<50. */
        fun isEnemyRed(r: Int, g: Int, b: Int) = r > 200 && g < 50 && b < 50
        fun isAllyBlue(r: Int, g: Int, b: Int) = b > 170 && r < 100 && g in 80..210 && b - r > 90
        fun isGroundRed(r: Int, g: Int, b: Int) = r > 190 && g < 70 && b < 70
        fun isBarEmpty(r: Int, g: Int, b: Int) = r < 75 && g < 75 && b < 75
        fun isGold(r: Int, g: Int, b: Int) = r > 200 && g > 150 && b < 90 && r - b > 120
    }
}
