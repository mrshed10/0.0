package com.hotspotguard

import com.hotspotguard.core.FirewallManager
import com.hotspotguard.core.FwPolicy
import com.hotspotguard.core.FwTarget
import com.hotspotguard.core.HotspotScanner
import com.hotspotguard.core.TetherDetector
import com.hotspotguard.data.LinkState
import kotlinx.coroutines.runBlocking
import org.junit.AfterClass
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.BeforeClass
import org.junit.FixMethodOrder
import org.junit.Test
import org.junit.runners.MethodSorters
import java.io.File
import java.util.concurrent.TimeUnit

/**
 * End-to-end check of HOTSPOT_GUARD against a real kernel, driven by the real FirewallManager.
 * Run with tools/netns-integration-test.sh (needs root + network namespaces); skipped otherwise.
 *
 *   [hg-cA 02:..:0a .10] ┐
 *   [hg-cB 02:..:0b .11] ┼─ bridge "wlan0" 192.168.43.1 ─[hg-phone]─ rmnet_data0 ── [hg-inet 10.99.0.2]
 *   [hg-cC 02:..:0c .12] ┘                                │
 *   [hg-cD 02:..:0d 192.168.50.10] ── bridge "eth0" 192.168.50.1 (Ethernet tethering)
 *
 * hg-phone mimics Android tethering + SocialGate: FORWARD policy DROP, tetherctrl_FORWARD accepts
 * wlan0<->rmnet_data0, and a "SocialGate" chain (sg_fwd) at FORWARD position 1 that blocks TCP
 * port 9999 upstream on rmnet_data+. The test proves allowed clients still traverse SocialGate,
 * blocked clients are cut, and nothing of SocialGate's is modified.
 */
@FixMethodOrder(MethodSorters.NAME_ASCENDING)
class NetnsIntegrationTest {
    companion object {
        private val enabled = System.getenv("HG_NETNS_IT") == "1"
        private val servers = mutableListOf<Process>()
        private const val A = "02:00:00:00:00:0a"
        private const val B = "02:00:00:00:00:0b"
        private const val C = "02:00:00:00:00:0c"
        private const val D = "02:00:00:00:00:0d"
        private val tA = FwTarget(A, "192.168.43.10", emptyList())
        private val tB = FwTarget(B, "192.168.43.11", emptyList())
        private val tC = FwTarget(C, "192.168.43.12", emptyList())
        private val tD = FwTarget(D, "192.168.50.10", emptyList())

        fun sh(cmd: String): Pair<Int, String> {
            val p = ProcessBuilder("bash", "-c", cmd).redirectErrorStream(true).start()
            val out = p.inputStream.bufferedReader().readText()
            p.waitFor(30, TimeUnit.SECONDS)
            return p.exitValue() to out.trim()
        }

        fun phone(cmd: String) = sh("ip netns exec hg-phone sh -c ${q(cmd)}")
        private fun q(s: String) = "'" + s.replace("'", "'\\''") + "'"

        /** TCP connect from a client namespace to the "internet". */
        fun reach(client: String, port: Int): Boolean =
            sh("ip netns exec hg-c$client timeout 2 bash -c 'echo hi > /dev/tcp/10.99.0.2/$port'").first == 0

        fun dnsWorksD(): Boolean = sh(
            "ip netns exec hg-cD python3 -c \"import socket;s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);" +
                "s.settimeout(1.5);s.sendto(b'q',('192.168.50.1',53));s.recv(64)\""
        ).first == 0

        fun sgSnapshot() = phone(
            "iptables -w -S sg_fwd; iptables -w -S sg_in; iptables -w -S tetherctrl_FORWARD; " +
                "iptables -w -S FORWARD | grep -v HOTSPOT_GUARD; iptables -w -S INPUT | grep -v HOTSPOT_GUARD"
        ).second

        /** DNS query from a client to the phone's resolver; true if it answered. */
        fun dnsWorks(client: String): Boolean = sh(
            "ip netns exec hg-c$client python3 -c \"import socket;s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM);" +
                "s.settimeout(1.5);s.sendto(b'q',('192.168.43.1',53));s.recv(64)\""
        ).first == 0

        @JvmStatic @BeforeClass
        fun setUp() {
            if (!enabled) return
            sh("for n in phone inet cA cB cC cD; do ip netns del hg-\$n 2>/dev/null; done")
            val setup = """
                set -e
                for n in phone inet cA cB cC cD; do ip netns add hg-${'$'}n; ip -n hg-${'$'}n link set lo up; done
                ip link add rmnet_data0 netns hg-phone type veth peer name eth0 netns hg-inet
                ip -n hg-phone addr add 10.99.0.1/24 dev rmnet_data0; ip -n hg-phone link set rmnet_data0 up
                ip -n hg-inet addr add 10.99.0.2/24 dev eth0; ip -n hg-inet link set eth0 up
                ip -n hg-inet route add 192.168.43.0/24 via 10.99.0.1
                ip -n hg-phone link add wlan0 type bridge
                ip -n hg-phone addr add 192.168.43.1/24 dev wlan0; ip -n hg-phone link set wlan0 up
                i=10
                for c in A B C; do
                  m=${'$'}(echo ${'$'}c | tr ABC abc)
                  ip link add p${'$'}c netns hg-phone type veth peer name eth0 netns hg-c${'$'}c
                  ip -n hg-phone link set p${'$'}c master wlan0; ip -n hg-phone link set p${'$'}c up
                  ip -n hg-c${'$'}c link set eth0 address 02:00:00:00:00:0${'$'}m
                  ip -n hg-c${'$'}c addr add 192.168.43.${'$'}i/24 dev eth0; ip -n hg-c${'$'}c link set eth0 up
                  ip -n hg-c${'$'}c route add default via 192.168.43.1
                  i=${'$'}((i+1))
                done
                ip -n hg-inet route add 192.168.50.0/24 via 10.99.0.1
                ip -n hg-phone link add eth0 type bridge
                ip -n hg-phone addr add 192.168.50.1/24 dev eth0; ip -n hg-phone link set eth0 up
                ip link add pD netns hg-phone type veth peer name eth0 netns hg-cD
                ip -n hg-phone link set pD master eth0; ip -n hg-phone link set pD up
                ip -n hg-cD link set eth0 address 02:00:00:00:00:0d
                ip -n hg-cD addr add 192.168.50.10/24 dev eth0; ip -n hg-cD link set eth0 up
                ip -n hg-cD route add default via 192.168.50.1
                ip netns exec hg-phone sysctl -qw net.ipv4.ip_forward=1
                ip netns exec hg-phone sh -c '
                  iptables -w -N tetherctrl_FORWARD
                  iptables -w -A tetherctrl_FORWARD -i wlan0 -o rmnet_data0 -m state --state INVALID -j DROP
                  iptables -w -A tetherctrl_FORWARD -i eth0 -o rmnet_data0 -m state --state INVALID -j DROP
                  iptables -w -A tetherctrl_FORWARD -i eth0 -o rmnet_data0 -j ACCEPT
                  iptables -w -A tetherctrl_FORWARD -i rmnet_data0 -o eth0 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
                  iptables -w -A tetherctrl_FORWARD -i wlan0 -o rmnet_data0 -j ACCEPT
                  iptables -w -A tetherctrl_FORWARD -i rmnet_data0 -o wlan0 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
                  iptables -w -A FORWARD -j tetherctrl_FORWARD
                  iptables -w -N sg_fwd
                  iptables -w -A sg_fwd -o rmnet_data+ -p tcp --dport 9999 -j DROP
                  iptables -w -A sg_fwd -j RETURN
                  iptables -w -I FORWARD 1 -j sg_fwd
                  iptables -w -P FORWARD DROP
                  iptables -w -N sg_in
                  iptables -w -A sg_in -j RETURN
                  iptables -w -I INPUT 1 -j sg_in
                  ip6tables -w -N sg_fwd6 && ip6tables -w -A sg_fwd6 -j RETURN && ip6tables -w -I FORWARD 1 -j sg_fwd6
                '
            """.trimIndent()
            val (code, out) = sh(setup)
            assertEquals("netns setup failed: $out", 0, code)
            for (port in listOf(80, 9999)) {
                servers += ProcessBuilder(
                    "ip", "netns", "exec", "hg-inet", "python3", "-c",
                    "import socket\ns=socket.socket();s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)\n" +
                        "s.bind(('10.99.0.2',$port));s.listen(64)\nwhile True:\n c,_=s.accept();c.close()",
                ).start()
            }
            // tiny "dnsmasq" on the phone answering any UDP/53 query
            servers += ProcessBuilder(
                "ip", "netns", "exec", "hg-phone", "python3", "-c",
                "import socket\ns=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)\ns.bind(('0.0.0.0',53))\n" +
                    "while True:\n d,a=s.recvfrom(512);s.sendto(b'ok',a)",
            ).start()
            Thread.sleep(800)
            // make sure every client is in the phone's ARP table
            sh("for c in A B C; do ip netns exec hg-c${'$'}c ping -c1 -W1 192.168.43.1 >/dev/null; done")
            sh("ip netns exec hg-cD ping -c1 -W1 192.168.50.1 >/dev/null")
        }

        @JvmStatic @AfterClass
        fun tearDown() {
            if (!enabled) return
            servers.forEach { it.destroy() }
            sh("for n in phone inet cA cB cC cD; do ip netns del hg-\$n 2>/dev/null; done")
        }
    }

    private fun policy(whitelist: Boolean, blocked: List<FwTarget>, allowed: List<FwTarget>) =
        FwPolicy(listOf("wlan0"), whitelist, blocked, allowed)

    @Test fun t1_baselineWithoutHotspotGuard() {
        assumeTrue(enabled)
        for (c in listOf("A", "B", "C")) {
            assertTrue("client $c should reach internet", reach(c, 80))
            assertFalse("SocialGate should block port 9999 for $c", reach(c, 9999))
        }
    }

    @Test fun t2_scannerSeesClients() = runBlocking {
        assumeTrue(enabled)
        val scan = HotspotScanner.scan(listOf("wlan0"))
        assertTrue(scan.ok)
        assertTrue("iface up", scan.ifaceUp)
        assertEquals(setOf(A, B, C), scan.clients.keys)
        assertEquals("192.168.43.11", scan.clients[B]?.ip)
        assertEquals(LinkState.ACTIVE, scan.clients[A]?.linkState)
    }

    @Test fun t3_blockOneDeviceOnly() = runBlocking {
        assumeTrue(enabled)
        val before = sgSnapshot()
        assertTrue(FirewallManager.apply(policy(false, blocked = listOf(tB), allowed = listOf(tA, tC)), ensureJumps = true))
        val fwd = phone("iptables -w -S FORWARD").second.lines().filter { !it.startsWith("-P") }
        assertEquals("-A FORWARD -i wlan0 -j HOTSPOT_GUARD", fwd[0])
        assertEquals("-A FORWARD -o wlan0 -j HOTSPOT_GUARD", fwd[1])
        assertTrue("policy must stay DROP", phone("iptables -w -S FORWARD").second.contains("-P FORWARD DROP"))
        val inp = phone("iptables -w -S INPUT").second.lines().filter { !it.startsWith("-P") }
        assertEquals("-A INPUT -i wlan0 -j HOTSPOT_GUARD_IN", inp[0])
        assertEquals(1, inp.count { it == "-A INPUT -j sg_in" })
        assertTrue("allowed A keeps DNS", dnsWorks("A"))
        assertFalse("blocked B gets no DNS from the phone", dnsWorks("B"))
        assertTrue(reach("A", 80))
        assertFalse("blocked client B must be cut", reach("B", 80))
        assertTrue(reach("C", 80))
        assertFalse("allowed A must still pass through SocialGate (9999 blocked)", reach("A", 9999))
        assertEquals("SocialGate / tethering rules must be untouched", before, sgSnapshot())
        println(phone("iptables -w -L HOTSPOT_GUARD -n -v").second)
    }

    @Test fun t3b_purgeNeighboursOfBlockedClient() = runBlocking {
        assumeTrue(enabled)
        assertTrue(phone("ip neigh show 192.168.43.11 dev wlan0").second.contains("02:00:00:00:00:0b"))
        FirewallManager.purgeNeighbors(listOf("wlan0"), listOf("192.168.43.11", "2001:db8::b"))
        val after = phone("ip neigh show 192.168.43.11 dev wlan0").second
        assertFalse("neighbour entry of B must be gone: $after", after.contains("lladdr"))
        // A untouched
        assertTrue(phone("ip neigh show 192.168.43.10 dev wlan0").second.contains("02:00:00:00:00:0a"))
    }

    @Test fun t4_whitelistDefaultDeny() = runBlocking {
        assumeTrue(enabled)
        // C is unknown (pending) -> not in allowed list -> caught by the catch-all DROP
        assertTrue(FirewallManager.apply(policy(true, blocked = listOf(tB), allowed = listOf(tA)), ensureJumps = false))
        assertTrue(reach("A", 80))
        assertFalse(reach("B", 80))
        assertFalse("unknown device must be dropped in whitelist mode", reach("C", 80))
        assertFalse("unknown device gets no DNS in whitelist mode", dnsWorks("C"))
        // approve C
        assertTrue(FirewallManager.apply(policy(true, blocked = listOf(tB), allowed = listOf(tA, tC)), ensureJumps = false))
        assertTrue(reach("C", 80))
        assertTrue(dnsWorks("C"))
        assertFalse("approved C still subject to SocialGate", reach("C", 9999))
    }

    @Test fun t5_reassertTopPositionWithoutRemovingSocialGate() = runBlocking {
        assumeTrue(enabled)
        // SocialGate re-inserts itself at position 1 above us
        phone("iptables -w -D FORWARD -j sg_fwd; iptables -w -I FORWARD 1 -j sg_fwd; iptables -w -D INPUT -j sg_in; iptables -w -I INPUT 1 -j sg_in")
        assertTrue(FirewallManager.apply(policy(true, listOf(tB), listOf(tA, tC)), ensureJumps = true))
        val fwd = phone("iptables -w -S FORWARD").second.lines().filter { !it.startsWith("-P") }
        assertEquals("-A FORWARD -i wlan0 -j HOTSPOT_GUARD", fwd[0])
        assertEquals("-A FORWARD -o wlan0 -j HOTSPOT_GUARD", fwd[1])
        assertEquals(1, fwd.count { it == "-A FORWARD -j sg_fwd" })
        assertEquals(2, fwd.count { it.endsWith("-j HOTSPOT_GUARD") })
        val inp = phone("iptables -w -S INPUT").second.lines().filter { !it.startsWith("-P") }
        assertEquals("-A INPUT -i wlan0 -j HOTSPOT_GUARD_IN", inp[0])
        assertEquals(1, inp.count { it == "-A INPUT -j sg_in" })
        // idempotent: a second ensure does not duplicate anything
        assertTrue(FirewallManager.apply(policy(true, listOf(tB), listOf(tA, tC)), ensureJumps = true))
        assertEquals(fwd, phone("iptables -w -S FORWARD").second.lines().filter { !it.startsWith("-P") })
        // ip6tables got the same treatment and kept SocialGate's v6 chain
        val f6 = phone("ip6tables -w -S FORWARD").second.lines().filter { !it.startsWith("-P") }
        assertEquals("-A FORWARD -i wlan0 -j HOTSPOT_GUARD", f6[0])
        assertTrue(f6.contains("-A FORWARD -j sg_fwd6"))
    }

    @Test fun t6_ifaceRenameMovesJumps() = runBlocking {
        assumeTrue(enabled)
        assertTrue(FirewallManager.apply(FwPolicy(listOf("ap0"), false, emptyList(), emptyList()), ensureJumps = true))
        val fwd = phone("iptables -w -S FORWARD").second
        assertFalse(fwd.contains("-i wlan0 -j HOTSPOT_GUARD"))
        assertTrue(fwd.contains("-i ap0 -j HOTSPOT_GUARD"))
        assertTrue(FirewallManager.apply(policy(false, listOf(tB), listOf(tA, tC)), ensureJumps = true))
        assertFalse(phone("iptables -w -S FORWARD").second.contains("ap0"))
    }

    @Test fun t7_teardownRemovesOnlyOurChain() = runBlocking {
        assumeTrue(enabled)
        val before = sgSnapshot()
        assertTrue(FirewallManager.teardown())
        assertFalse(phone("iptables -w -S").second.contains("HOTSPOT_GUARD"))
        assertFalse(phone("ip6tables -w -S").second.contains("HOTSPOT_GUARD"))
        assertFalse(phone("iptables -w -S INPUT").second.contains("HOTSPOT_GUARD_IN"))
        assertEquals(before, sgSnapshot())
        assertTrue(phone("iptables -w -S FORWARD").second.contains("-P FORWARD DROP"))
        for (c in listOf("A", "B", "C")) {
            assertTrue("$c reachable again", reach(c, 80))
            assertTrue("$c DNS again", dnsWorks(c))
            assertFalse("SocialGate still active for $c", reach(c, 9999))
        }
        assertTrue("teardown is idempotent", FirewallManager.teardown())
    }

    @Test fun t8_snifferAttributesDnsToClientMac() {
        assumeTrue(enabled)
        val bin = File(System.getenv("HG_SNIFF_BIN") ?: "")
        assumeTrue("host build of hgsniff not provided", bin.canExecute())
        val p = ProcessBuilder("ip", "netns", "exec", "hg-phone", bin.absolutePath, "sniff", "wlan0").start()
        val lines = mutableListOf<String>()
        val t = Thread { p.inputStream.bufferedReader().forEachLine { synchronized(lines) { lines += it } } }.apply { start() }
        Thread.sleep(500)
        sh(
            "ip netns exec hg-cB python3 -c \"import socket,struct;" +
                "q=struct.pack('>HHHHHH',1,256,1,0,0,0)+b'\\x07youtube\\x03com\\x00'+struct.pack('>HH',1,1);" +
                "socket.socket(socket.AF_INET,socket.SOCK_DGRAM).sendto(q,('192.168.43.1',53))\""
        )
        Thread.sleep(800)
        p.destroy(); t.join(2000)
        val got = synchronized(lines) { lines.toList() }
        println(got)
        assertTrue(got.contains("D\t$B\t192.168.43.11\tyoutube.com"))
    }

    // ---- Ethernet tethering (USB-C -> RJ45 adapter) next to / instead of the Wi-Fi hotspot -------

    @Test fun u1_detectsWifiAndEthernetDownstreamsOnly() = runBlocking {
        assumeTrue(enabled)
        assertTrue("baseline: Ethernet client D online", reach("D", 80))
        // rmnet_data0 (upstream / mobile data) and lo must never be picked
        assertEquals(listOf("wlan0", "eth0"), TetherDetector.detect())
        val scan = HotspotScanner.scan(listOf("wlan0", "eth0"))
        assertEquals(listOf("wlan0", "eth0"), scan.upIfaces)
        assertEquals("eth0", scan.clients[D]?.iface)
        assertEquals("192.168.50.10", scan.clients[D]?.ip)
        assertEquals("wlan0", scan.clients[A]?.iface)
    }

    @Test fun u2_ethernetBlockWhitelistAndSocialGate() = runBlocking {
        assumeTrue(enabled)
        val before = sgSnapshot()
        val both = listOf("wlan0", "eth0")
        // whitelist: D (Ethernet) is unknown -> pending -> blocked
        assertTrue(FirewallManager.apply(FwPolicy(both, true, listOf(tB), listOf(tA, tC)), ensureJumps = true))
        val fwd = phone("iptables -w -S FORWARD").second.lines().filter { !it.startsWith("-P") }
        assertEquals(FirewallManager.expectedForward(both), fwd.take(4))
        val inp = phone("iptables -w -S INPUT").second.lines().filter { !it.startsWith("-P") }
        assertEquals(FirewallManager.expectedInput(both), inp.take(2))
        assertFalse("pending Ethernet client must be dropped", reach("D", 80))
        assertFalse("pending Ethernet client gets no DNS", dnsWorksD())
        assertTrue(reach("A", 80))
        // approve D
        assertTrue(FirewallManager.apply(FwPolicy(both, true, listOf(tB), listOf(tA, tC, tD)), ensureJumps = true))
        assertTrue("approved Ethernet client is online", reach("D", 80))
        assertTrue(dnsWorksD())
        assertFalse("approved Ethernet client still goes through SocialGate", reach("D", 9999))
        // block D explicitly (non-whitelist mode)
        assertTrue(FirewallManager.apply(FwPolicy(both, false, listOf(tB, tD), listOf(tA, tC)), ensureJumps = false))
        assertFalse("blocked Ethernet client must be cut", reach("D", 80))
        assertTrue(reach("C", 80))
        assertEquals("SocialGate / tethering rules must be untouched", before, sgSnapshot())
        println(phone("iptables -w -L HOTSPOT_GUARD -n -v").second)
    }

    @Test fun u3_snifferOnBothInterfaces() {
        assumeTrue(enabled)
        val bin = File(System.getenv("HG_SNIFF_BIN") ?: "")
        assumeTrue("host build of hgsniff not provided", bin.canExecute())
        runBlocking { FirewallManager.teardown() }
        val p = ProcessBuilder("ip", "netns", "exec", "hg-phone", bin.absolutePath, "sniff", "eth0", "wlan0").start()
        val lines = mutableListOf<String>()
        val t = Thread { p.inputStream.bufferedReader().forEachLine { synchronized(lines) { lines += it } } }.apply { start() }
        Thread.sleep(500)
        for ((c, dst, name) in listOf(Triple("B", "192.168.43.1", "youtube"), Triple("D", "192.168.50.1", "netflix"))) {
            sh(
                "ip netns exec hg-c$c python3 -c \"import socket,struct;" +
                    "q=struct.pack('>HHHHHH',1,256,1,0,0,0)+b'\\x07$name\\x03com\\x00'+struct.pack('>HH',1,1);" +
                    "socket.socket(socket.AF_INET,socket.SOCK_DGRAM).sendto(q,('$dst',53))\""
            )
        }
        Thread.sleep(800)
        p.destroy(); t.join(2000)
        val got = synchronized(lines) { lines.toList() }
        println(got)
        assertTrue(got.any { it.startsWith("READY\teth0") })
        assertTrue(got.any { it.startsWith("READY\twlan0") })
        assertTrue(got.contains("D\t$B\t192.168.43.11\tyoutube.com"))
        assertTrue(got.contains("D\t$D\t192.168.50.10\tnetflix.com"))
    }

    @Test fun u4_switchBackToWifiOnlyRemovesEthernetJumps() = runBlocking {
        assumeTrue(enabled)
        val before = sgSnapshot()
        assertTrue(FirewallManager.apply(FwPolicy(listOf("wlan0", "eth0"), false, emptyList(), emptyList()), ensureJumps = true))
        assertTrue(FirewallManager.apply(policy(false, emptyList(), emptyList()), ensureJumps = true))
        val fwd = phone("iptables -w -S FORWARD").second
        assertFalse(fwd.contains("eth0 -j HOTSPOT_GUARD"))
        assertEquals(2, fwd.lines().count { it.endsWith("-j HOTSPOT_GUARD") })
        // no tethering at all -> no jumps, chains stay for a fast restart
        assertTrue(FirewallManager.apply(FwPolicy(emptyList(), true, emptyList(), emptyList()), ensureJumps = true))
        assertFalse(phone("iptables -w -S FORWARD; iptables -w -S INPUT").second.contains("-j HOTSPOT_GUARD"))
        assertTrue(FirewallManager.teardown())
        assertEquals(before, sgSnapshot())
        assertTrue(reach("D", 80))
    }
}
