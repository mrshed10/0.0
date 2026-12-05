package com.lanlink.mobile.net

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DiagnosticsTest {
    private val base = DiagInput(
        wifi = true, cellularOnly = false, phoneIp = "192.168.9.40", prefix = 24, hostIp = "192.168.9.15", port = 8765,
        gatewayReachable = true, udpReplyFrom = emptyList(), udpReplySameServer = null, tcp = TcpResult.TIMEOUT, authOk = null,
    )

    private fun verdict(i: DiagInput) = Diagnostics.conclude(i).verdict

    @Test fun healthy() {
        val d = Diagnostics.conclude(base.copy(tcp = TcpResult.OK, authOk = true))
        assertTrue(d.healthy)
    }

    @Test fun firewallWhenUdpWorksButTcpDoesNot() {
        val v = verdict(base.copy(udpReplyFrom = listOf("192.168.9.15"), udpReplySameServer = "192.168.9.15"))
        assertTrue(v, "جدار الحماية" in v)
    }

    @Test fun programClosedWhenRefused() {
        assertTrue("مغلق" in verdict(base.copy(tcp = TcpResult.REFUSED)))
    }

    @Test fun differentNetworkWhenSubnetsDiffer() {
        assertTrue("شبكتين مختلفتين" in verdict(base.copy(hostIp = "169.254.12.7")))
        assertTrue("شبكتين مختلفتين" in verdict(base.copy(hostIp = "192.168.56.1")))
    }

    @Test fun apIsolationWhenNothingAnswers() {
        val d = Diagnostics.conclude(base)
        assertTrue("لا يرد" in d.verdict)
        assertTrue(d.fixes.any { "AP Isolation" in it })
        assertTrue(d.fixes.any { "USB" in it })
    }

    @Test fun ipChanged() {
        val d = Diagnostics.conclude(base.copy(udpReplyFrom = listOf("192.168.9.22"), udpReplySameServer = "192.168.9.22"))
        assertTrue("تغيّر" in d.verdict)
        assertFalse(d.healthy)
    }

    @Test fun notOnWifi() {
        assertTrue("Wi-Fi" in verdict(base.copy(wifi = false, cellularOnly = true)))
    }

    @Test fun revokedPairing() {
        assertTrue("أُلغي" in verdict(base.copy(tcp = TcpResult.OK, authOk = false)))
    }
}
