package com.routerremote.service

import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import android.telephony.CellSignalStrengthLte
import android.telephony.CellSignalStrengthNr
import android.telephony.TelephonyCallback
import android.telephony.TelephonyDisplayInfo
import android.telephony.TelephonyManager
import com.routerremote.core.RootShell
import com.routerremote.web.AccessPolicy
import org.json.JSONArray
import org.json.JSONObject
import java.net.Inet4Address
import java.net.NetworkInterface
import java.util.concurrent.Executors

/** Live router status for the web UI and the app screen. */
class StatusCollector(private val context: Context) {
    @Volatile private var displayInfo: TelephonyDisplayInfo? = null
    private var callback: TelephonyCallback? = null
    @Volatile private var thermalCache: Pair<Long, JSONObject>? = null
    @Volatile private var arpCache: Pair<Long, Map<String, Int>>? = null
    private val tm get() = context.getSystemService(TelephonyManager::class.java)

    @SuppressLint("MissingPermission")
    fun start() {
        if (Build.VERSION.SDK_INT >= 31) {
            try {
                val cb = object : TelephonyCallback(), TelephonyCallback.DisplayInfoListener {
                    override fun onDisplayInfoChanged(info: TelephonyDisplayInfo) { displayInfo = info }
                }
                tm?.registerTelephonyCallback(Executors.newSingleThreadExecutor(), cb)
                callback = cb
            } catch (_: Throwable) { /* READ_PHONE_STATE not granted yet */ }
        }
    }

    fun stop() {
        callback?.let { try { tm?.unregisterTelephonyCallback(it) } catch (_: Throwable) {} }
        callback = null
    }

    fun collect(): JSONObject = JSONObject().apply {
        put("t", "status")
        put("battery", battery())
        put("thermal", thermal())
        put("signal", signal())
        put("net", network())
        put("uptime", SystemClock.elapsedRealtime() / 1000)
        put("model", "${Build.MANUFACTURER} ${Build.MODEL}")
        put("android", Build.VERSION.RELEASE)
        val pm = context.getSystemService(PowerManager::class.java)
        put("screenOn", pm?.isInteractive ?: true)
    }

    private fun battery(): JSONObject {
        val i: Intent? = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = i?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = i?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
        val status = i?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        return JSONObject().apply {
            put("percent", if (level >= 0 && scale > 0) level * 100 / scale else -1)
            put("tempC", (i?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0) / 10.0)
            put("charging", status == BatteryManager.BATTERY_STATUS_CHARGING || status == BatteryManager.BATTERY_STATUS_FULL)
            put("plugged", (i?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0)
            put("voltage", i?.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0) ?: 0)
        }
    }

    /** CPU/skin temperatures from thermal zones (needs root on Android 10+); cached 10 s. */
    private fun thermal(): JSONObject {
        val now = System.currentTimeMillis()
        thermalCache?.let { if (now - it.first < 10_000) return it.second }
        val out = JSONObject()
        val pm = context.getSystemService(PowerManager::class.java)
        out.put("status", pm?.currentThermalStatus ?: 0)
        val r = RootShell.run("for z in /sys/class/thermal/thermal_zone*; do echo \"\$(cat \$z/type 2>/dev/null) \$(cat \$z/temp 2>/dev/null)\"; done", 5)
        var cpu = Double.NaN; var skin = Double.NaN
        for (line in r.out.lines()) {
            val parts = line.trim().split(' ')
            if (parts.size < 2) continue
            val type = parts[0].lowercase()
            var t = parts[1].toDoubleOrNull() ?: continue
            if (t > 1000) t /= 1000.0
            if (t <= 0 || t > 150) continue
            if (type.contains("cpu") || type.contains("soc") || type.startsWith("tsens")) if (cpu.isNaN() || t > cpu) cpu = t
            if (type.contains("skin") || type.contains("quiet") || type.contains("xo_therm") || type.contains("sys-therm")) if (skin.isNaN() || t > skin) skin = t
        }
        if (!cpu.isNaN()) out.put("cpuC", Math.round(cpu * 10) / 10.0)
        if (!skin.isNaN()) out.put("skinC", Math.round(skin * 10) / 10.0)
        thermalCache = now to out
        return out
    }

    @SuppressLint("MissingPermission")
    private fun signal(): JSONObject {
        val out = JSONObject()
        val t = tm ?: return out
        out.put("operator", t.networkOperatorName ?: "")
        try {
            val ss = t.signalStrength
            out.put("level", ss?.level ?: -1)
            ss?.cellSignalStrengths?.forEach { c ->
                when (c) {
                    is CellSignalStrengthNr -> {
                        out.put("nrRsrp", c.ssRsrp.takeIf { it != Int.MAX_VALUE } ?: JSONObject.NULL)
                        out.put("nrSinr", c.ssSinr.takeIf { it != Int.MAX_VALUE } ?: JSONObject.NULL)
                        out.put("nrLevel", c.level)
                    }
                    is CellSignalStrengthLte -> {
                        out.put("lteRsrp", c.rsrp.takeIf { it != Int.MAX_VALUE } ?: JSONObject.NULL)
                        out.put("lteRsrq", c.rsrq.takeIf { it != Int.MAX_VALUE } ?: JSONObject.NULL)
                        out.put("lteLevel", c.level)
                    }
                }
            }
        } catch (_: Throwable) {}
        var gen = "?"
        try {
            val type = t.dataNetworkType
            gen = when (type) {
                TelephonyManager.NETWORK_TYPE_NR -> "5G SA"
                TelephonyManager.NETWORK_TYPE_LTE -> "4G"
                TelephonyManager.NETWORK_TYPE_HSPAP, TelephonyManager.NETWORK_TYPE_HSPA,
                TelephonyManager.NETWORK_TYPE_UMTS, TelephonyManager.NETWORK_TYPE_HSDPA -> "3G"
                TelephonyManager.NETWORK_TYPE_UNKNOWN -> "—"
                else -> "2G/3G"
            }
        } catch (_: Throwable) {}
        displayInfo?.let {
            when (it.overrideNetworkType) {
                TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_NR_NSA -> gen = "5G"
                TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_NR_ADVANCED -> gen = "5G+"
                TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_LTE_ADVANCED_PRO -> gen = "4G+"
                TelephonyDisplayInfo.OVERRIDE_NETWORK_TYPE_LTE_CA -> gen = "4G+"
            }
        }
        if (gen == "?" && out.has("nrRsrp") && !out.isNull("nrRsrp")) gen = "5G"
        else if (gen == "?" && out.has("lteRsrp")) gen = "4G"
        out.put("gen", gen)
        return out
    }

    private fun network(): JSONObject {
        val ifaces = JSONArray()
        var tailscale: String? = null
        var local: String? = null
        val tether = JSONArray()
        val clients = arpClients()
        try {
            for (ni in NetworkInterface.getNetworkInterfaces()) {
                if (!ni.isUp || ni.isLoopback) continue
                val v4 = ni.inetAddresses.toList().filterIsInstance<Inet4Address>().map { it.hostAddress!! }
                if (v4.isEmpty()) continue
                val name = ni.name
                val kind = kindOf(name, v4)
                ifaces.put(JSONObject().put("name", name).put("ips", JSONArray(v4)).put("kind", kind)
                    .put("clients", clients[name] ?: 0))
                if (kind == "tailscale") tailscale = tailscale ?: v4.first()
                if (kind == "tether") { tether.put(name); if (local == null) local = v4.first() }
            }
            if (local == null) {
                for (i in 0 until ifaces.length()) {
                    val o = ifaces.getJSONObject(i)
                    if (o.getString("kind") == "wifi" || o.getString("kind") == "lan") { local = o.getJSONArray("ips").getString(0); break }
                }
            }
        } catch (_: Throwable) {}
        return JSONObject().apply {
            put("interfaces", ifaces); put("tethering", tether)
            put("tailscaleIp", tailscale ?: JSONObject.NULL); put("localIp", local ?: JSONObject.NULL)
            put("hotspotClients", clients.values.sum())
        }
    }

    /** Connected tethering clients per interface (from the ARP table; root needed on Android 10+). */
    private fun arpClients(): Map<String, Int> {
        val now = System.currentTimeMillis()
        arpCache?.let { if (now - it.first < 8_000) return it.second }
        val map = HashMap<String, Int>()
        val r = RootShell.run("cat /proc/net/arp", 5)
        for (line in r.out.lines().drop(1)) {
            val p = line.trim().split(Regex("\\s+"))
            if (p.size >= 6 && p[2] == "0x2" && p[3] != "00:00:00:00:00:00") map[p[5]] = (map[p[5]] ?: 0) + 1
        }
        arpCache = now to map
        return map
    }

    companion object {
        private val TETHER = Regex("^(ap\\d|swlan\\d|softap\\d|wlan[1-9]|rndis\\d|ncm\\d|usb\\d|bt-pan|eth\\d)")

        fun kindOf(name: String, v4: List<String>): String = when {
            v4.any { ip -> (Inet4Address.getByName(ip) as? Inet4Address)?.let { AccessPolicy.isCgnat(it) } == true } &&
                (name.startsWith("tun") || name.contains("tailscale")) -> "tailscale"
            AccessPolicy.isCellular(name) -> "cellular"
            TETHER.containsMatchIn(name) -> "tether"
            name == "wlan0" -> "wifi"
            name.startsWith("tun") -> "vpn"
            else -> "lan"
        }

        /** IPv4 addresses worth showing as access URLs: tethering/LAN + Tailscale, never cellular. */
        fun accessAddresses(): List<Pair<String, String>> {
            val out = ArrayList<Pair<String, String>>()
            try {
                for (ni in NetworkInterface.getNetworkInterfaces()) {
                    if (!ni.isUp || ni.isLoopback) continue
                    val v4 = ni.inetAddresses.toList().filterIsInstance<Inet4Address>().map { it.hostAddress!! }
                    if (v4.isEmpty()) continue
                    val kind = kindOf(ni.name, v4)
                    if (kind != "cellular") v4.forEach { out += kind to it }
                }
            } catch (_: Throwable) {}
            return out.sortedBy { if (it.first == "tailscale") 0 else 1 }
        }
    }
}
