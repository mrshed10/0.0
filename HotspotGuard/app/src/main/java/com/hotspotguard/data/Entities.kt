package com.hotspotguard.data

import androidx.room.ColumnInfo
import androidx.room.Entity
import androidx.room.Index
import androidx.room.PrimaryKey

/** Link state as seen in /proc/net/arp on the hotspot interface. */
object LinkState {
    const val OFFLINE = 0
    const val STALE = 1   // ARP flags 0x0 (incomplete / stale)
    const val ACTIVE = 2  // ARP flags 0x2 (complete)
}

/** What the user decided for a device. */
object Access {
    const val PENDING = 0 // never approved: allowed normally, blocked in whitelist (default-deny) mode
    const val ALLOWED = 1
    const val BLOCKED = 2
}

@Entity(tableName = "devices")
data class Device(
    @PrimaryKey val mac: String,
    val nickname: String = "",
    val hostname: String = "",
    val vendorClass: String = "",
    val lastIp: String = "",
    /** Space separated IPv6 addresses currently known for this MAC (from the neighbour table). */
    val ipv6: String = "",
    val linkState: Int = LinkState.OFFLINE,
    val access: Int = Access.PENDING,
    /** Epoch millis when access ends; null = permanent / unlimited. */
    val expiresAt: Long? = null,
    /** True when access was revoked because the timer ran out. */
    val expired: Boolean = false,
    val firstSeen: Long = System.currentTimeMillis(),
    val lastSeen: Long = System.currentTimeMillis(),
    /** Tethering interface the device was last seen on (wlan0, eth0, usb0...). */
    @ColumnInfo(defaultValue = "")
    val iface: String = "",
) {
    val displayName: String
        get() = nickname.ifBlank { hostname.ifBlank { mac.uppercase() } }

    /** Effective decision used to build HOTSPOT_GUARD rules. */
    fun isBlocked(whitelistMode: Boolean, now: Long = System.currentTimeMillis()): Boolean = when (access) {
        Access.BLOCKED -> true
        Access.ALLOWED -> expiresAt != null && now >= expiresAt
        else -> whitelistMode
    }
}

@Entity(
    tableName = "domain_log",
    indices = [Index(value = ["mac", "timestamp"]), Index(value = ["timestamp"])],
)
data class DomainHit(
    @PrimaryKey(autoGenerate = true) val id: Long = 0,
    val mac: String,
    val ip: String,
    val domain: String,
    /** 'D' = DNS query, 'S' = TLS SNI */
    val source: String,
    val timestamp: Long,
)

@Entity(tableName = "settings")
data class SettingEntry(
    @PrimaryKey val key: String,
    val value: String,
)

data class DomainCount(val mac: String, val count: Int)
