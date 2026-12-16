package com.hotspotguard.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.PowerManager
import android.util.Log
import androidx.lifecycle.LifecycleService
import androidx.lifecycle.lifecycleScope
import com.hotspotguard.HotspotGuardApp
import com.hotspotguard.core.Notifier
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/**
 * Foreground service that keeps enforcement live: runs a [com.hotspotguard.core.GuardEngine]
 * cycle every few seconds (and immediately on UI actions / hotspot state changes).
 * The iptables rules themselves live in the kernel, so protection stays in force even if this
 * process dies; the service is what notices new devices, expiries and hotspot restarts.
 */
class GuardService : LifecycleService() {
    private var loop: Job? = null
    private var wakeLock: PowerManager.WakeLock? = null

    private val apReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            // WIFI_AP_STATE_CHANGED: 13 = enabled. Re-ensure rules once wlan0 is up.
            val state = intent.getIntExtra("wifi_state", -1)
            Log.i(TAG, "${intent.action} state -> $state")
            val engine = HotspotGuardApp.instance.engine
            lifecycleScope.launch {
                engine.kick(force = true)
                delay(2_000)
                engine.kick(force = true)
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        val n = Notifier.serviceNotification(this, "جارٍ التشغيل…")
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(Notifier.ID_SERVICE, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(Notifier.ID_SERVICE, n)
        }
        // Wi-Fi hotspot on/off, and any tethering change (Ethernet adapter, USB, Bluetooth).
        val filter = IntentFilter("android.net.wifi.WIFI_AP_STATE_CHANGED").apply {
            addAction("android.net.conn.TETHER_STATE_CHANGED")
        }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(apReceiver, filter, RECEIVER_EXPORTED)
        else registerReceiver(apReceiver, filter)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)
        if (loop?.isActive != true) {
            val engine = HotspotGuardApp.instance.engine
            loop = lifecycleScope.launch {
                var force = true
                while (isActive) {
                    val s = engine.settings.get()
                    if (!s.protectionEnabled) {
                        engine.shutdown()
                        stopSelf()
                        break
                    }
                    holdWake { engine.cycle(force) }
                    var wait = if (engine.status.value.ifaceUp) POLL_MS else IDLE_POLL_MS
                    // wake right at the next timer expiry (+50 ms) so access ends on the second
                    engine.nextExpiryAt?.let { wait = (it - System.currentTimeMillis() + 50).coerceIn(50, wait) }
                    force = engine.awaitKick(wait)
                }
            }
        } else {
            HotspotGuardApp.instance.engine.kick(force = intent?.getBooleanExtra(EXTRA_FORCE, false) == true)
        }
        return START_STICKY
    }

    private suspend fun holdWake(block: suspend () -> Unit) {
        val wl = wakeLock ?: getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "HotspotGuard:cycle").also { wakeLock = it }
        wl.acquire(30_000)
        try { block() } finally { if (wl.isHeld) wl.release() }
    }

    override fun onDestroy() {
        runCatching { unregisterReceiver(apReceiver) }
        loop?.cancel()
        super.onDestroy()
    }

    companion object {
        private const val TAG = "GuardService"
        private const val POLL_MS = 3_000L
        private const val IDLE_POLL_MS = 10_000L
        const val EXTRA_FORCE = "force"

        fun start(ctx: Context, force: Boolean = false) {
            val i = Intent(ctx, GuardService::class.java).putExtra(EXTRA_FORCE, force)
            runCatching { ctx.startForegroundService(i) }
                .onFailure { Log.w(TAG, "cannot start service now", it) }
        }

        fun stop(ctx: Context) {
            ctx.stopService(Intent(ctx, GuardService::class.java))
        }
    }
}
