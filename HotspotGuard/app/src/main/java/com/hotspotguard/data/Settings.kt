package com.hotspotguard.data

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

/** All app settings, persisted as key/value rows in the Room `settings` table. */
data class GuardSettings(
    val protectionEnabled: Boolean = false,
    val whitelistMode: Boolean = false,
    /** Detect active tethering interfaces (Wi-Fi hotspot, Ethernet, USB) automatically. */
    val autoIface: Boolean = true,
    /** Manual interface list (comma separated), used only when [autoIface] is off. */
    val iface: String = "wlan0",
    /** Disable tethering hardware/BPF offload so every packet passes through netfilter. */
    val disableOffload: Boolean = true,
    val notifyNewDevices: Boolean = true,
    val domainMonitor: Boolean = true,
    val logRetentionDays: Int = 30,
    /** Original offload values captured before we changed them ("" = not captured). */
    val savedOffloadState: String = "",
) {
    companion object {
        const val K_PROTECTION = "protection_enabled"
        const val K_WHITELIST = "whitelist_mode"
        const val K_IFACE = "iface"
        const val K_AUTO_IFACE = "auto_iface"
        const val K_OFFLOAD = "disable_offload"
        const val K_NOTIFY = "notify_new"
        const val K_DOMAINS = "domain_monitor"
        const val K_RETENTION = "log_retention_days"
        const val K_SAVED_OFFLOAD = "saved_offload_state"

        fun from(entries: List<SettingEntry>): GuardSettings {
            val m = entries.associate { it.key to it.value }
            val d = GuardSettings()
            return GuardSettings(
                protectionEnabled = m[K_PROTECTION]?.toBoolean() ?: d.protectionEnabled,
                whitelistMode = m[K_WHITELIST]?.toBoolean() ?: d.whitelistMode,
                autoIface = m[K_AUTO_IFACE]?.toBoolean() ?: d.autoIface,
                iface = m[K_IFACE]?.let { parseIfaces(it) }?.takeIf { it.isNotEmpty() }?.joinToString(",") ?: d.iface,
                disableOffload = m[K_OFFLOAD]?.toBoolean() ?: d.disableOffload,
                notifyNewDevices = m[K_NOTIFY]?.toBoolean() ?: d.notifyNewDevices,
                domainMonitor = m[K_DOMAINS]?.toBoolean() ?: d.domainMonitor,
                logRetentionDays = m[K_RETENTION]?.toIntOrNull()?.coerceIn(1, 365) ?: d.logRetentionDays,
                savedOffloadState = m[K_SAVED_OFFLOAD] ?: d.savedOffloadState,
            )
        }

        val IFACE_RE = Regex("^[A-Za-z0-9_][A-Za-z0-9_.-]{0,14}$")

        /** "wlan0, eth0" -> [wlan0, eth0]; invalid names are dropped. */
        fun parseIfaces(raw: String): List<String> =
            raw.split(',', ' ', ';').map { it.trim() }.filter { it.isNotEmpty() && IFACE_RE.matches(it) }.distinct().take(8)
    }

    val manualIfaces: List<String> get() = parseIfaces(iface)
}

class SettingsStore(private val dao: SettingsDao) {
    val flow: Flow<GuardSettings> = dao.observeAll().map { GuardSettings.from(it) }
    suspend fun get(): GuardSettings = GuardSettings.from(dao.all())
    suspend fun put(key: String, value: Any) = dao.put(SettingEntry(key, value.toString()))
}
