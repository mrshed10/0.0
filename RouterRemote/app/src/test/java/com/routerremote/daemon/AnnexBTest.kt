package com.routerremote.daemon

import com.routerremote.shared.Proto
import org.junit.Assert.assertEquals
import org.junit.Test

class AnnexBTest {
    @Test fun splitsConfigAndFrames() {
        val sc = byteArrayOf(0, 0, 0, 1)
        val stream = sc + byteArrayOf(9, 0x10) + // AUD
            sc + byteArrayOf(0x67, 0x42, 0, 0x1f) + sc + byteArrayOf(0x68, 1) + // SPS, PPS
            sc + byteArrayOf(0x65, 1, 2, 3) + // IDR
            sc + byteArrayOf(0x41, 4, 5) + // P
            sc + byteArrayOf(0x41, 6) // last P stays buffered until the next start code
        val out = ArrayList<Pair<Int, Int>>()
        val s = AnnexBSplitter { flags, _, len -> out += flags to len }
        // Feed in small chunks to exercise buffering.
        stream.toList().chunked(3).forEach { c -> s.feed(c.toByteArray(), c.size) }
        assertEquals(listOf(Proto.FLAG_CONFIG to 14, Proto.FLAG_KEY to 8, 0 to 7), out)
    }

    @Test fun videoSize() {
        assertEquals(720 to 1600, VideoStreamer.computeSize(1080, 2400, 1600))
        assertEquals(1080 to 2400, VideoStreamer.computeSize(1080, 2400, Int.MAX_VALUE))
        assertEquals(1280 to 576, VideoStreamer.computeSize(2400, 1080, 1280))
    }
}
