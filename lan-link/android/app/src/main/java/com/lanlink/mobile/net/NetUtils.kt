package com.lanlink.mobile.net

/** أدوات نقية (بدون Android) لعناوين IPv4، الشبكات الفرعية، وتأخير إعادة المحاولة. */
object NetUtils {
    const val DEFAULT_PORT = 8765
    const val DISCOVERY_PORT = 8766

    fun parseIpv4(ip: String): Int? {
        val parts = ip.trim().split(".")
        if (parts.size != 4) return null
        var value = 0
        for (p in parts) {
            if (p.isEmpty() || p.length > 3 || !p.all { it.isDigit() }) return null
            val n = p.toInt()
            if (n > 255) return null
            value = (value shl 8) or n
        }
        return value
    }

    fun formatIpv4(v: Int): String =
        listOf(24, 16, 8, 0).joinToString(".") { ((v ushr it) and 0xFF).toString() }

    fun isValidPort(port: Int?): Boolean = port != null && port in 1..65535

    fun isPrivate(ip: String): Boolean {
        val v = parseIpv4(ip) ?: return false
        val a = v ushr 24 and 0xFF
        val b = v ushr 16 and 0xFF
        return a == 10 || (a == 172 && b in 16..31) || (a == 192 && b == 168) || (a == 169 && b == 254)
    }

    private fun mask(prefix: Int): Int = if (prefix <= 0) 0 else -1 shl (32 - prefix.coerceAtMost(32))

    /** هل العنوانان في نفس الشبكة الفرعية؟ null = لا يمكن الحكم. */
    fun sameSubnet(phoneIp: String?, prefix: Int?, hostIp: String): Boolean? {
        val p = phoneIp?.let(::parseIpv4) ?: return null
        val h = parseIpv4(hostIp) ?: return null
        val m = mask(prefix ?: 24)
        return (p and m) == (h and m)
    }

    fun broadcastAddress(ip: String, prefix: Int): String? {
        val v = parseIpv4(ip) ?: return null
        return formatIpv4(v or mask(prefix).inv())
    }

    /**
     * العناوين المرشحة لفحص الشبكة: نفحص /24 المحيطة بعنوان الهاتف دائماً
     * (حتى لو كانت الشبكة أكبر) لإبقاء الفحص سريعاً (254 عنواناً).
     */
    fun scanCandidates(phoneIp: String): List<String> {
        val v = parseIpv4(phoneIp) ?: return emptyList()
        val base = v and -256
        return (1..254).map { formatIpv4(base or it) }.filter { it != phoneIp }
    }

    /** نص نطاق الفحص للعرض، مثل "192.168.9.1 – 192.168.9.254". */
    fun scanRangeLabel(phoneIp: String?): String? {
        val v = phoneIp?.let(::parseIpv4) ?: return null
        val base = v and -256
        return "${formatIpv4(base or 1)} – ${formatIpv4(base or 254)}"
    }

    /** تأخير إعادة المحاولة: 1، 2، 4، 8 ثم 10 ثوانٍ كحد أقصى. */
    fun backoffMillis(attempt: Int): Long {
        val exp = (attempt - 1).coerceIn(0, 4)
        return (1000L shl exp).coerceAtMost(10_000L)
    }

    fun latencyLabel(ms: Long): String = when {
        ms < 40 -> "ممتازة"
        ms < 120 -> "جيدة"
        ms < 400 -> "بطيئة"
        else -> "ضعيفة جداً"
    }

    fun formatBytes(n: Long): String = when {
        n < 1024 -> "$n B"
        n < 1024 * 1024 -> String.format(java.util.Locale.US, "%.1f KB", n / 1024.0)
        n < 1024L * 1024 * 1024 -> String.format(java.util.Locale.US, "%.1f MB", n / 1048576.0)
        else -> String.format(java.util.Locale.US, "%.2f GB", n / 1073741824.0)
    }
}
