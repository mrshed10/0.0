package com.routerremote.core

import android.content.Context
import android.content.SharedPreferences
import java.security.SecureRandom

/**
 * App settings, stored in device-protected storage so the server can start right after a reboot,
 * before the phone is unlocked for the first time (LOCKED_BOOT_COMPLETED).
 */
class Settings(context: Context) {
    private val prefs: SharedPreferences =
        context.createDeviceProtectedStorageContext().getSharedPreferences("settings", Context.MODE_PRIVATE)

    init {
        if (!prefs.contains(K_PASS_HASH)) {
            // First run: random 6-digit PIN, shown in the app until the user changes it.
            val pin = (SecureRandom().nextInt(900_000) + 100_000).toString()
            prefs.edit().putString(K_INITIAL_PIN, pin).putString(K_PASS_HASH, PasswordHasher.hash(pin)).apply()
        }
    }

    val passwordHash: String get() = prefs.getString(K_PASS_HASH, "")!!
    /** Non-null only while the auto-generated PIN is still in use. */
    val initialPin: String? get() = prefs.getString(K_INITIAL_PIN, null)

    fun setPassword(pw: String) {
        prefs.edit().putString(K_PASS_HASH, PasswordHasher.hash(pw)).remove(K_INITIAL_PIN).apply()
    }

    var restrictLocal: Boolean
        get() = prefs.getBoolean("restrict_local", true)
        set(v) = prefs.edit().putBoolean("restrict_local", v).apply()
    var httpEnabled: Boolean
        get() = prefs.getBoolean("http_enabled", true)
        set(v) = prefs.edit().putBoolean("http_enabled", v).apply()
    var httpsEnabled: Boolean
        get() = prefs.getBoolean("https_enabled", true)
        set(v) = prefs.edit().putBoolean("https_enabled", v).apply()
    var httpPort: Int
        get() = prefs.getInt("http_port", 8080)
        set(v) = prefs.edit().putInt("http_port", v).apply()
    var httpsPort: Int
        get() = prefs.getInt("https_port", 8443)
        set(v) = prefs.edit().putInt("https_port", v).apply()
    var autoStart: Boolean
        get() = prefs.getBoolean("auto_start", true)
        set(v) = prefs.edit().putBoolean("auto_start", v).apply()
    var keepAwake: Boolean
        get() = prefs.getBoolean("keep_awake", false)
        set(v) = prefs.edit().putBoolean("keep_awake", v).apply()
    var serviceWanted: Boolean
        get() = prefs.getBoolean("service_wanted", true)
        set(v) = prefs.edit().putBoolean("service_wanted", v).apply()

    /** Max long side of the video; 0 = native resolution. */
    var maxSize: Int
        get() = prefs.getInt("max_size", 1280)
        set(v) = prefs.edit().putInt("max_size", v).apply()
    var bitrate: Int
        get() = prefs.getInt("bitrate", 6_000_000)
        set(v) = prefs.edit().putInt("bitrate", v).apply()
    var fps: Int
        get() = prefs.getInt("fps", 60)
        set(v) = prefs.edit().putInt("fps", v).apply()
    var adaptive: Boolean
        get() = prefs.getBoolean("adaptive", true)
        set(v) = prefs.edit().putBoolean("adaptive", v).apply()
    /** auto | shell | system | root — the uid the daemon runs as (always launched through su). */
    var daemonIdentity: String
        get() = prefs.getString("daemon_identity", "auto")!!
        set(v) = prefs.edit().putString("daemon_identity", v).apply()
    /** Create the capture display as "secure" (needs system/root identity) to see FLAG_SECURE windows. */
    var secureCapture: Boolean
        get() = prefs.getBoolean("secure_capture", false)
        set(v) = prefs.edit().putBoolean("secure_capture", v).apply()

    var guardPackage: String
        get() = prefs.getString("guard_pkg", "com.hotspotguard")!!
        set(v) = prefs.edit().putString("guard_pkg", v.trim()).apply()
    var socialGatePackage: String
        get() = prefs.getString("socialgate_pkg", "com.socialgate")!!
        set(v) = prefs.edit().putString("socialgate_pkg", v.trim()).apply()

    /** Persisted sessions: "sha256(token):expiryMillis" entries. */
    var sessions: Set<String>
        get() = prefs.getStringSet("sessions", emptySet())!!
        set(v) = prefs.edit().putStringSet("sessions", v).apply()

    companion object {
        private const val K_PASS_HASH = "pass_hash"
        private const val K_INITIAL_PIN = "initial_pin"
    }
}
