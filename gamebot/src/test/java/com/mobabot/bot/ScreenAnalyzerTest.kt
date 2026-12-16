package com.mobabot.bot

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ScreenAnalyzerTest {

    private val w = 1280
    private val h = 720

    private fun frame(): ByteArray = ByteArray(w * h * 4).also { d ->
        // خلفية رمادية متوسطة (أرضية الخريطة)
        for (i in 0 until w * h) { d[i * 4] = 90; d[i * 4 + 1] = 100; d[i * 4 + 2] = 80; d[i * 4 + 3] = -1 }
    }

    private fun fill(d: ByteArray, x0: Int, y0: Int, x1: Int, y1: Int, r: Int, g: Int, b: Int) {
        for (y in y0 until y1) for (x in x0 until x1) {
            val i = (y * w + x) * 4
            d[i] = r.toByte(); d[i + 1] = g.toByte(); d[i + 2] = b.toByte()
        }
    }

    /** شريط صحة البطل فوق المنتصف: 100 بكسل، الجزء الأخضر بنسبة [hp] والباقي داكن. */
    private fun hpBar(d: ByteArray, hp: Float) {
        val x0 = 590; val len = 100; val y0 = 250
        val green = (len * hp).toInt()
        fill(d, x0, y0, x0 + green, y0 + 6, 60, 220, 70)
        fill(d, x0 + green, y0, x0 + len, y0 + 6, 30, 30, 30)
    }

    @Test fun readsFullAndPartialHealth() {
        val a = ScreenAnalyzer()
        for (hp in listOf(1f, 0.6f, 0.3f)) {
            val d = frame(); hpBar(d, hp)
            val read = a.readHp(Frame(w, h, d))!!
            assertEquals("hp=$hp", hp, read, 0.04f)
        }
    }

    @Test fun noBarMeansUnknownHealth() {
        assertNull(ScreenAnalyzer().readHp(Frame(w, h, frame())))
    }

    @Test fun findsNearestEnemyAndIgnoresSelf() {
        val d = frame(); hpBar(d, 1f)
        fill(d, 900, 200, 960, 207, 230, 40, 40)   // عدو قريب يميناً
        fill(d, 300, 120, 360, 127, 230, 40, 40)   // عدو أبعد
        val t = ScreenAnalyzer().analyze(Frame(w, h, d)).enemy
        assertNotNull(t)
        assertTrue("x=${t!!.x}", t.x in 890f..970f)
    }

    @Test fun findsAllyMinions() {
        val d = frame(); hpBar(d, 1f)
        fill(d, 820, 150, 860, 156, 40, 140, 250)
        val a = ScreenAnalyzer().analyze(Frame(w, h, d))
        assertNull(a.enemy)
        assertNotNull(a.ally)
    }

    @Test fun bgraFramesAreSupported() {
        val d = frame()
        // في BGRA يكون الأحمر في البايت الثالث
        fill(d, 900, 200, 960, 207, 40, 40, 230)
        assertNotNull(ScreenAnalyzer().analyze(Frame(w, h, d, bgra = true)).enemy)
    }

    @Test fun detectsBuyIcon() {
        val d = frame()
        fill(d, 40, 220, 110, 290, 240, 190, 40)
        assertNotNull(ScreenAnalyzer().findBuyIcon(Frame(w, h, d)))
    }
}
