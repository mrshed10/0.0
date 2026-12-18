package com.tgstickers.wa

import com.tgstickers.wa.whatsapp.PackSplitter
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PackSplitterTest {
    @Test fun emptyGivesNoPacks() = assertEquals(0, PackSplitter.split(emptyList<Int>()).size)

    @Test fun belowMinimumGivesNoPacks() {
        assertEquals(0, PackSplitter.split(listOf(1, 2)).size)
        assertEquals(listOf(listOf(1, 2, 3)), PackSplitter.split(listOf(1, 2, 3)))
    }

    @Test fun exactlyThirtyIsOnePack() = assertEquals(listOf(30), PackSplitter.split((1..30).toList()).map { it.size })

    @Test fun thirtyOneSplitsEvenly() = assertEquals(listOf(16, 15), PackSplitter.split((1..31).toList()).map { it.size })

    @Test fun allSizesRespectLimitsAndKeepOrder() {
        for (n in 3..400) {
            val items = (1..n).toList()
            val packs = PackSplitter.split(items)
            assertTrue("n=$n", packs.all { it.size in 3..30 })
            assertEquals(items, packs.flatten())
        }
    }
}
