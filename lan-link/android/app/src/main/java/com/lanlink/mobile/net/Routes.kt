package com.lanlink.mobile.net

import java.net.URLDecoder

/** طريق الوصول إلى الكمبيوتر. نفس الـ API ونفس الاقتران مهما كان الطريق. */
sealed interface Route {
    val label: String

    /** Wi-Fi / Ethernet / نقطة اتصال: عنوان IP للكمبيوتر على الشبكة المحلية. */
    data class Lan(val host: String, val port: Int) : Route {
        override val label get() = "Wi-Fi ($host)"
    }

    /** كابل USB عبر adb reverse: الهاتف يتصل بنفسه 127.0.0.1 فيصل للكمبيوتر. */
    data class Usb(val port: Int) : Route {
        override val label get() = "USB"
    }

    /** Bluetooth Classic (SPP/RFCOMM) مع جسر البلوتوث في برنامج الكمبيوتر. */
    data class Bluetooth(val address: String, val name: String) : Route {
        override val label get() = "البلوتوث"
    }
}

enum class ConnMode(val label: String) {
    AUTO("تلقائي: Wi-Fi ثم USB ثم البلوتوث"),
    USB("USB فقط (كابل)"),
    BLUETOOTH("البلوتوث فقط"),
}

/** بيانات الاقتران المحفوظة (آخر جهاز مقترن للاتصال السريع لاحقاً). */
data class Saved(
    val token: String,
    val serverName: String,
    val port: Int,
    val hosts: List<String>,          // عناوين LAN المعروفة للكمبيوتر، الأول = آخر عنوان نجح
    val serverId: String? = null,
    val mode: ConnMode = ConnMode.AUTO,
    val btAddress: String? = null,
    val btName: String? = null,
) {
    /** ترتيب الطرق التي تُجرَّب عند الاتصال أو عند الانقطاع. */
    fun candidateRoutes(): List<Route> {
        val bt = btAddress?.let { Route.Bluetooth(it, btName ?: it) }
        return when (mode) {
            ConnMode.USB -> listOf(Route.Usb(port))
            ConnMode.BLUETOOTH -> listOfNotNull(bt)
            ConnMode.AUTO -> hosts.distinct().map { Route.Lan(it, port) } + Route.Usb(port) + listOfNotNull(bt)
        }
    }

    /** يجعل العنوان الناجح أولاً ليُجرَّب أولاً في المرة القادمة. */
    fun withGoodHost(host: String): Saved =
        if (hosts.firstOrNull() == host) this else copy(hosts = (listOf(host) + hosts.filter { it != host }).take(6))
}

/**
 * رابط الاقتران من رمز QR:
 * lanlink://pair?v=1&h=192.168.9.15&p=8765&c=123456&id=ab12cd34ef56&alt=10.0.0.5,192.168.137.1&n=PC
 */
data class PairLink(
    val host: String,
    val port: Int,
    val code: String,
    val serverId: String?,
    val alternates: List<String>,
    val name: String?,
) {
    val allHosts: List<String> get() = (listOf(host) + alternates).distinct()

    companion object {
        fun parse(text: String): PairLink? {
            val t = text.trim()
            if (!t.startsWith("lanlink://pair", ignoreCase = true)) return null
            val query = t.substringAfter('?', "")
            val q = query.split('&').filter { '=' in it }.associate {
                val (k, v) = it.split('=', limit = 2)
                k to URLDecoder.decode(v, "UTF-8")
            }
            val host = q["h"]?.takeIf { NetUtils.parseIpv4(it) != null } ?: return null
            val port = q["p"]?.toIntOrNull()?.takeIf { NetUtils.isValidPort(it) } ?: NetUtils.DEFAULT_PORT
            val code = q["c"]?.filter { it.isDigit() }?.takeIf { it.length == 6 } ?: return null
            val alt = q["alt"].orEmpty().split(',').map { it.trim() }.filter { NetUtils.parseIpv4(it) != null && it != host }
            return PairLink(host, port, code, q["id"]?.takeIf { it.isNotBlank() }, alt, q["n"]?.takeIf { it.isNotBlank() })
        }
    }
}
