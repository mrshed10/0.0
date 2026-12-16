package com.mobabot.bot

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StuckDetectorTest {
    private val still = FloatArray(192) { 100f }
    private val moved = FloatArray(192) { if (it % 2 == 0) 60f else 140f }

    @Test fun stuckWhenJoystickHeldAndViewStatic() {
        val s = StuckDetector()
        assertFalse(s.update(0, still, true))
        assertFalse(s.update(1000, still, true))
        assertTrue(s.update(2100, still, true))
    }

    @Test fun notStuckWhenCameraMoves() {
        val s = StuckDetector()
        s.update(0, still, true)
        assertFalse(s.update(2100, moved, true))
    }

    @Test fun notStuckWhenStandingStill() {
        val s = StuckDetector()
        s.update(0, still, false)
        assertFalse(s.update(2100, still, false))
    }
}
