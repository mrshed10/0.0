package com.hotspotguard.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.hotspotguard.HotspotGuardApp
import com.hotspotguard.data.Access
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

private val receiverScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

private fun BroadcastReceiver.async(block: suspend () -> Unit) {
    val pending = goAsync()
    receiverScope.launch {
        try { block() } finally { pending.finish() }
    }
}

/** Reapplies HOTSPOT_GUARD after boot / app update when protection was on. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED && intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        async {
            val engine = HotspotGuardApp.instance.engine
            if (engine.settings.get().protectionEnabled) {
                GuardService.start(context, force = true)
                engine.cycle(force = true)
            }
        }
    }
}

/** Fires exactly when the earliest access timer ends; revokes it right away, even in Doze. */
class ExpiryAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        async {
            val engine = HotspotGuardApp.instance.engine
            if (engine.settings.get().protectionEnabled) {
                engine.cycle()
                GuardService.start(context)
            }
        }
    }
}

/** "سماح" / "حظر" buttons on the new-device notification. */
class DeviceActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val mac = intent.getStringExtra(EXTRA_MAC) ?: return
        val access = when (intent.action) {
            ACTION_ALLOW -> Access.ALLOWED
            ACTION_BLOCK -> Access.BLOCKED
            else -> return
        }
        async {
            val engine = HotspotGuardApp.instance.engine
            engine.setAccess(mac, access, null)
            engine.cycle()
        }
    }

    companion object {
        const val ACTION_ALLOW = "com.hotspotguard.ALLOW"
        const val ACTION_BLOCK = "com.hotspotguard.BLOCK"
        const val EXTRA_MAC = "mac"
    }
}
