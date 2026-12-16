package com.routerremote.web

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.net.InetAddress

class AccessPolicyTest {
    private fun ip(s: String) = InetAddress.getByName(s)
    private val names = mapOf("100.101.1.2" to "tun0", "100.70.0.9" to "rmnet_data0", "192.168.43.1" to "wlan1")
    private val lookup: (InetAddress) -> String? = { names[it.hostAddress] }

    @Test fun localNetworksAllowed() {
        for (r in listOf("127.0.0.1", "192.168.43.20", "10.0.0.5", "172.20.1.1", "169.254.3.3", "::1", "fe80::1")) {
            assertTrue(r, AccessPolicy.isAllowed(ip(r), ip("192.168.43.1"), lookup))
        }
    }

    @Test fun publicAddressesBlocked() {
        for (r in listOf("8.8.8.8", "1.1.1.1", "2001:4860:4860::8888", "172.32.0.1", "100.128.0.1")) {
            assertFalse(r, AccessPolicy.isAllowed(ip(r), ip("100.70.0.9"), lookup))
        }
    }

    @Test fun tailscaleAllowedOnlyViaTun() {
        assertTrue(AccessPolicy.isAllowed(ip("100.64.5.5"), ip("100.101.1.2"), lookup))
        // Same CGNAT range arriving on the cellular interface (carrier CGNAT) must be rejected.
        assertFalse(AccessPolicy.isAllowed(ip("100.64.5.5"), ip("100.70.0.9"), lookup))
        assertFalse(AccessPolicy.isAllowed(ip("100.64.5.5"), ip("192.168.43.1"), lookup))
    }

    @Test fun tailscaleIpv6() {
        assertTrue(AccessPolicy.isAllowed(ip("fd7a:115c:a1e0::1"), ip("fd7a:115c:a1e0::2"), { "tun0" }))
        assertFalse(AccessPolicy.isAllowed(ip("fd7a:115c:a1e0::1"), ip("fd7a:115c:a1e0::2"), { "rmnet_data1" }))
    }

    @Test fun ipv4MappedIsUnmapped() {
        assertTrue(AccessPolicy.isAllowed(InetAddress.getByAddress(byteArrayOf(0,0,0,0,0,0,0,0,0,0,-1,-1,192.toByte(),168.toByte(),1,9)), null, lookup))
        assertFalse(AccessPolicy.isAllowed(InetAddress.getByAddress(byteArrayOf(0,0,0,0,0,0,0,0,0,0,-1,-1,8,8,8,8)), null, lookup))
    }
}
