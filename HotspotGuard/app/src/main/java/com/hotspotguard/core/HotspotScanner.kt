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

data class ScannedClient(val mac: String, val ip: String, val linkState: Int, val iface: String = "")

data class ScanResult(
    /** At least one of the scanned interfaces is up. */
    val ifaceUp: Boolean,
    /** By MAC: IPv4 neighbours on the tethering interfaces from /proc/net/arp. */
    val clients: Map<String, ScannedClient>,
    /** By MAC: global IPv6 addresses from the neighbour table. */
    val ipv6: Map<String, List<String>>,
    /** By MAC: hostname from a dnsmasq-style lease file if one exists. */
    val leaseHostnames: Map<String, String>,
    val ok: Boolean,
    /**
     * By MAC: every IPv6 neighbour entry in a usable state (incl. link-local). These are what
     * tethering offload keys on; blocked clients' entries get purged.
     */
    val ipv6Neigh: Map<String, List<String>> = emptyMap(),
    /** The scanned interfaces that are currently up. */
    val upIfaces: List<String> = emptyList(),
    /** By MAC: interface of IPv6-only neighbours. */
    val ipv6Iface: Map<String, String> = emptyMap(),
)

/** Kind of downstream (client-facing) tethering interface, for labels. */
enum class IfaceKind { WIFI, ETHERNET, USB, BLUETOOTH, OTHER }

/**
 * Finds the interfaces Android is currently tethering on (Wi-Fi hotspot, Ethernet over a USB-C
 * adapter, USB, Bluetooth...). Read-only. Sources, unioned:
 *  1. `dumpsys tethering`        "eth0 - TetheredState - lastError = 0"
 *  2. tetherctrl_FORWARD          "-A tetherctrl_FORWARD -i eth0 -o rmnet_data2 ... INVALID -j DROP"
 *  3. netd's tethering ip rules   "18000: from all iif eth0 lookup rmnet_data2"
 * Upstream interfaces (the `-o` of tetherctrl rules, the `lookup` table) are never returned, so a
 * Wi-Fi/Ethernet *client* connection is not mistaken for a downstream network. Mobile data, VPN,
 * loopback and virtual interfaces are always excluded.
 */
object TetherDetector {
    val EXCLUDE = Regex(
        "^(rmnet|r_rmnet|rev_rmnet|ccmni|lo$|dummy|ifb|tun|ipsec|v4-|sit|ip6tnl|ip_vti|ip6_vti|ip6gre|gre|erspan|" +
            "teql|nlmon|bond|veth|ppp|clat|seth|hwsim|wigig)"
    )
    private val DUMPSYS_RE = Regex("^\\s*(\\S+) - (TetheredState|LocalHotspotState)\\b")
    private val RULE_RE = Regex("\\biif (\\S+) lookup (\\S+)")

    fun kind(iface: String): IfaceKind = when {
        iface.startsWith("wlan") || iface.startsWith("ap") || iface.startsWith("swlan") ||
            iface.startsWith("softap") || iface.startsWith("p2p") -> IfaceKind.WIFI
        iface.startsWith("eth") || iface.startsWith("enx") || iface.startsWith("en") -> IfaceKind.ETHERNET
        iface.startsWith("usb") || iface.startsWith("rndis") || iface.startsWith("ncm") -> IfaceKind.USB
        iface.startsWith("bt-pan") || iface.startsWith("bt") -> IfaceKind.BLUETOOTH
        else -> IfaceKind.OTHER
    }

    /** "الاتصال عبر الإيثرنت eth0 نشط" etc. */
    fun label(iface: String): String = when (kind(iface)) {
        IfaceKind.WIFI -> "نقطة اتصال Wi-Fi $iface نشطة"
        IfaceKind.ETHERNET -> "الاتصال عبر الإيثرنت $iface نشط"
        IfaceKind.USB -> "مشاركة USB $iface نشطة"
        IfaceKind.BLUETOOTH -> "مشاركة بلوتوث $iface نشطة"
        IfaceKind.OTHER -> "واجهة المشاركة $iface نشطة"
    }

    fun shortLabel(iface: String): String = when (kind(iface)) {
        IfaceKind.WIFI -> "Wi-Fi"
        IfaceKind.ETHERNET -> "إيثرنت"
        IfaceKind.USB -> "USB"
        IfaceKind.BLUETOOTH -> "بلوتوث"
        IfaceKind.OTHER -> iface
    }

    fun statusText(active: List<String>): String =
        if (active.isEmpty()) "لا توجد واجهة مشاركة نشطة" else active.joinToString(" • ") { label(it) }

    fun valid(iface: String) = com.hotspotguard.data.GuardSettings.IFACE_RE.matches(iface) && !EXCLUDE.containsMatchIn(iface)

    /**
     * Pure parser for the output of [SCRIPT]. Returns downstream interfaces that exist and are up,
     * in a stable order (Wi-Fi first, then Ethernet, USB, others).
     */
    fun parse(out: String): List<String> {
        val sections = sections(out)
        val down = LinkedHashSet<String>()
        val up = HashSet<String>()
        for (l in sections["DUMPSYS"].orEmpty()) DUMPSYS_RE.find(l)?.let { down += it.groupValues[1] }
        for (l in sections["TETHERCTRL"].orEmpty()) {
            val p = l.trim().split(Regex("\\s+"))
            val i = p.indexOf("-i").takeIf { it >= 0 && it + 1 < p.size }?.let { p[it + 1] } ?: continue
            val o = p.indexOf("-o").takeIf { it >= 0 && it + 1 < p.size }?.let { p[it + 1] } ?: continue
            down += i
            up += o
        }
        val operUp = HashSet<String>()
        val all = HashSet<String>()
        for (l in sections["OPER"].orEmpty()) {
            val p = l.trim().split(Regex("\\s+"))
            if (p.isNotEmpty() && p[0].isNotEmpty()) all += p[0]
            if (p.size >= 2 && (p[1] == "up" || p[1] == "unknown")) operUp += p[0]
        }
        for (l in sections["RULES"].orEmpty()) {
            val m = RULE_RE.find(l) ?: continue
            val iif = m.groupValues[1]
            val table = m.groupValues[2]
            // only netd's tethering rule "iif <downstream> lookup <upstream interface>"
            if (iif == "lo" || iif == table || table !in all) continue
            down += iif
            up += table
        }
        return down.filter { valid(it) && it !in up && it in operUp }
            .sortedBy { kind(it).ordinal }
            .take(8)
    }

    val SCRIPT = """
        echo '@@DUMPSYS'; dumpsys tethering 2>/dev/null | grep -E ' - (TetheredState|LocalHotspotState)' | head -n 20
        echo '@@TETHERCTRL'; iptables -w -S tetherctrl_FORWARD 2>/dev/null | grep -- 'state INVALID' | grep -- ' -i ' | head -n 20
        echo '@@RULES'; ip rule show 2>/dev/null | grep ' iif ' | grep -v ' iif lo ' | head -n 40
        echo '@@OPER'; for d in /sys/class/net/*; do echo "${'$'}{d##*/} ${'$'}(cat ${'$'}d/operstate 2>/dev/null)"; done
        echo '@@END'
    """.trimIndent()

    suspend fun detect(): List<String>? {
        val r = RootShell.run(SCRIPT)
        if (!r.out.contains("@@END")) return null
        return parse(r.out)
    }

    internal fun sections(out: String): Map<String, List<String>> {
        val sections = HashMap<String, MutableList<String>>()
        var cur = ""
        for (line in out.lines()) {
            if (line.startsWith("@@")) { cur = line.removePrefix("@@").trim(); continue }
            sections.getOrPut(cur) { mutableListOf() }.add(line)
        }
        return sections
    }
}

/** Reads ARP / neighbour / lease state for the tethering interfaces in one batched root call. */
object HotspotScanner {
    private val LEASE_FILES = listOf(
        "/data/misc/apexdata/com.android.tethering/dnsmasq.leases",
        "/data/misc/dhcp/dnsmasq.leases",
        "/data/misc/net/dnsmasq.leases",
        "/data/vendor/wifi/hostapd/dnsmasq.leases",
    )

    suspend fun anyUp(ifaces: List<String>): Boolean {
        if (ifaces.isEmpty()) return false
        val o = RootShell.run(ifaces.joinToString("\n") { "cat /sys/class/net/$it/operstate 2>/dev/null" }).out
        return o.lines().any { it.trim() == "up" || it.trim() == "unknown" }
    }

    fun script(ifaces: List<String>): String {
        val leases = LEASE_FILES.joinToString(" ")
        return buildString {
            append("echo '@@OPER'\n")
            ifaces.forEach { append("echo \"$it ${'$'}(cat /sys/class/net/$it/operstate 2>/dev/null)\"\n") }
            append("echo '@@ARP'; cat /proc/net/arp\n")
            ifaces.forEach {
                append("echo '@@N4 $it'; ip -4 neigh show dev $it 2>/dev/null\n")
                append("echo '@@N6 $it'; ip -6 neigh show dev $it 2>/dev/null\n")
            }
            append("echo '@@LEASES'; for f in $leases; do [ -f \"${'$'}f\" ] && cat \"${'$'}f\"; done\n")
            append("echo '@@END'")
        }
    }

    suspend fun scan(ifaces: List<String>): ScanResult {
        val safe = ifaces.filter { com.hotspotguard.data.GuardSettings.IFACE_RE.matches(it) }
        if (safe.isEmpty()) return ScanResult(false, emptyMap(), emptyMap(), emptyMap(), ok = true)
        val r = RootShell.run(script(safe))
        if (!r.out.contains("@@END")) return ScanResult(false, emptyMap(), emptyMap(), emptyMap(), ok = false)
        return parse(r.out, safe)
    }

    /** Pure parser for the output of [script]. */
    fun parse(out: String, ifaces: List<String>): ScanResult {
        val sections = TetherDetector.sections(out)
        val upIfaces = ArrayList<String>()
        for (l in sections["OPER"].orEmpty()) {
            // "unknown" is reported by some Wi-Fi drivers while the AP is up.
            val p = l.trim().split(Regex("\\s+"))
            if (p.size >= 2 && p[0] in ifaces && (p[1] == "up" || p[1] == "unknown")) upIfaces += p[0]
        }
        val ifaceSet = ifaces.toSet()

        // ip -4 neigh: "192.168.1.5 lladdr aa:bb:.. REACHABLE" / "192.168.1.9 FAILED"
        val n4State = HashMap<String, String>()
        for (iface in ifaces) for (l in sections["N4 $iface"].orEmpty()) {
            val p = l.trim().split(Regex("\\s+"))
            if (p.size >= 2 && Net.isV4(p[0])) n4State["$iface|${p[0]}"] = p.last()
        }

        val clients = HashMap<String, ScannedClient>()
        for (l in sections["ARP"].orEmpty()) {
            // IP address  HW type  Flags  HW address  Mask  Device
            val p = l.trim().split(Regex("\\s+"))
            if (p.size < 6 || p[5] !in ifaceSet || !Net.isV4(p[0])) continue
            val mac = Net.normMac(p[3]) ?: continue
            val flags = p[2].removePrefix("0x").toIntOrNull(16) ?: 0
            val neigh = n4State["${p[5]}|${p[0]}"]
            val state = when {
                flags and 0x2 == 0 -> LinkState.STALE
                neigh == "FAILED" || neigh == "INCOMPLETE" -> LinkState.STALE
                else -> LinkState.ACTIVE
            }
            val prev = clients[mac]
            if (prev == null || state > prev.linkState) clients[mac] = ScannedClient(mac, p[0], state, p[5])
        }

        val v6 = HashMap<String, MutableList<String>>()
        val v6All = HashMap<String, MutableList<String>>()
        val v6Iface = HashMap<String, String>()
        for (iface in ifaces) for (l in sections["N6 $iface"].orEmpty()) {
            val p = l.trim().split(Regex("\\s+"))
            val i = p.indexOf("lladdr")
            if (i < 0 || i + 1 >= p.size) continue
            val addr = p[0].lowercase()
            val mac = Net.normMac(p[i + 1]) ?: continue
            if (p.last() == "FAILED" || p.last() == "INCOMPLETE" || !Net.isV6(addr)) continue
            v6All.getOrPut(mac) { mutableListOf() }.add(addr)
            v6Iface.putIfAbsent(mac, iface)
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
        return ScanResult(
            ifaceUp = upIfaces.isNotEmpty(), clients = clients, ipv6 = v6, leaseHostnames = hosts, ok = true,
            ipv6Neigh = v6All, upIfaces = upIfaces, ipv6Iface = v6Iface,
        )
    }
}
