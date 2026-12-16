package com.routerremote.web

import java.net.Inet4Address
import java.net.Inet6Address
import java.net.InetAddress
import java.net.NetworkInterface

/**
 * "Local + Tailscale only" filter, applied to every accepted connection.
 *
 * Allowed: loopback, RFC1918 (hotspot/LAN), link-local, IPv6 ULA (incl. Tailscale fd7a:115c:a1e0::/48)
 * and Tailscale CGNAT 100.64.0.0/10. Because mobile carriers also hand out 100.64.0.0/10 addresses,
 * a 100.64/10 peer is only accepted when the connection arrived on a 100.64/10 address of a
 * non-cellular interface (i.e. the Tailscale tun), never on rmnet/ccmni.
 */
object AccessPolicy {
    fun isAllowed(remote: InetAddress, local: InetAddress?, ifaceName: (InetAddress) -> String? = ::ifaceOf): Boolean {
        val r = unmap(remote)
        val l = local?.let { unmap(it) }
        if (r.isLoopbackAddress) return true
        if (r is Inet4Address) {
            if (r.isSiteLocalAddress || r.isLinkLocalAddress) return true
            if (isCgnat(r)) {
                if (l == null || l !is Inet4Address || !isCgnat(l)) return false
                val name = ifaceName(l) ?: return false
                return !isCellular(name)
            }
            return false
        }
        if (r is Inet6Address) {
            if (r.isLinkLocalAddress || r.isSiteLocalAddress) return true
            val b0 = r.address[0].toInt() and 0xff
            if (b0 and 0xfe == 0xfc) { // ULA fc00::/7 — Tailscale uses fd7a:115c:a1e0::/48
                val name = l?.let { ifaceName(it) }
                return name == null || !isCellular(name)
            }
        }
        return false
    }

    fun isCgnat(a: Inet4Address): Boolean {
        val b = a.address
        return (b[0].toInt() and 0xff) == 100 && (b[1].toInt() and 0xc0) == 64
    }

    fun isCellular(iface: String) = iface.startsWith("rmnet") || iface.startsWith("ccmni") ||
        iface.startsWith("seth") || iface.startsWith("v4-rmnet") || iface.startsWith("clat")

    /** IPv4-mapped IPv6 (::ffff:a.b.c.d) → IPv4. */
    fun unmap(a: InetAddress): InetAddress {
        if (a is Inet6Address) {
            val b = a.address
            val mapped = (0 until 10).all { b[it].toInt() == 0 } && b[10].toInt() == -1 && b[11].toInt() == -1
            if (mapped) return InetAddress.getByAddress(b.copyOfRange(12, 16))
        }
        return a
    }

    private fun ifaceOf(a: InetAddress): String? = try { NetworkInterface.getByInetAddress(a)?.name } catch (_: Throwable) { null }
}
