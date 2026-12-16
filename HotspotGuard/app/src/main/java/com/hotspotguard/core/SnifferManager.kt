package com.hotspotguard.core

import com.hotspotguard.data.DomainDao
import com.hotspotguard.data.DomainHit
import com.hotspotguard.data.GuardSettings
import com.hotspotguard.root.RootShell
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.util.concurrent.ConcurrentHashMap

/** Decides which observed names are worth logging. */
object DomainFilter {
    private val LOCAL_SUFFIXES = listOf(
        ".local", ".arpa", ".lan", ".home", ".internal", ".localdomain", ".localhost", ".intranet", ".corp",
    )
    private val IPV4_LIKE = Regex("^[0-9.]+$")

    fun accept(domain: String): Boolean {
        if (domain.length < 4 || !domain.contains('.')) return false   // single-label = LAN chatter
        if (IPV4_LIKE.matches(domain)) return false
        if (domain.startsWith("_")) return false                          // _dns-sd._udp etc.
        if (domain == "wpad" || domain.startsWith("wpad.")) return false
        return LOCAL_SUFFIXES.none { domain.endsWith(it) }
    }
}

/**
 * Runs `libhgsniff.so sniff <iface>...` as root (read-only AF_PACKET + BPF) and turns its output into
 * deduplicated [DomainHit] rows. One hit per (device, domain) per [DEDUP_MS].
 */
class SnifferManager(
    private val helperPath: String,
    private val domains: DomainDao,
    private val onDhcp: (mac: String, ip: String?, host: String?, vendor: String?) -> Unit,
) {
    companion object {
        private const val TAG = "Sniffer"
        const val DEDUP_MS = 30_000L
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Mutex()
    private var job: Job? = null
    private var process: Process? = null
    private var runningIfaces: List<String>? = null
    private val lastSeen = ConcurrentHashMap<String, Long>()
    private val pending = ArrayList<DomainHit>()

    @Volatile
    var running = false
        private set

    @Volatile
    var lastError: String? = null
        private set

    /** Sniffs all given interfaces with one helper process; restarts it when the set changes. */
    suspend fun ensureRunning(ifaces: List<String>) = lock.withLock {
        val want = ifaces.filter { GuardSettings.IFACE_RE.matches(it) }.distinct().sorted().take(8)
        if (want.isEmpty()) { stopLocked(); return@withLock }
        if (job?.isActive == true && runningIfaces == want) return@withLock
        stopLocked()
        runningIfaces = want
        job = scope.launch { loop(want) }
    }

    suspend fun stop() = lock.withLock { stopLocked() }

    private suspend fun stopLocked() {
        job?.cancel()
        job = null
        runCatching { process?.destroy() }
        process = null
        runningIfaces = null
        running = false
        RootShell.run("pkill -f 'libhgsniff.so sniff' 2>/dev/null; true")
    }

    private suspend fun loop(ifaces: List<String>) {
        var backoff = 2_000L
        while (currentCoroutineContext().isActive) {
            RootShell.run("pkill -f 'libhgsniff.so sniff' 2>/dev/null; chmod 755 ${RootShell.quote(helperPath)} 2>/dev/null; true")
            val started = System.currentTimeMillis()
            try {
                val p = ProcessBuilder("su", "-c", "exec ${RootShell.quote(helperPath)} sniff ${ifaces.joinToString(" ")}")
                    .redirectErrorStream(true).start()
                process = p
                p.inputStream.bufferedReader().useLines { lines ->
                    for (line in lines) {
                        handleLine(line)
                    }
                }
                val code = p.waitFor()
                lastError = "sniffer exited ($code)"
            } catch (e: Exception) {
                lastError = e.message
                L.w(TAG, "sniffer failed", e)
            } finally {
                running = false
                flush()
            }
            if (System.currentTimeMillis() - started > 60_000) backoff = 2_000L
            delay(backoff)
            backoff = (backoff * 2).coerceAtMost(60_000L)
        }
    }

    private suspend fun handleLine(line: String) {
        val p = line.split('\t')
        when (p[0]) {
            "READY" -> { running = true; lastError = null }
            "." -> flush()
            "D", "S" -> if (p.size >= 4) {
                val mac = Net.normMac(p[1]) ?: return
                val ip = p[2]
                val domain = p[3].trim().lowercase()
                if (!DomainFilter.accept(domain)) return
                val now = System.currentTimeMillis()
                val key = "$mac|$domain"
                val prev = lastSeen[key]
                if (prev != null && now - prev < DEDUP_MS) return
                lastSeen[key] = now
                synchronized(pending) { pending += DomainHit(mac = mac, ip = ip, domain = domain, source = p[0], timestamp = now) }
                if (lastSeen.size > 5000) lastSeen.entries.removeIf { now - it.value > DEDUP_MS }
                if (pending.size >= 40) flush()
            }
            "H" -> if (p.size >= 5) {
                val mac = Net.normMac(p[1]) ?: return
                onDhcp(mac, p[2].takeIf { Net.isV4(it) }, p[3].takeIf { it != "-" }, p[4].takeIf { it != "-" })
            }
            else -> if (line.startsWith("hgsniff")) { lastError = line; L.w(TAG, line) }
        }
    }

    private suspend fun flush() {
        val batch = synchronized(pending) { if (pending.isEmpty()) return; ArrayList(pending).also { pending.clear() } }
        runCatching { domains.insertAll(batch) }.onFailure { L.w(TAG, "insert failed", it) }
    }
}
