package com.hotspotguard.core

import android.content.Context
import com.hotspotguard.data.Access
import com.hotspotguard.data.AppDatabase
import com.hotspotguard.data.Device
import com.hotspotguard.data.GuardSettings
import com.hotspotguard.data.LinkState
import com.hotspotguard.data.SettingsStore
import com.hotspotguard.root.RootShell
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import java.util.concurrent.ConcurrentHashMap

data class EngineStatus(
    val root: Boolean? = null,
    val active: Boolean = false,
    val ifaceUp: Boolean = false,
    val rulesApplied: Boolean = false,
    val connected: Int = 0,
    val blocked: Int = 0,
    val snifferRunning: Boolean = false,
    val macMatch: Boolean? = null,
    val error: String? = null,
    val lastCycle: Long = 0,
    /** Offload was just switched off while the hotspot was running: a hotspot restart is needed. */
    val restartHotspotNeeded: Boolean = false,
    /** Tethering interfaces currently up and protected (wlan0, eth0, usb0...). */
    val activeIfaces: List<String> = emptyList(),
    /** Auto-detection is on (vs. a manual interface list). */
    val autoIface: Boolean = true,
)

/**
 * Single source of truth for enforcement. One [cycle] = scan hotspot clients -> merge into Room ->
 * revoke expired timers -> rebuild HOTSPOT_GUARD -> cut connections of newly blocked clients ->
 * (re)start the domain sniffer -> schedule the next expiry alarm. Serialized by a mutex so the
 * service loop, alarms, boot and UI actions can all call it safely.
 */
class GuardEngine(private val ctx: Context, private val db: AppDatabase, val settings: SettingsStore) {
    companion object {
        private const val TAG = "GuardEngine"
        private const val ENSURE_JUMPS_EVERY_MS = 30_000L
        private const val PRUNE_EVERY_MS = 3_600_000L
        private const val DETECT_EVERY_MS = 15_000L
    }

    private val mutex = Mutex()
    private val kicks = Channel<Boolean>(Channel.CONFLATED)
    private val _status = MutableStateFlow(EngineStatus())
    val status: StateFlow<EngineStatus> = _status

    val helperPath: String = File(ctx.applicationInfo.nativeLibraryDir, "libhgsniff.so").absolutePath

    private val dhcpInfo = ConcurrentHashMap<String, Pair<String?, String?>>()
    val sniffer = SnifferManager(helperPath, db.domains()) { mac, _, host, vendor ->
        dhcpInfo[mac] = host to vendor
        kick()
    }

    private var lastPolicy: FwPolicy? = null
    private var lastEnsure = 0L
    private var lastPrune = 0L
    private var prevBlocked: Set<String> = emptySet()
    private var prevUpIfaces: Set<String> = emptySet()
    private var detectedIfaces: List<String> = emptyList()
    private var lastDetect = 0L
    private var installed = false
    private var rootPrepared = false
    private var lastServiceText = ""
    private var offloadApplied = false
    private var restartHotspotNeeded = false

    /** Earliest pending access expiry (epoch ms), so the service can wake exactly then. */
    @Volatile
    var nextExpiryAt: Long? = null
        private set

    /** Ask the engine to run a cycle soon (UI action, hotspot event, DHCP hostname...). */
    fun kick(force: Boolean = false) { kicks.trySend(force) }

    /** Waits up to [ms] for a kick; returns whether a forced cycle was requested. */
    suspend fun awaitKick(ms: Long): Boolean = withTimeoutOrNull(ms) { kicks.receive() } ?: false

    suspend fun cycle(force: Boolean = false) = mutex.withLock {
        try {
            cycleLocked(force)
        } catch (e: Exception) {
            L.e(TAG, "cycle failed", e)
            _status.value = _status.value.copy(error = e.message)
        }
    }

    private suspend fun cycleLocked(forceIn: Boolean) {
        val s = settings.get()
        if (!s.protectionEnabled) {
            if (installed || forceIn) teardownLocked(s)
            return
        }
        if (RootShell.available != true && !RootShell.checkRoot()) {
            _status.value = EngineStatus(root = false, error = "لم يتم منح صلاحية الروت (Magisk)")
            return
        }
        if (!rootPrepared) {
            rootPrepared = true
            // Keep our alarms/service alive in Doze: whitelist ourselves (only affects this app).
            RootShell.run(
                "dumpsys deviceidle whitelist +${ctx.packageName} >/dev/null 2>&1\n" +
                    "appops set ${ctx.packageName} SCHEDULE_EXACT_ALARM allow >/dev/null 2>&1\n" +
                    "chmod 755 ${RootShell.quote(helperPath)} 2>/dev/null; true"
            )
        }
        val now0 = System.currentTimeMillis()
        // Interfaces to guard: auto-detected tethering downstreams, or the manual list.
        val ifaces = if (s.autoIface) {
            if (forceIn || detectedIfaces.isEmpty() || now0 - lastDetect > DETECT_EVERY_MS) {
                TetherDetector.detect()?.let { d ->
                    if (d != detectedIfaces) L.i(TAG, "tethering interfaces: $d")
                    detectedIfaces = d
                    lastDetect = now0
                }
            }
            detectedIfaces
        } else {
            s.manualIfaces
        }
        if (s.disableOffload && !offloadApplied) {
            // Re-assert once per process (the system or a DeviceConfig sync may have reset it).
            val wasOff = FirewallManager.offloadDisabledNow()
            val saved = FirewallManager.disableOffload(s.savedOffloadState)
            if (saved != s.savedOffloadState) settings.put(GuardSettings.K_SAVED_OFFLOAD, saved)
            offloadApplied = true
            if (!wasOff && HotspotScanner.anyUp(ifaces)) restartHotspotNeeded = true
        } else if (!s.disableOffload && s.savedOffloadState.isNotEmpty()) {
            FirewallManager.restoreOffload(s.savedOffloadState)
            settings.put(GuardSettings.K_SAVED_OFFLOAD, "")
            offloadApplied = false
        }

        val now = System.currentTimeMillis()
        val scan = HotspotScanner.scan(ifaces)
        val dao = db.devices()

        // ---- merge scan into Room --------------------------------------------------------
        val existing = dao.all().associateBy { it.mac }
        val newcomers = mutableListOf<Device>()
        suspend fun observe(old: Device?, fresh: Device) {
            if (old == null) {
                if (dao.insertNew(fresh) != -1L) newcomers += fresh
                return
            }
            // lastSeen alone is refreshed at most once a minute to limit DB writes
            val sameObs = old.lastIp == fresh.lastIp && old.linkState == fresh.linkState && old.ipv6 == fresh.ipv6 &&
                old.hostname == fresh.hostname && old.vendorClass == fresh.vendorClass && old.iface == fresh.iface
            if (sameObs && fresh.lastSeen - old.lastSeen < 60_000) return
            dao.updateObserved(fresh.mac, fresh.lastIp, fresh.linkState, fresh.ipv6, fresh.hostname, fresh.vendorClass, fresh.lastSeen, fresh.iface)
        }
        if (scan.ok) {
            for ((mac, c) in scan.clients) {
                val dh = dhcpInfo[mac]
                val old = existing[mac]
                val base = old ?: Device(mac = mac, firstSeen = now, lastSeen = now)
                observe(
                    old,
                    base.copy(
                        lastIp = c.ip,
                        linkState = c.linkState,
                        ipv6 = scan.ipv6[mac]?.sorted()?.joinToString(" ") ?: base.ipv6,
                        hostname = dh?.first ?: scan.leaseHostnames[mac] ?: base.hostname,
                        vendorClass = dh?.second ?: base.vendorClass,
                        lastSeen = if (c.linkState == LinkState.ACTIVE) now else base.lastSeen,
                        iface = c.iface.ifEmpty { base.iface },
                    ),
                )
            }
            for (d in existing.values) {
                if (d.mac !in scan.clients && d.mac !in scan.ipv6 && d.linkState != LinkState.OFFLINE) {
                    dao.setLinkState(d.mac, LinkState.OFFLINE)
                }
            }
            // IPv6-only neighbours we have not seen over ARP yet
            for ((mac, addrs) in scan.ipv6) {
                if (mac in scan.clients) continue
                val old = existing[mac]
                val v6 = addrs.sorted().joinToString(" ")
                val ifc = scan.ipv6Iface[mac].orEmpty()
                if (old == null) {
                    observe(null, Device(mac = mac, ipv6 = v6, linkState = LinkState.ACTIVE, firstSeen = now, lastSeen = now, iface = ifc))
                } else {
                    observe(old, old.copy(ipv6 = v6, linkState = LinkState.ACTIVE, lastSeen = now, iface = ifc.ifEmpty { old.iface }))
                }
            }
        }

        // ---- timers ------------------------------------------------------------------------
        for (d in dao.dueExpired(now)) {
            if (dao.markExpired(d.mac, now) == 0) continue
            Notifier.expired(ctx, d)
            L.i(TAG, "access expired for ${d.mac}")
        }

        // ---- firewall ----------------------------------------------------------------------
        val devices = dao.all()
        val blockedDevs = devices.filter { it.isBlocked(s.whitelistMode, now) }
        val allowedDevs = devices.filter { !it.isBlocked(s.whitelistMode, now) }
        fun Device.target() = FwTarget(mac, lastIp.takeIf { Net.isV4(it) }, ipv6.split(' ').filter { Net.isGlobalV6(it) })
        val policy = FwPolicy(
            ifaces = ifaces,
            whitelistMode = s.whitelistMode,
            blocked = blockedDevs.map { it.target() },
            allowed = allowedDevs.map { it.target() },
        )
        val upSet = scan.upIfaces.toSet()
        // an interface came up (hotspot / Ethernet started): re-assert our jumps at the top now
        val ifaceCameUp = scan.ok && (upSet - prevUpIfaces).isNotEmpty()
        if (scan.ok && !scan.ifaceUp) restartHotspotNeeded = false // tethering went down: next start is offload-free
        if (scan.ok) prevUpIfaces = upSet
        val ensure = forceIn || ifaceCameUp || !installed || now - lastEnsure > ENSURE_JUMPS_EVERY_MS
        var ok = true
        if (policy != lastPolicy || ensure) {
            ok = FirewallManager.apply(policy, ensureJumps = ensure)
            if (ok) lastPolicy = policy else lastPolicy = null
            if (ensure) lastEnsure = now
            installed = true
        }
        val blockedMacs = blockedDevs.map { it.mac }.toSet()
        val fresh = blockedDevs.filter { it.mac !in prevBlocked }
        if (fresh.isNotEmpty()) {
            val addrs = fresh.flatMap { d -> listOfNotNull(d.lastIp.ifBlank { null }) + d.ipv6.split(' ') + scan.ipv6Neigh[d.mac].orEmpty() }
            // 1) cut conntrack (removes conntrack-based IPv4 offload, BPF and IPA hardware)
            FirewallManager.killConnections(helperPath, addrs)
            // 2) drop neighbour entries (removes neighbour-based IPv6 offload rules)
            FirewallManager.purgeNeighbors(ifaces, addrs)
        }
        // Blocked clients must never keep a valid IPv6 neighbour entry (offload keys on it).
        // HOTSPOT_GUARD_IN stops re-learning; purge anything that still slipped in.
        val stale6 = blockedDevs.filter { it.mac !in fresh.map { f -> f.mac } }.flatMap { scan.ipv6Neigh[it.mac].orEmpty() }
        if (stale6.isNotEmpty()) FirewallManager.purgeNeighbors(ifaces, stale6)
        prevBlocked = blockedMacs

        // ---- notifications for newcomers ----------------------------------------------------
        if (s.notifyNewDevices) newcomers.forEach { Notifier.newDevice(ctx, it, s.whitelistMode) }

        // ---- sniffer -----------------------------------------------------------------------
        if (s.domainMonitor && scan.ifaceUp) sniffer.ensureRunning(scan.upIfaces) else sniffer.stop()

        // ---- housekeeping ------------------------------------------------------------------
        nextExpiryAt = dao.nextExpiry(now)
        ExpiryAlarm.schedule(ctx, nextExpiryAt)
        if (now - lastPrune > PRUNE_EVERY_MS) {
            lastPrune = now
            db.domains().pruneBefore(now - s.logRetentionDays * 86_400_000L)
        }

        val connected = devices.count { it.linkState == LinkState.ACTIVE }
        val blockedOnline = blockedDevs.count { it.linkState != LinkState.OFFLINE }
        _status.value = EngineStatus(
            root = true, active = true, ifaceUp = scan.ifaceUp, rulesApplied = ok,
            connected = connected, blocked = blockedOnline, snifferRunning = sniffer.running,
            macMatch = FirewallManager.macMatchSupported,
            error = FirewallManager.lastError ?: if (!scan.ok) "تعذّر قراءة جدول ARP" else null,
            lastCycle = now,
            restartHotspotNeeded = restartHotspotNeeded && scan.ifaceUp,
            activeIfaces = scan.upIfaces,
            autoIface = s.autoIface,
        )
        val text = buildString {
            append(TetherDetector.statusText(scan.upIfaces))
            append(" • متصل: $connected • محظور: $blockedOnline")
            if (s.whitelistMode) append(" • قائمة بيضاء")
        }
        if (text != lastServiceText) { lastServiceText = text; Notifier.updateService(ctx, text) }
    }

    /** Called when the user turns protection off: remove only HOTSPOT_GUARD and stop sniffing. */
    suspend fun shutdown() = mutex.withLock { teardownLocked(settings.get()) }

    private suspend fun teardownLocked(s: GuardSettings) {
        sniffer.stop()
        if (RootShell.available == true || RootShell.checkRoot()) {
            FirewallManager.teardown()
            if (s.savedOffloadState.isNotEmpty()) {
                FirewallManager.restoreOffload(s.savedOffloadState)
                settings.put(GuardSettings.K_SAVED_OFFLOAD, "")
            }
        }
        ExpiryAlarm.schedule(ctx, null)
        installed = false
        offloadApplied = false
        restartHotspotNeeded = false
        nextExpiryAt = null
        lastPolicy = null
        prevBlocked = emptySet()
        prevUpIfaces = emptySet()
        detectedIfaces = emptyList()
        lastDetect = 0L
        _status.value = EngineStatus(root = RootShell.available, active = false)
    }

    // ---- user actions (all followed by an immediate cycle) -----------------------------------

    suspend fun setAccess(mac: String, access: Int, expiresAt: Long? = null) {
        db.devices().setAccess(mac, access, if (access == Access.ALLOWED) expiresAt else null)
        Notifier.cancelFor(ctx, mac)
        kick()
    }
}
