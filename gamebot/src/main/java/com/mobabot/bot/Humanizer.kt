package com.mobabot.bot

import kotlinx.coroutines.delay
import kotlin.random.Random

/** عشوائية بسيطة لتبدو اللمسات طبيعية: انحراف ±10 بكسل وتأخير 50–150 ملي ثانية. */
object Humanizer {
    const val JITTER_PX = 10f

    fun jitter(v: Float): Float = v + Random.nextFloat() * 2 * JITTER_PX - JITTER_PX

    fun gapMs(): Long = Random.nextLong(50, 151)

    suspend fun pause() = delay(gapMs())

    /** مدة بقاء الإصبع على الزر في النقرة الواحدة. */
    fun holdMs(): Long = Random.nextLong(40, 95)
}
