package com.hotspotguard

import com.hotspotguard.core.DomainFilter
import com.hotspotguard.core.FirewallManager
import com.hotspotguard.core.FwPolicy
import com.hotspotguard.core.FwTarget
import com.hotspotguard.core.HotspotScanner
import com.hotspotguard.core.TetherDetector
import com.hotspotguard.core.Net
import com.hotspotguard.data.Access
import com.hotspotguard.data.Device
import com.hotspotguard.data.GuardSettings
import com.hotspotguard.data.LinkState
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PolicyTest {
    private val a = FwTarget("02:00:00:00:00:0a", "192.168.43.10", listOf("2001:db8::a"))
    private val b = FwTarget("02:00:00:00:00:0b", "192.168.43.11", listOf("2001:db8::b"))

    @Test fun v4RulesOrderDropBeforeReturnAndCatchAllLast() {
        val r = FirewallManager.buildV4(FwPolicy(listOf("wlan0"), true, blocked = listOf(b), allowed = listOf(a)), mac = true)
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
        val r = FirewallManager.buildV4(FwPolicy(listOf("wlan0"), false, listOf(b), listOf(a)), mac = true)
        assertFalse(r.contains("-i wlan0 -j DROP"))
    }

    @Test fun blockedIpNeverDropsAnApprovedDevicesIp() {
        val stale = b.copy(ipv4 = a.ipv4) // blocked device's old IP now belongs to approved device
        val r = FirewallManager.buildV4(FwPolicy(listOf("wlan0"), false, listOf(stale), listOf(a)), mac = true)
        assertFalse(r.any { it.contains("192.168.43.10/32 -j DROP") })
    }

    @Test fun withoutMacMatchFallsBackToIp() {
        val r = FirewallManager.buildV4(FwPolicy(listOf("wlan0"), true, listOf(b), listOf(a)), mac = false)
        assertFalse(r.any { it.contains("-m mac") })
        assertTrue(r.contains("-i wlan0 -s 192.168.43.10/32 -j RETURN"))
    }

    @Test fun v6RulesByMacAndAddress() {
        val r = FirewallManager.buildV6(FwPolicy(listOf("wlan0"), true, listOf(b), listOf(a)), mac = true)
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
        val p = FwPolicy(listOf("wlan0"), true, blocked = listOf(b), allowed = listOf(a))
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

    @Test fun multiIfaceRulesForEveryInterfaceAndJumpOrder() {
        val p = FwPolicy(listOf("wlan0", "eth0"), true, listOf(b), listOf(a))
        val r = FirewallManager.buildV4(p, mac = true)
        val single = FirewallManager.buildV4(p.copy(ifaces = listOf("wlan0")), mac = true)
        assertEquals(single, r.take(single.size))
        assertEquals(single.map { it.replace("wlan0", "eth0") }, r.drop(single.size))
        assertTrue("-i eth0 -m mac --mac-source ${b.mac} -j DROP" in r)
        assertTrue("-o eth0 -d 192.168.43.11/32 -j DROP" in r)
        assertEquals("-i eth0 -j DROP", r.last())
        assertTrue("-i eth0 -m mac --mac-source ${b.mac} -j DROP" in FirewallManager.buildV6(p, true))
        assertTrue("-i eth0 -j DROP" in FirewallManager.buildInV6(p, true))
        assertEquals(
            listOf("-A FORWARD -i wlan0 -j HOTSPOT_GUARD", "-A FORWARD -o wlan0 -j HOTSPOT_GUARD",
                "-A FORWARD -i eth0 -j HOTSPOT_GUARD", "-A FORWARD -o eth0 -j HOTSPOT_GUARD"),
            FirewallManager.expectedForward(p.ifaces),
        )
        assertTrue(FirewallManager.buildV4(p.copy(ifaces = emptyList()), true).isEmpty())
    }

    @Test fun tetherDetectionFindsEthernetAndSkipsUpstream() {
        val out = """
            @@DUMPSYS
                eth0 - TetheredState - lastError = 0
                wlan0 - AvailableState - lastError = 0
                rmnet_data2 - TetheredState - lastError = 0
            @@TETHERCTRL
            -A tetherctrl_FORWARD -i eth0 -o rmnet_data2 -m state --state INVALID -j DROP
            -A tetherctrl_FORWARD -i usb0 -o wlan0 -m state --state INVALID -j DROP
            @@RULES
            18000:	from all iif enx00e04c680001 lookup rmnet_data2
            20000:	from all iif ap0 lookup local_network
            21000:	from all iif lo oif wlan0 lookup wlan0
            @@OPER
            eth0 up
            usb0 up
            wlan0 up
            enx00e04c680001 unknown
            ap0 up
            rmnet_data2 up
            lo unknown
            @@END
        """.trimIndent()
        // wlan0 is the upstream of usb0 here (Wi-Fi client), so it must not be guarded
        assertEquals(listOf("eth0", "enx00e04c680001", "usb0"), TetherDetector.parse(out))
        assertEquals(emptyList<String>(), TetherDetector.parse("@@DUMPSYS\n    eth0 - TetheredState\n@@OPER\neth0 down\n@@END"))
        assertEquals(listOf("wlan0"), TetherDetector.parse("@@DUMPSYS\n    wlan0 - TetheredState - lastError = 0\n@@OPER\nwlan0 up\n@@END"))
        assertEquals("الاتصال عبر الإيثرنت eth0 نشط", TetherDetector.label("eth0"))
        assertEquals("لا توجد واجهة مشاركة نشطة", TetherDetector.statusText(emptyList()))
        assertFalse(TetherDetector.valid("rmnet_data0"))
        assertFalse(TetherDetector.valid("dummy0"))
    }

    @Test fun scannerParsesSeveralInterfaces() {
        val out = """
            @@OPER
            wlan0 down
            eth0 up
            @@ARP
            IP address       HW type     Flags       HW address            Mask     Device
            192.168.43.10    0x1         0x2         02:00:00:00:00:0a     *        wlan0
            10.40.1.20       0x1         0x2         02:00:00:00:00:0d     *        eth0
            10.40.1.21       0x1         0x0         02:00:00:00:00:0e     *        eth0
            10.0.0.9         0x1         0x2         02:00:00:00:00:0f     *        rmnet_data2
            @@N4 wlan0
            @@N6 wlan0
            @@N4 eth0
            10.40.1.20 lladdr 02:00:00:00:00:0d REACHABLE
            @@N6 eth0
            fe80::d lladdr 02:00:00:00:00:0d STALE
            2001:db8::d lladdr 02:00:00:00:00:0d REACHABLE
            2001:db8::99 lladdr 02:00:00:00:00:99 REACHABLE
            @@LEASES
            @@END
        """.trimIndent()
        val r = HotspotScanner.parse(out, listOf("wlan0", "eth0"))
        assertEquals(listOf("eth0"), r.upIfaces)
        assertTrue(r.ifaceUp)
        assertEquals("eth0", r.clients["02:00:00:00:00:0d"]?.iface)
        assertEquals("wlan0", r.clients["02:00:00:00:00:0a"]?.iface)
        assertEquals(LinkState.STALE, r.clients["02:00:00:00:00:0e"]?.linkState)
        assertNull(r.clients["02:00:00:00:00:0f"])
        assertEquals(listOf("2001:db8::d"), r.ipv6["02:00:00:00:00:0d"])
        assertEquals("eth0", r.ipv6Iface["02:00:00:00:00:99"])
    }

    @Test fun manualInterfaceList() {
        assertEquals(listOf("wlan0", "eth0"), GuardSettings.parseIfaces("wlan0, eth0,wlan0"))
        assertEquals(listOf("eth0", "rm"), GuardSettings.parseIfaces("eth0;rm -rf $(reboot)"))
    }
}
