package com.lanlink.mobile.net

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class NetUtilsTest {
    @Test fun parsesAndFormatsIpv4() {
        val v = NetUtils.parseIpv4("192.168.1.20")!!
        assertEquals("192.168.1.20", NetUtils.formatIpv4(v))
        assertNull(NetUtils.parseIpv4("192.168.1"))
        assertNull(NetUtils.parseIpv4("192.168.1.256"))
        assertNull(NetUtils.parseIpv4("a.b.c.d"))
        assertNull(NetUtils.parseIpv4(""))
    }

    @Test fun detectsSameAndDifferentSubnet() {
        assertEquals(true, NetUtils.sameSubnet("192.168.1.5", 24, "192.168.1.20"))
        assertEquals(false, NetUtils.sameSubnet("192.168.1.5", 24, "192.168.0.20"))
        assertEquals(true, NetUtils.sameSubnet("10.0.3.5", 16, "10.0.200.1"))
        assertNull(NetUtils.sameSubnet(null, 24, "192.168.1.20"))
    }

    @Test fun broadcastAddress() {
        assertEquals("192.168.1.255", NetUtils.broadcastAddress("192.168.1.77", 24))
        assertEquals("10.0.255.255", NetUtils.broadcastAddress("10.0.3.5", 16))
    }

    @Test fun scanCandidatesCoverSlash24WithoutSelf() {
        val c = NetUtils.scanCandidates("192.168.1.77")
        assertEquals(253, c.size)
        assertFalse("192.168.1.77" in c)
        assertTrue("192.168.1.1" in c && "192.168.1.254" in c)
    }

    @Test fun backoffGrowsAndCaps() {
        assertEquals(listOf(1000L, 2000L, 4000L, 8000L, 10000L, 10000L), (1..6).map(NetUtils::backoffMillis))
    }

    @Test fun privateRanges() {
        assertTrue(NetUtils.isPrivate("192.168.0.1"))
        assertTrue(NetUtils.isPrivate("172.20.1.1"))
        assertFalse(NetUtils.isPrivate("8.8.8.8"))
    }

    @Test fun ports() {
        assertTrue(NetUtils.isValidPort(8765))
        assertFalse(NetUtils.isValidPort(0))
        assertFalse(NetUtils.isValidPort(70000))
        assertFalse(NetUtils.isValidPort(null))
    }
}
