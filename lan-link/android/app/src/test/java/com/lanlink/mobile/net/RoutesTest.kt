package com.lanlink.mobile.net

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RoutesTest {
    @Test fun parsesQrLink() {
        val l = PairLink.parse("lanlink://pair?v=1&h=192.168.9.15&p=8765&c=482913&id=ab12cd34ef56&alt=192.168.137.1,10.0.0.5&n=LAPTOP%20AHMED")!!
        assertEquals("192.168.9.15", l.host)
        assertEquals(8765, l.port)
        assertEquals("482913", l.code)
        assertEquals("ab12cd34ef56", l.serverId)
        assertEquals(listOf("192.168.9.15", "192.168.137.1", "10.0.0.5"), l.allHosts)
        assertEquals("LAPTOP AHMED", l.name)
    }

    @Test fun rejectsBadLinks() {
        assertNull(PairLink.parse("https://example.com"))
        assertNull(PairLink.parse("lanlink://pair?h=999.1.1.1&c=123456"))
        assertNull(PairLink.parse("lanlink://pair?h=192.168.1.2&c=12"))
        assertEquals(8765, PairLink.parse("lanlink://pair?h=192.168.1.2&c=123456")!!.port)
    }

    @Test fun autoModeTriesWifiThenUsbThenBluetooth() {
        val s = Saved("t", "PC", 8765, listOf("192.168.9.15", "192.168.137.1"), "id", ConnMode.AUTO, "AA:BB", "PC")
        assertEquals(
            listOf(Route.Lan("192.168.9.15", 8765), Route.Lan("192.168.137.1", 8765), Route.Usb(8765), Route.Bluetooth("AA:BB", "PC")),
            s.candidateRoutes(),
        )
        assertEquals(listOf(Route.Usb(8765)), s.copy(mode = ConnMode.USB).candidateRoutes())
        assertEquals(listOf(Route.Bluetooth("AA:BB", "PC")), s.copy(mode = ConnMode.BLUETOOTH).candidateRoutes())
    }

    @Test fun goodHostMovesFirst() {
        val s = Saved("t", "PC", 8765, listOf("192.168.1.5", "192.168.1.9"))
        assertEquals(listOf("192.168.1.9", "192.168.1.5"), s.withGoodHost("192.168.1.9").hosts)
        assertEquals(listOf("192.168.1.7", "192.168.1.5", "192.168.1.9"), s.withGoodHost("192.168.1.7").hosts)
    }

    @Test fun usbErrorsAreExplained() {
        assertEquals(LinkError.UsbNotReady, LinkError.Refused.forRoute(Route.Usb(8765)))
        assertEquals(LinkError.Refused, LinkError.Refused.forRoute(Route.Lan("192.168.1.2", 8765)))
    }

    @Test fun scanRange() {
        assertEquals("192.168.9.1 – 192.168.9.254", NetUtils.scanRangeLabel("192.168.9.77"))
    }
}
