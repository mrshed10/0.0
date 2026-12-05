package com.lanlink.mobile.net

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.UnknownHostException

class LinkErrorTest {
    @Test fun mapsAndroidSocketErrors() {
        assertEquals(LinkError.Refused, LinkError.from(ConnectException("failed to connect to /192.168.1.20 (port 8765): isConnected failed: ECONNREFUSED (Connection refused)")))
        assertEquals(LinkError.Unreachable, LinkError.from(ConnectException("isConnected failed: EHOSTUNREACH (No route to host)")))
        assertEquals(LinkError.Unreachable, LinkError.from(NoRouteToHostException("x")))
        assertEquals(LinkError.Timeout, LinkError.from(SocketTimeoutException("failed to connect after 3000ms")))
        assertEquals(LinkError.Interrupted, LinkError.from(SocketException("Connection reset")))
        assertEquals(LinkError.BadAddress, LinkError.from(UnknownHostException("bad")))
    }

    @Test fun passesThroughLinkException() {
        assertEquals(LinkError.NotLanLink, LinkError.from(LinkException(LinkError.NotLanLink)))
    }

    @Test fun mapsHttpErrors() {
        assertEquals(LinkError.Unauthorized, LinkError.fromHttp(401, "UNAUTHORIZED", "x"))
        assertEquals(LinkError.BadPairCode, LinkError.fromHttp(403, "BAD_PAIR_CODE", "x"))
        val s = LinkError.fromHttp(422, "CHECKSUM_MISMATCH", "تالف")
        assertTrue(s is LinkError.Server && s.code == "CHECKSUM_MISMATCH")
        assertFalse(s.retryable)
        assertTrue(LinkError.fromHttp(500, "INTERNAL", "x").retryable)
        assertEquals(LinkError.NotLanLink, LinkError.fromHttp(404, null, null))
    }

    @Test fun retryPolicy() {
        assertTrue(LinkError.Timeout.retryable)
        assertTrue(LinkError.Refused.retryable)
        assertFalse(LinkError.Unauthorized.retryable)
        assertFalse(LinkError.BadPairCode.retryable)
    }
}
