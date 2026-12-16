package com.hotspotguard.core

import com.hotspotguard.data.LinkState
import com.hotspotguard.root.RootShell

/** Strict validators: everything interpolated into a root shell command passes through these. */
object Net {
    private val MAC_RE = Regex("^([0-9a-f]{2}:){5}[0-9a-f]{2}$")
    private val V4_RE = Regex("^((25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)\\.){3}(25[0-5]|2[0-4]\\d|1\\d\\d|[1-9]?\\d)$")
    private val V6_RE = Regex("^[0-9a-f:]{2,39}$")

    fun normMac(s: String): String? = s.trim().lowercase().takeIf { MAC_RE.matches(it) && it != "00:00:00:00:00:00" }
    fun isV4(s: String) = V4_RE.matches(s)
    fun isV6(s: String) = s.contains(':') && V6_RE.matches(s)
    fun isGlobalV6(s: String) = isV6(s) && !s.startsWith("fe80") && !s.startsWith("ff")
}

data class ScannedClient(val mac: String, val ip: String, val linkState: Int)

data class ScanResult(
    val ifaceUp: Boolean,
    /** By MAC: IPv4 neighbours on the hotspot interface from /proc/net/arp. */
    val clients: Map<String, ScannedClient>,
    /** By MAC: global IPv6 addresses from the neighbour table. */
    val ipv6: Map<String, List<String>>,
    /**
     * By MAC: every IPv6 neighbour entry in a usable state (incl. link-local). These are what
     * tethering offload keys on; blocked clients' entries get purged.
     */
    /** By MAC: hostname from a dnsmasq-style lease file if one exists. */
    val leaseHostnames: Map<String, String>,
    val ok: Boolean,
    val ipv6Neigh: Map<String, List<String>> = emptyMap(),
)

/** Reads ARP / neighbour / lease state for the hotspot interface in one batched root call. */
object HotspotScanner {
    private val LEASE_FILES = listOf(
        "/data/misc/apexdata/com.android.tethering/dnsmasq.leases",
        "/data/misc/dhcp/dnsmasq.leases",
        "/data/misc/net/dnsmasq.leases",
        "/data/vendor/wifi/hostapd/dnsmasq.leases",
    )

    suspend fun isUp(iface: String): Boolean {
        val o = RootShell.run("cat /sys/class/net/$iface/operstate 2>/dev/null").out.trim()
        return o == "up" || o == "unknown"
    }

    suspend fun scan(iface: String): ScanResult {
        val leases = LEASE_FILES.joinToString(" ")
        val r = RootShell.run(
            """
            echo '@@OPER'; cat /sys/class/net/$iface/operstate 2>/dev/null
            echo '@@ARP'; cat /proc/net/arp
            echo '@@N4'; ip -4 neigh show dev $iface 2>/dev/null
            echo '@@N6'; ip -6 neigh show dev $iface 2>/dev/null
            echo '@@LEASES'; for f in $leases; do [ -f "${'$'}f" ] && cat "${'$'}f"; done
            echo '@@END'
            """.trimIndent()
        )
        if (!r.out.contains("@@END")) return ScanResult(false, emptyMap(), emptyMap(), emptyMap(), ok = false)

        val sections = HashMap<String, MutableList<String>>()
        var cur = ""
        for (line in r.out.lines()) {
            if (line.startsWith("@@")) { cur = line.removePrefix("@@").trim(); continue }
            sections.getOrPut(cur) { mutableListOf() }.add(line)
        }
        val oper = sections["OPER"].orEmpty().firstOrNull()?.trim().orEmpty()
        // "unknown" is reported by some Wi-Fi drivers while the AP is up.
        val ifaceUp = oper == "up" || oper == "unknown"

        // ip -4 neigh: "192.168.1.5 lladdr aa:bb:.. REACHABLE" / "192.168.1.9 FAILED"
        val n4State = HashMap<String, String>()
        for (l in sections["N4"].orEmpty()) {
            val p = l.trim().split(Regex("\\s+"))
            if (p.size >= 2 && Net.isV4(p[0])) n4State[p[0]] = p.last()
        }

        val clients = HashMap<String, ScannedClient>()
        for (l in sections["ARP"].orEmpty()) {
            // IP address  HW type  Flags  HW address  Mask  Device
            val p = l.trim().split(Regex("\\s+"))
            if (p.size < 6 || p[5] != iface || !Net.isV4(p[0])) continue
            val mac = Net.normMac(p[3]) ?: continue
            val flags = p[2].removePrefix("0x").toIntOrNull(16) ?: 0
            val neigh = n4State[p[0]]
            val state = when {
                flags and 0x2 == 0 -> LinkState.STALE
                neigh == "FAILED" || neigh == "INCOMPLETE" -> LinkState.STALE
                else -> LinkState.ACTIVE
            }
            val prev = clients[mac]
            if (prev == null || state > prev.linkState) clients[mac] = ScannedClient(mac, p[0], state)
        }

        val v6 = HashMap<String, MutableList<String>>()
        val v6All = HashMap<String, MutableList<String>>()
        for (l in sections["N6"].orEmpty()) {
            val p = l.trim().split(Regex("\\s+"))
            val i = p.indexOf("lladdr")
            if (i < 0 || i + 1 >= p.size) continue
            val addr = p[0].lowercase()
            val mac = Net.normMac(p[i + 1]) ?: continue
            if (p.last() == "FAILED" || p.last() == "INCOMPLETE" || !Net.isV6(addr)) continue
            v6All.getOrPut(mac) { mutableListOf() }.add(addr)
            if (Net.isGlobalV6(addr)) v6.getOrPut(mac) { mutableListOf() }.add(addr)
        }

        val hosts = HashMap<String, String>()
        for (l in sections["LEASES"].orEmpty()) {
            // dnsmasq: <expiry> <mac> <ip> <hostname> <client-id>
            val p = l.trim().split(Regex("\\s+"))
            if (p.size < 4) continue
            val mac = Net.normMac(p[1]) ?: continue
            if (p[3] != "*") hosts[mac] = p[3].take(64)
        }
        return ScanResult(ifaceUp, clients, v6, hosts, ok = true, ipv6Neigh = v6All)
    }
}
