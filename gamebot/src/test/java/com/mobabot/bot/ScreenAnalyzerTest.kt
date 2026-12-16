package com.mobabot.bot

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ScreenAnalyzerTest {

    private val w = 1920
    private val h = 1080

    private fun frame(): ByteArray = ByteArray(w * h * 4).also { d ->
        for (i in 0 until w * h) { d[i * 4] = 70; d[i * 4 + 1] = 110; d[i * 4 + 2] = 120; d[i * 4 + 3] = -1 }
    }

    private fun fill(d: ByteArray, x0: Int, y0: Int, x1: Int, y1: Int, r: Int, g: Int, b: Int) {
        for (y in y0 until y1) for (x in x0 until x1) {
            val i = (y * w + x) * 4
            d[i] = r.toByte(); d[i + 1] = g.toByte(); d[i + 2] = b.toByte()
        }
    }

    /** شريط صحة البطل فوق رأسه: X من 46% إلى 54% و Y ≈ 40%. */
    private fun hpBar(d: ByteArray, hp: Float) {
        val x0 = (0.46f * w).toInt(); val x1 = (0.54f * w).toInt(); val y0 = (0.40f * h).toInt()
        val g = x0 + ((x1 - x0) * hp).toInt()
        fill(d, x0, y0, g, y0 + 8, 90, 225, 60)
        fill(d, g, y0, x1, y0 + 8, 25, 25, 25)
        fill(d, x0, y0 + 10, x1, y0 + 14, 40, 120, 240) // شريط المانا الأزرق تحته
    }

    /** شريط أحمر بفواصل داكنة كل [seg] بكسل (أشرطة الأبطال مقسّمة لخانات). */
    private fun redBar(d: ByteArray, x0: Int, y0: Int, len: Int, seg: Int = 0) {
        fill(d, x0, y0, x0 + len, y0 + 8, 230, 30, 30)
        if (seg > 0) { var x = x0 + seg; while (x < x0 + len) { fill(d, x, y0, x + 2, y0 + 8, 20, 20, 20); x += seg } }
    }

    private fun analyze(d: ByteArray) = ScreenAnalyzer().analyze(Frame(w, h, d))

    @Test fun readsHealthAndTriggersEscapeBelow40() {
        for (hp in listOf(1f, 0.6f, 0.3f)) {
            val d = frame(); hpBar(d, hp)
            val read = ScreenAnalyzer().readHp(Frame(w, h, d))!!.hp
            assertEquals("hp=$hp", hp, read, 0.04f)
        }
    }

    @Test fun noBarMeansUnknownHealth() {
        assertNull(ScreenAnalyzer().readHp(Frame(w, h, frame())))
    }

    @Test fun ignoresGiantMonsterBars() {
        val d = frame(); hpBar(d, 1f)
        redBar(d, 700, 150, 450)                 // Lord/Turtle: شريط ضخم
        val a = analyze(d)
        assertNull(a.enemy)
        assertEquals(1, a.bossesIgnored)
    }

    @Test fun distinguishesHeroFromMinion() {
        val d = frame(); hpBar(d, 1f)
        redBar(d, 1300, 300, 60)                 // جندي: قصير
        var a = analyze(d)
        assertNotNull(a.enemy); assertFalse(a.enemy!!.isHero)

        val d2 = frame(); hpBar(d2, 1f)
        redBar(d2, 1300, 300, 130, seg = 25)     // بطل: أطول ومقسّم
        a = analyze(d2)
        assertTrue(a.enemy!!.isHero)
    }

    @Test fun ignoresRedEffectsAroundSelfAndBlobs() {
        val d = frame(); hpBar(d, 1f)
        fill(d, 930, 520, 990, 560, 240, 30, 30)    // مؤثر سيف أحمر عند البطل
        fill(d, 1300, 250, 1400, 400, 240, 30, 30)  // بقعة حمراء سميكة (ليست شريطاً)
        assertNull(analyze(d).enemy)
    }

    @Test fun ignoresOwnManaBarAsAlly() {
        val d = frame(); hpBar(d, 1f)
        assertNull(analyze(d).ally)
        fill(d, 1250, 260, 1310, 267, 40, 140, 250) // جندي حليف
        assertNotNull(analyze(d).ally)
    }

    @Test fun detectsTowerGroundRing() {
        val d = frame(); hpBar(d, 1f)
        // حلقة حمراء على الأرض بعيدة عن البطل
        for (i in 0 until 360) {
            val a = Math.toRadians(i.toDouble())
            val x = (960 + 420 * Math.cos(a)).toInt(); val y = (540 + 300 * Math.sin(a)).toInt()
            fill(d, x - 6, y - 6, x + 6, y + 6, 235, 30, 30)
        }
        assertTrue(analyze(d).towerDanger)
        assertFalse(analyze(frame().also { hpBar(it, 1f) }).towerDanger)
    }

    @Test fun excludesOverlayPanel() {
        val d = frame(); hpBar(d, 1f)
        redBar(d, 1300, 300, 60)
        val an = ScreenAnalyzer().apply { exclusions = listOf(intArrayOf(1280, 280, 1400, 330)) }
        assertNull(an.analyze(Frame(w, h, d)).enemy)
    }

    @Test fun bgraFramesAreSupported() {
        val d = frame()
        fill(d, 1300, 300, 1360, 308, 30, 30, 230)
        assertNotNull(ScreenAnalyzer().analyze(Frame(w, h, d, bgra = true)).enemy)
    }

    @Test fun detectsBuyIcon() {
        val d = frame()
        fill(d, 60, 330, 160, 430, 240, 190, 40)
        assertNotNull(ScreenAnalyzer().findBuyIcon(Frame(w, h, d)))
    }
}
