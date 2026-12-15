package com.hotspotguard.core

import android.util.Log
import com.hotspotguard.data.GuardSettings
import com.hotspotguard.root.RootShell
import com.hotspotguard.root.ShellResult

/** One device as the firewall sees it. */
data class FwTarget(val mac: String, val ipv4: String?, val ipv6: List<String>)

data class FwPolicy(
    val iface: String,
    val whitelistMode: Boolean,
    val blocked: List<FwTarget>,
    val allowed: List<FwTarget>,
)

/**
 * Owns exactly one iptables + ip6tables chain: HOTSPOT_GUARD.
 *
 * Coexistence contract (SocialGate and Android's own tethering rules):
 *  - never flushes FORWARD, never changes any policy, never touches another chain, tc or eBPF;
 *  - the only rules added outside our chain are two jumps at the top of FORWARD:
 *        -I FORWARD 1 -i <iface> -j HOTSPOT_GUARD
 *        -I FORWARD 1 -o <iface> -j HOTSPOT_GUARD
 *  - HOTSPOT_GUARD only ever DROPs (blocked / unapproved) or RETURNs (approved), so approved
 *    traffic continues through FORWARD exactly as if we did not exist;
 *  - chain contents are replaced atomically with `iptables-restore --noflush`, which only flushes
 *    the chains it declares (ours).
 */
object FirewallManager {
    const val CHAIN = "HOTSPOT_GUARD"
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
        RootShell.run(FAMILIES.joinToString("\n") { "$it -w -N $CHAIN 2>/dev/null" })
        if (macMatchSupported == null) {
            val probe = "-m mac --mac-source 02:00:00:00:00:01 -j RETURN"
            val r = RootShell.run("iptables -w -A $CHAIN $probe && iptables -w -D $CHAIN $probe")
            macMatchSupported = r.ok
            Log.i(TAG, "xt_mac supported: ${r.ok}")
        }
    }

    fun buildV4(p: FwPolicy, mac: Boolean): List<String> {
        val i = p.iface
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

    fun buildV6(p: FwPolicy, mac: Boolean): List<String> {
        val i = p.iface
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

    private fun restoreScript(bin: String, rules: List<String>): String = buildString {
        append("cat <<'HG_RULES_EOF' | $bin-restore -w --noflush\n")
        append("*filter\n:$CHAIN - [0:0]\n")
        rules.forEach { append("-A $CHAIN ").append(it).append('\n') }
        append("COMMIT\nHG_RULES_EOF\n")
    }

    private fun fallbackScript(bin: String, rules: List<String>): String = buildString {
        append("$bin -w -F $CHAIN\nfail=0\n")
        rules.forEach { append("$bin -w -A $CHAIN $it || fail=${'$'}((fail+1))\n") }
        append("[ ${'$'}fail -eq 0 ]\n")
    }

    /**
     * Ensures the two FORWARD jumps for [iface] exist and are the first two rules, without
     * touching any other FORWARD rule. Stale jumps (e.g. for an old interface name) are removed.
     */
    private fun ensureJumpsScript(bin: String, iface: String): String = """
        R=${'$'}($bin -w -S FORWARD 2>/dev/null | grep -v '^-P' | head -n 2)
        ALL=${'$'}($bin -w -S FORWARD 2>/dev/null | grep -c -- '-j $CHAIN${'$'}')
        if [ "${'$'}ALL" != "2" ] || ! echo "${'$'}R" | grep -q -- '^-A FORWARD -i $iface -j $CHAIN${'$'}' || ! echo "${'$'}R" | grep -q -- '^-A FORWARD -o $iface -j $CHAIN${'$'}'; then
          $bin -w -S FORWARD 2>/dev/null | grep -- '-j $CHAIN${'$'}' | sed 's/^-A /-D /' | while read -r rule; do $bin -w ${'$'}rule; done
          $bin -w -I FORWARD 1 -o $iface -j $CHAIN
          $bin -w -I FORWARD 1 -i $iface -j $CHAIN
          echo "HG_MOVED $bin"
        fi
    """.trimIndent()

    /** Atomically replaces the contents of HOTSPOT_GUARD (v4 + v6) and optionally re-ensures jumps. */
    suspend fun apply(policy: FwPolicy, ensureJumps: Boolean): Boolean {
        require(GuardSettings.IFACE_RE.matches(policy.iface))
        prepare()
        val mac = macMatchSupported != false
        val errors = mutableListOf<String>()
        for ((bin, rules) in listOf("iptables" to buildV4(policy, mac), "ip6tables" to buildV6(policy, mac))) {
            var r: ShellResult = RootShell.run(restoreScript(bin, rules))
            if (!r.ok) {
                Log.w(TAG, "$bin-restore failed (${r.code}): ${r.out}; using per-rule fallback")
                r = RootShell.run(fallbackScript(bin, rules))
                if (!r.ok) errors += "$bin: ${r.out.take(300)}"
            }
            if (ensureJumps) {
                val j = RootShell.run(ensureJumpsScript(bin, policy.iface))
                if (j.out.contains("HG_MOVED")) Log.i(TAG, "$bin: FORWARD jumps (re)inserted at top")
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
            $bin -w -F $CHAIN 2>/dev/null
            $bin -w -X $CHAIN 2>/dev/null
            """.trimIndent()
        } + "\ntrue"
        val r = RootShell.run(script)
        lastError = null
        return r.ok
    }

    /** Human readable dump for the diagnostics screen. */
    suspend fun diagnostics(iface: String): String = RootShell.run(
        """
        echo '== iptables FORWARD (أول 8 قواعد) =='; iptables -w -S FORWARD 2>&1 | head -n 9
        echo; echo '== iptables $CHAIN =='; iptables -w -L $CHAIN -n -v 2>&1
        echo; echo '== ip6tables FORWARD (أول 8 قواعد) =='; ip6tables -w -S FORWARD 2>&1 | head -n 9
        echo; echo '== ip6tables $CHAIN =='; ip6tables -w -L $CHAIN -n -v 2>&1
        echo; echo '== $iface =='; ip addr show dev $iface 2>&1 | head -n 6
        echo; echo '== offload =='; echo "tether_offload_disabled=${'$'}(settings get global tether_offload_disabled)"
        echo "override_tether_enable_bpf_offload=${'$'}(device_config get tethering override_tether_enable_bpf_offload)"
        """.trimIndent()
    ).out

    // ---- conntrack ---------------------------------------------------------------------------

    /** Cuts existing connections (incl. offloaded ones) of freshly blocked clients. */
    suspend fun killConnections(helper: String, addresses: Collection<String>) {
        val safe = addresses.filter { Net.isV4(it) || Net.isV6(it) }.distinct().take(60)
        if (safe.isEmpty()) return
        val r = RootShell.run("${RootShell.quote(helper)} ctkill ${safe.joinToString(" ")}")
        Log.i(TAG, "ctkill ${safe.size} addrs -> ${r.out}")
    }

    // ---- tethering offload -------------------------------------------------------------------

    /**
     * Hardware / BPF tethering offload forwards established flows below netfilter, which would
     * let an already-connected client bypass a DROP. Turn it off while protection is on and
     * remember the previous values so they can be restored. Takes effect on next hotspot start.
     * Returns the saved original state ("<settings>|<device_config>").
     */
    suspend fun disableOffload(): String {
        val r = RootShell.run(
            """
            a=${'$'}(settings get global tether_offload_disabled)
            b=${'$'}(device_config get tethering override_tether_enable_bpf_offload)
            echo "HG_SAVED ${'$'}a|${'$'}b"
            settings put global tether_offload_disabled 1
            device_config put tethering override_tether_enable_bpf_offload false
            """.trimIndent()
        )
        return r.out.lines().firstOrNull { it.startsWith("HG_SAVED ") }?.removePrefix("HG_SAVED ")?.trim() ?: "null|null"
    }

    suspend fun restoreOffload(saved: String) {
        val (a, b) = (saved.split('|') + listOf("null", "null"))
        val sa = if (a == "null" || a.isBlank()) "settings delete global tether_offload_disabled"
        else "settings put global tether_offload_disabled ${a.filter { it.isDigit() }.ifEmpty { "0" }}"
        val sb = if (b == "null" || b.isBlank()) "device_config delete tethering override_tether_enable_bpf_offload"
        else "device_config put tethering override_tether_enable_bpf_offload ${if (b.trim() == "true") "true" else "false"}"
        RootShell.run("$sa\n$sb\ntrue")
    }
}
