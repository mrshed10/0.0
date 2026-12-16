package com.routerremote.service

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.routerremote.core.Settings

/**
 * Starts the remote after boot. LOCKED_BOOT_COMPLETED (direct boot) lets it come up before the
 * first unlock, so the lock-screen PIN can be entered remotely on a headless router.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_LOCKED_BOOT_COMPLETED, Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED, "android.intent.action.QUICKBOOT_POWERON" -> {
                val s = Settings(context)
                if (s.autoStart && s.serviceWanted) {
                    try { RemoteService.start(context) } catch (t: Throwable) { ServiceState.log("boot start failed: $t") }
                }
            }
        }
    }
}
