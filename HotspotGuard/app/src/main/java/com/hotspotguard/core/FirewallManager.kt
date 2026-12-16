package com.hotspotguard.core

import com.hotspotguard.data.GuardSettings
import com.hotspotguard.root.RootShell
import com.hotspotguard.root.ShellResult

/** One device as the firewall sees it. */
data class FwTarget(val mac: String, val ipv4: String?, val ipv6: List<String>)

data class FwPolicy(
    /** Downstream tethering interfaces (wlan0, eth0, usb0...). Rules are generated for each. */
    val ifaces: List<String>,
    val whitelistMode: Boolean,
    val blocked: List<FwTarget>,
    val allowed: List<FwTarget>,
)

/**
 * Owns two chains per family (iptables + ip6tables) and nothing else:
 *   HOTSPOT_GUARD     (forwarded traffic)   jumped from FORWARD -i/-o <iface> for every active
 *                                           tethering interface (wlan0, eth0, usb0...), at the top
 *   HOTSPOT_GUARD_IN  (traffic to the phone) jumped from INPUT -i <iface>, at the top
 *
 * Why the INPUT chain: Android's tethering offload (eBPF / IPA hardware) forwards established
 * flows -- and all IPv6 traffic of every client -- below netfilter, so FORWARD never sees it.
 * IPv6 offload rules are created from the phone's neighbour table; dropping a blocked client's
 * IPv6 to the phone (ND) prevents those entries from being (re)learned, and [purgeNeighbors]
 * deletes existing ones, which makes the tethering module remove the client's offload rules.
 * HOTSPOT_GUARD_IN also drops DNS from blocked clients. DHCP / ARP are left alone so blocked and
 * pending devices stay visible in the app.
 *
 * Coexistence contract (SocialGate and Android's own tethering rules):
 *  - never flushes FORWARD/INPUT, never changes any policy, never touches another chain, tc or eBPF;
 *  - the only rules added outside our chains are the jumps above (3 per interface);
 *  - HOTSPOT_GUARD only ever DROPs (blocked / unapproved) or RETURNs (approved), so approved
 *    traffic continues through FORWARD exactly as if we did not exist;
 *  - chain contents are replaced atomically with `iptables-restore --noflush`, which only flushes
 *    the chains it declares (ours).
 */
object FirewallManager {
    const val CHAIN = "HOTSPOT_GUARD"
    const val CHAIN_IN = "HOTSPOT_GUARD_IN"
    private const val TAG = "Firewall"
    private val FAMILIES = listOf("iptables", "ip6tables")

    /** null = not probed yet. */
    @Volatile
    var macMatchSupported: Boolean? = null
        private set

    @Volatile
    var lastError: String? = null
        private set

    /** Creates the chain if missing and probes the xt_mac match once. */
    private suspend fun prepare() {
        RootShell.run(FAMILIES.joinToString("\n") { "$it -w -N $CHAIN 2>/dev/null; $it -w -N $CHAIN_IN 2>/dev/null" })
        if (macMatchSupported == null) {
            val probe = "-m mac --mac-source 02:00:00:00:00:01 -j RETURN"
            val r = RootShell.run("iptables -w -A $CHAIN $probe && iptables -w -D $CHAIN $probe")
            macMatchSupported = r.ok
            L.i(TAG, "xt_mac supported: ${r.ok}")
        }
    }

    fun buildV4(p: FwPolicy, mac: Boolean): List<String> = p.ifaces.flatMap { buildV4(p, it, mac) }

    private fun buildV4(p: FwPolicy, i: String, mac: Boolean): List<String> {
        val rules = mutableListOf<String>()
        val allowedIps = p.allowed.mapNotNull { it.ipv4 }.toSet()
        // 1. blocked devices by MAC (catches them whatever IP they take)
        if (mac) p.blocked.forEach { rules += "-i $i -m mac --mac-source ${it.mac} -j DROP" }
        // 2. approved devices continue normally (to SocialGate / tethering rules)
        p.allowed.forEach { t ->
            if (mac) rules += "-i $i -m mac --mac-source ${t.mac} -j RETURN"
            else t.ipv4?.let { rules += "-i $i -s $it/32 -j RETURN" }
            t.ipv4?.let { rules += "-o $i -d $it/32 -j RETURN" }
        }
        // 3. blocked devices by current IP, both directions (never an IP an approved device holds)
        p.blocked.forEach { t ->
            val ip = t.ipv4 ?: return@forEach
            if (ip in allowedIps) return@forEach
            rules += "-i $i -s $ip/32 -j DROP"
            rules += "-o $i -d $ip/32 -j DROP"
        }
        // 4. default-deny: anything else coming from the hotspot is dropped until approved
        if (p.whitelistMode) rules += "-i $i -j DROP"
        return rules
    }

    fun buildV6(p: FwPolicy, mac: Boolean): List<String> = p.ifaces.flatMap { buildV6(p, it, mac) }

    private fun buildV6(p: FwPolicy, i: String, mac: Boolean): List<String> {
        val rules = mutableListOf<String>()
        val allowedV6 = p.allowed.flatMap { it.ipv6 }.toSet()
        p.blocked.forEach { t ->
            if (mac) rules += "-i $i -m mac --mac-source ${t.mac} -j DROP"
            t.ipv6.filter { it !in allowedV6 }.forEach { a ->
                rules += "-i $i -s $a/128 -j DROP"
                rules += "-o $i -d $a/128 -j DROP"
            }
        }
        p.allowed.forEach { t ->
            if (mac) rules += "-i $i -m mac --mac-source ${t.mac} -j RETURN"
            else t.ipv6.forEach { a -> rules += "-i $i -s $a/128 -j RETURN" }
        }
        if (p.whitelistMode) rules += "-i $i -j DROP"
        return rules
    }

    /** HOTSPOT_GUARD_IN (IPv4): blocked / unapproved clients get no DNS from the phone. */
    fun buildInV4(p: FwPolicy, mac: Boolean): List<String> = p.ifaces.flatMap { buildInV4(p, it, mac) }

    private fun buildInV4(p: FwPolicy, i: String, mac: Boolean): List<String> {
        val rules = mutableListOf<String>()
        fun dropDns(match: String) = listOf("udp", "tcp").forEach { rules += "-i $i $match -p $it --dport 53 -j DROP" }
        p.blocked.forEach { t ->
            if (mac) dropDns("-m mac --mac-source ${t.mac}") else t.ipv4?.let { dropDns("-s $it/32") }
        }
        if (mac) {
            p.allowed.forEach { rules += "-i $i -m mac --mac-source ${it.mac} -j RETURN" }
            if (p.whitelistMode) dropDns("")
        }
        return rules.map { it.replace("  ", " ") }
    }

    /**
     * HOTSPOT_GUARD_IN (IPv6): no IPv6 at all from blocked / unapproved clients to the phone
     * (neighbour discovery, DNS). Without ND the phone never gets a valid neighbour entry for the
     * client, so tethering offload has nothing to forward to. Needs xt_mac (link-local sources).
     */
    fun buildInV6(p: FwPolicy, mac: Boolean): List<String> = p.ifaces.flatMap { buildInV6(p, it, mac) }

    private fun buildInV6(p: FwPolicy, i: String, mac: Boolean): List<String> {
        if (!mac) return emptyList()
        val rules = mutableListOf<String>()
        p.blocked.forEach { rules += "-i $i -m mac --mac-source ${it.mac} -j DROP" }
        p.allowed.forEach { rules += "-i $i -m mac --mac-source ${it.mac} -j RETURN" }
        if (p.whitelistMode) rules += "-i $i -j DROP"
        return rules
    }

    private fun restoreScript(bin: String, fwd: List<String>, inp: List<String>): String = buildString {
        append("cat <<'HG_RULES_EOF' | $bin-restore -w --noflush\n")
        append("*filter\n:$CHAIN - [0:0]\n:$CHAIN_IN - [0:0]\n")
        fwd.forEach { append("-A $CHAIN ").append(it).append('\n') }
        inp.forEach { append("-A $CHAIN_IN ").append(it).append('\n') }
        append("COMMIT\nHG_RULES_EOF\n")
    }

    private fun fallbackScript(bin: String, fwd: List<String>, inp: List<String>): String = buildString {
        append("$bin -w -F $CHAIN\n$bin -w -F $CHAIN_IN\nfail=0\n")
        fwd.forEach { append("$bin -w -A $CHAIN $it || fail=${'$'}((fail+1))\n") }
        inp.forEach { append("$bin -w -A $CHAIN_IN $it || fail=${'$'}((fail+1))\n") }
        append("[ ${'$'}fail -eq 0 ]\n")
    }

    /** Expected top of FORWARD: "-i a", "-o a", "-i b", "-o b"... */
    fun expectedForward(ifaces: List<String>): List<String> =
        ifaces.flatMap { listOf("-A FORWARD -i $it -j $CHAIN", "-A FORWARD -o $it -j $CHAIN") }

    fun expectedInput(ifaces: List<String>): List<String> = ifaces.map { "-A INPUT -i $it -j $CHAIN_IN" }

    /**
     * Ensures our jumps are exactly the first rules of FORWARD (-i/-o per interface) and INPUT
     * (-i per interface), without touching any other rule. Jumps for interfaces that are no
     * longer tethering (e.g. wlan0 after switching to Ethernet) are removed.
     */
    fun ensureJumpsScript(bin: String, ifaces: List<String>): String = buildString {
        for ((parent, chain, expected) in listOf(
            Triple("FORWARD", CHAIN, expectedForward(ifaces)),
            Triple("INPUT", CHAIN_IN, expectedInput(ifaces)),
        )) {
            val n = expected.size
            val want = expected.joinToString("\n")
            append("R=\"${'$'}($bin -w -S $parent 2>/dev/null | grep -v '^-P' | head -n $n)\"\n")
            append("A=${'$'}($bin -w -S $parent 2>/dev/null | grep -c -- '-j $chain${'$'}')\n")
            append("if [ \"${'$'}A\" != \"$n\" ] || [ \"${'$'}R\" != \"$want\" ]; then\n")
            append("  $bin -w -S $parent 2>/dev/null | grep -- '-j $chain${'$'}' | sed 's/^-A /-D /' | while read -r rule; do $bin -w ${'$'}rule; done\n")
            // insert in reverse at position 1 so the final order equals `expected`
            expected.reversed().forEach { append("  $bin -w ${it.replaceFirst("-A $parent ", "-I $parent 1 ")}\n") }
            append("  echo \"HG_MOVED $bin $parent\"\n")
            append("fi\n")
        }
        append("true\n")
    }

    /** Atomically replaces the contents of HOTSPOT_GUARD (v4 + v6) and optionally re-ensures jumps. */
    suspend fun apply(policy: FwPolicy, ensureJumps: Boolean): Boolean {
        require(policy.ifaces.all { GuardSettings.IFACE_RE.matches(it) })
        prepare()
        val mac = macMatchSupported != false
        val errors = mutableListOf<String>()
        val sets = listOf(
            Triple("iptables", buildV4(policy, mac), buildInV4(policy, mac)),
            Triple("ip6tables", buildV6(policy, mac), buildInV6(policy, mac)),
        )
        for ((bin, fwd, inp) in sets) {
            var r: ShellResult = RootShell.run(restoreScript(bin, fwd, inp))
            if (!r.ok) {
                L.w(TAG, "$bin-restore failed (${r.code}): ${r.out}; using per-rule fallback")
                r = RootShell.run(fallbackScript(bin, fwd, inp))
                if (!r.ok) errors += "$bin: ${r.out.take(300)}"
            }
            if (ensureJumps) {
                val j = RootShell.run(ensureJumpsScript(bin, policy.ifaces))
                if (j.out.contains("HG_MOVED")) L.i(TAG, "$bin: jumps (re)inserted at top for ${policy.ifaces}")
                if (!j.ok) errors += "$bin jumps: ${j.out.take(300)}"
            }
        }
        lastError = errors.joinToString("\n").ifEmpty { null }
        return errors.isEmpty()
    }

    /** Removes ONLY our jumps and our chain. Safe to call when nothing is installed. */
    suspend fun teardown(): Boolean {
        val script = FAMILIES.joinToString("\n") { bin ->
            """
            $bin -w -S FORWARD 2>/dev/null | grep -- '-j $CHAIN${'$'}' | sed 's/^-A /-D /' | while read -r rule; do $bin -w ${'$'}rule; done
            $bin -w -S INPUT 2>/dev/null | grep -- '-j $CHAIN_IN${'$'}' | sed 's/^-A /-D /' | while read -r rule; do $bin -w ${'$'}rule; done
            $bin -w -F $CHAIN 2>/dev/null; $bin -w -X $CHAIN 2>/dev/null
            $bin -w -F $CHAIN_IN 2>/dev/null; $bin -w -X $CHAIN_IN 2>/dev/null
            """.trimIndent()
        } + "\ntrue"
        val r = RootShell.run(script)
        lastError = null
        return r.ok
    }

    /** Human readable dump for the diagnostics screen. */
    suspend fun diagnostics(ifaces: List<String>): String = RootShell.run(
        "echo '== واجهات المشاركة النشطة: ${ifaces.joinToString(" ").ifEmpty { "لا شيء" }} =='\n" +
        """
        echo '== iptables FORWARD (أول 8 قواعد) =='; iptables -w -S FORWARD 2>&1 | head -n 9
        echo; echo '== iptables $CHAIN =='; iptables -w -L $CHAIN -n -v 2>&1
        echo; echo '== ip6tables FORWARD (أول 8 قواعد) =='; ip6tables -w -S FORWARD 2>&1 | head -n 9
        echo; echo '== ip6tables $CHAIN =='; ip6tables -w -L $CHAIN -n -v 2>&1
        echo; echo '== $CHAIN_IN (v4 / v6) =='; iptables -w -L $CHAIN_IN -n -v 2>&1; ip6tables -w -L $CHAIN_IN -n -v 2>&1
        echo; echo '== INPUT (أول 3 قواعد) =='; iptables -w -S INPUT 2>&1 | head -n 4
        echo; echo '== tetherctrl_FORWARD (INVALID) =='; iptables -w -S tetherctrl_FORWARD 2>&1 | grep -- 'INVALID' | head -n 6
        echo; echo '== dumpsys tethering (الحالة) =='; dumpsys tethering 2>/dev/null | grep -E ' - [A-Za-z]+State' | head -n 10
        echo; echo '== offload =='; echo "tether_offload_disabled=${'$'}(settings get global tether_offload_disabled)"
        echo "tethering/override_tether_enable_bpf_offload=${'$'}(device_config get tethering override_tether_enable_bpf_offload)"
        echo "connectivity/override_tether_enable_bpf_offload=${'$'}(device_config get connectivity override_tether_enable_bpf_offload)"
        dumpsys tethering 2>/dev/null | grep -iE 'offload|bpf' | head -n 12
        """.trimIndent() + "\n" + ifaces.joinToString("\n") { i ->
            "echo; echo '== $i =='; ip addr show dev $i 2>&1 | head -n 6\n" +
                "echo '-- neigh $i'; ip neigh show dev $i 2>&1 | head -n 20; ip -6 neigh show dev $i 2>&1 | head -n 20"
        }
    ).out

    // ---- conntrack ---------------------------------------------------------------------------

    /** Cuts existing connections (incl. offloaded ones) of freshly blocked clients. */
    suspend fun killConnections(helper: String, addresses: Collection<String>) {
        val safe = addresses.filter { Net.isV4(it) || Net.isV6(it) }.distinct().take(60)
        if (safe.isEmpty()) return
        val r = RootShell.run("${RootShell.quote(helper)} ctkill ${safe.joinToString(" ")}")
        L.i(TAG, "ctkill ${safe.size} addrs -> ${r.out}")
    }

    /**
     * Deletes the phone's neighbour entries for these addresses on [iface]. The tethering module
     * listens for RTM_DELNEIGH and removes the client's (IPv6 and IPv4) offload rules, so its
     * traffic falls back to the normal path where HOTSPOT_GUARD drops it.
     */
    suspend fun purgeNeighbors(ifaces: List<String>, addresses: Collection<String>) {
        if (ifaces.isEmpty()) return
        require(ifaces.all { GuardSettings.IFACE_RE.matches(it) })
        val v4 = addresses.filter { Net.isV4(it) }.distinct().take(20)
        val v6 = addresses.filter { Net.isV6(it) }.distinct().take(40)
        if (v4.isEmpty() && v6.isEmpty()) return
        val script = ifaces.flatMap { iface -> v4.map { "ip neigh del $it dev $iface" } + v6.map { "ip -6 neigh del $it dev $iface" } }
            .joinToString("\n") { "$it 2>/dev/null" } + "\ntrue"
        RootShell.run(script)
        L.i(TAG, "purged ${v4.size} v4 / ${v6.size} v6 neighbours")
    }

    // ---- tethering offload -------------------------------------------------------------------

    /**
     * Hardware / BPF tethering offload forwards established flows below netfilter, which would
     * let an already-connected client bypass a DROP. Turn it off while protection is on (the BPF
     * flag is set in both DeviceConfig namespaces the tethering module has used) and remember the
     * previous values so they can be restored. Takes effect on the next hotspot start.
     *
     * [saved] is the state captured earlier ("" = none yet). Returns the state to persist:
     * "v2|<settings>|<tethering ns>|<connectivity ns>". Old "a|b" states are upgraded in place.
     */
    suspend fun disableOffload(saved: String): String {
        val r = RootShell.run(
            """
            a=${'$'}(settings get global tether_offload_disabled)
            b=${'$'}(device_config get tethering override_tether_enable_bpf_offload)
            c=${'$'}(device_config get connectivity override_tether_enable_bpf_offload)
            echo "HG_CUR ${'$'}a|${'$'}b|${'$'}c"
            settings put global tether_offload_disabled 1
            device_config put tethering override_tether_enable_bpf_offload false
            device_config put connectivity override_tether_enable_bpf_offload false
            """.trimIndent()
        )
        val cur = r.out.lines().firstOrNull { it.startsWith("HG_CUR ") }?.removePrefix("HG_CUR ")?.trim()?.split('|')
            ?: listOf("null", "null", "null")
        val parts = saved.split('|')
        return when {
            saved.startsWith("v2|") -> saved
            saved.isNotEmpty() && parts.size == 2 -> "v2|${parts[0]}|${parts[1]}|${cur.getOrElse(2) { "null" }}"
            else -> "v2|" + (0..2).joinToString("|") { cur.getOrElse(it) { "null" } }
        }
    }

    /** True when the values we set are currently in effect. */
    suspend fun offloadDisabledNow(): Boolean {
        val r = RootShell.run(
            "echo \"${'$'}(settings get global tether_offload_disabled)|${'$'}(device_config get tethering override_tether_enable_bpf_offload)|${'$'}(device_config get connectivity override_tether_enable_bpf_offload)\""
        )
        return r.out.trim().lines().lastOrNull() == "1|false|false"
    }

    suspend fun restoreOffload(saved: String) {
        val p = saved.removePrefix("v2|").split('|') + listOf("null", "null", "null")
        val a = p[0].trim(); val b = p[1].trim(); val c = p[2].trim()
        fun dc(ns: String, v: String) =
            if (v == "null" || v.isBlank()) "device_config delete $ns override_tether_enable_bpf_offload"
            else "device_config put $ns override_tether_enable_bpf_offload ${if (v == "true") "true" else "false"}"
        val sa = if (a == "null" || a.isBlank()) "settings delete global tether_offload_disabled"
        else "settings put global tether_offload_disabled ${a.filter { it.isDigit() }.ifEmpty { "0" }}"
        RootShell.run("$sa\n${dc("tethering", b)}\n${dc("connectivity", c)}\ntrue")
    }
}
