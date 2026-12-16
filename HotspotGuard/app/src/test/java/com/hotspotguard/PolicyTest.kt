package com.hotspotguard

import com.hotspotguard.core.DomainFilter
import com.hotspotguard.core.FirewallManager
import com.hotspotguard.core.FwPolicy
import com.hotspotguard.core.FwTarget
import com.hotspotguard.core.Net
import com.hotspotguard.data.Access
import com.hotspotguard.data.Device
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PolicyTest {
    private val a = FwTarget("02:00:00:00:00:0a", "192.168.43.10", listOf("2001:db8::a"))
    private val b = FwTarget("02:00:00:00:00:0b", "192.168.43.11", listOf("2001:db8::b"))

    @Test fun v4RulesOrderDropBeforeReturnAndCatchAllLast() {
        val r = FirewallManager.buildV4(FwPolicy("wlan0", true, blocked = listOf(b), allowed = listOf(a)), mac = true)
        assertEquals(
            listOf(
                "-i wlan0 -m mac --mac-source 02:00:00:00:00:0b -j DROP",
                "-i wlan0 -m mac --mac-source 02:00:00:00:00:0a -j RETURN",
                "-o wlan0 -d 192.168.43.10/32 -j RETURN",
                "-i wlan0 -s 192.168.43.11/32 -j DROP",
                "-o wlan0 -d 192.168.43.11/32 -j DROP",
                "-i wlan0 -j DROP",
            ),
            r,
        )
    }

    @Test fun noCatchAllWithoutWhitelist() {
        val r = FirewallManager.buildV4(FwPolicy("wlan0", false, listOf(b), listOf(a)), mac = true)
        assertFalse(r.contains("-i wlan0 -j DROP"))
    }

    @Test fun blockedIpNeverDropsAnApprovedDevicesIp() {
        val stale = b.copy(ipv4 = a.ipv4) // blocked device's old IP now belongs to approved device
        val r = FirewallManager.buildV4(FwPolicy("wlan0", false, listOf(stale), listOf(a)), mac = true)
        assertFalse(r.any { it.contains("192.168.43.10/32 -j DROP") })
    }

    @Test fun withoutMacMatchFallsBackToIp() {
        val r = FirewallManager.buildV4(FwPolicy("wlan0", true, listOf(b), listOf(a)), mac = false)
        assertFalse(r.any { it.contains("-m mac") })
        assertTrue(r.contains("-i wlan0 -s 192.168.43.10/32 -j RETURN"))
    }

    @Test fun v6RulesByMacAndAddress() {
        val r = FirewallManager.buildV6(FwPolicy("wlan0", true, listOf(b), listOf(a)), mac = true)
        assertEquals(
            listOf(
                "-i wlan0 -m mac --mac-source 02:00:00:00:00:0b -j DROP",
                "-i wlan0 -s 2001:db8::b/128 -j DROP",
                "-o wlan0 -d 2001:db8::b/128 -j DROP",
                "-i wlan0 -m mac --mac-source 02:00:00:00:00:0a -j RETURN",
                "-i wlan0 -j DROP",
            ),
            r,
        )
    }

    @Test fun inputChainBlocksDnsAndIpv6ToPhoneOnlyForBlocked() {
        val p = FwPolicy("wlan0", true, blocked = listOf(b), allowed = listOf(a))
        assertEquals(
            listOf(
                "-i wlan0 -m mac --mac-source 02:00:00:00:00:0b -p udp --dport 53 -j DROP",
                "-i wlan0 -m mac --mac-source 02:00:00:00:00:0b -p tcp --dport 53 -j DROP",
                "-i wlan0 -m mac --mac-source 02:00:00:00:00:0a -j RETURN",
                "-i wlan0 -p udp --dport 53 -j DROP",
                "-i wlan0 -p tcp --dport 53 -j DROP",
            ),
            FirewallManager.buildInV4(p, mac = true),
        )
        assertEquals(
            listOf(
                "-i wlan0 -m mac --mac-source 02:00:00:00:00:0b -j DROP",
                "-i wlan0 -m mac --mac-source 02:00:00:00:00:0a -j RETURN",
                "-i wlan0 -j DROP",
            ),
            FirewallManager.buildInV6(p, mac = true),
        )
        // never a blanket IPv6 INPUT drop without MAC matching (would cut approved devices' ND)
        assertTrue(FirewallManager.buildInV6(p, mac = false).isEmpty())
        // DHCP (udp/67) is never touched, so blocked/pending devices stay visible
        assertFalse(FirewallManager.buildInV4(p, true).any { it.contains("67") })
    }

    @Test fun minutesDuration() {
        val before = System.currentTimeMillis()
        val at = com.hotspotguard.ui.expiryFromNow(15, com.hotspotguard.ui.DurationUnit.MINUTES)
        assertTrue(at - before in (15 * 60_000L - 1_000)..(15 * 60_000L + 1_000))
    }

    @Test fun effectiveBlocking() {
        val now = 1_000_000L
        val d = Device(mac = "02:00:00:00:00:01")
        assertFalse(d.isBlocked(whitelistMode = false, now))
        assertTrue(d.isBlocked(whitelistMode = true, now))
        assertTrue(d.copy(access = Access.BLOCKED).isBlocked(false, now))
        assertFalse(d.copy(access = Access.ALLOWED).isBlocked(true, now))
        assertFalse(d.copy(access = Access.ALLOWED, expiresAt = now + 1).isBlocked(true, now))
        assertTrue(d.copy(access = Access.ALLOWED, expiresAt = now).isBlocked(false, now))
    }

    @Test fun validators() {
        assertEquals("aa:bb:cc:dd:ee:ff", Net.normMac("AA:BB:CC:DD:EE:FF"))
        assertNull(Net.normMac("00:00:00:00:00:00"))
        assertNull(Net.normMac("aa:bb:cc:dd:ee:ff; reboot"))
        assertTrue(Net.isV4("192.168.43.1"))
        assertFalse(Net.isV4("192.168.43.256"))
        assertFalse(Net.isV4("1.2.3.4 && rm"))
        assertTrue(Net.isGlobalV6("2001:db8::1"))
        assertFalse(Net.isGlobalV6("fe80::1"))
        assertFalse(Net.isV6("2001:db8::1;id"))
    }

    @Test fun domainFilter() {
        assertTrue(DomainFilter.accept("www.youtube.com"))
        assertFalse(DomainFilter.accept("printer.local"))
        assertFalse(DomainFilter.accept("1.0.168.192.in-addr.arpa"))
        assertFalse(DomainFilter.accept("router"))
        assertFalse(DomainFilter.accept("_dns-sd._udp.example.com"))
        assertFalse(DomainFilter.accept("10.0.0.1"))
    }
}
