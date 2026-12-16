package com.mobabot.root

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class GeteventParserTest {
    private val sample = """
add device 1: /dev/input/event1
  name:     "gpio-keys"
  events:
    KEY (0001): 0072  0073  0074
add device 2: /dev/input/event2
  name:     "fts_ts"
  events:
    KEY (0001): 014a
    ABS (0003): 002f  : value 0, min 0, max 9, fuzz 0, flat 0, resolution 0
                0030  : value 0, min 0, max 255, fuzz 0, flat 0, resolution 0
                0035  : value 0, min 0, max 1079, fuzz 0, flat 0, resolution 0
                0036  : value 0, min 0, max 2339, fuzz 0, flat 0, resolution 0
                0039  : value 0, min 0, max 65535, fuzz 0, flat 0, resolution 0
  input props:
    INPUT_PROP_DIRECT
""".trimIndent()

    @Test fun picksMultitouchScreen() {
        val d = TouchInjector.parseGetevent(sample)!!
        assertEquals("/dev/input/event2", d.path)
        assertEquals(1079, d.maxX)
        assertEquals(2339, d.maxY)
        assertEquals(9, d.maxSlot)
        assertTrue(d.hasTouchMajor)
        assertTrue(!d.hasPressure)
    }
}
