package com.lanlink.mobile.net

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.SocketTimeoutException
import java.util.concurrent.atomic.AtomicInteger

/**
 * الاكتشاف التلقائي لبرنامج الكمبيوتر:
 *  1) بثّ UDP على المنفذ 8766 (أقل من ثانية). العنوان الحقيقي = مصدر حزمة الرد نفسها،
 *     فلا يتأثر بعناوين المحولات الافتراضية في الكمبيوتر.
 *  2) فحص الشبكة المحلية: كل عناوين /24 المحيطة بالهاتف على المنفذ (احتياطي إن حجب الراوتر البث).
 */
object Discovery {
    private const val MAGIC = "LANLINK_DISCOVER_V1"

    suspend fun discover(
        network: NetworkInfo,
        port: Int,
        broadcast: Boolean = true,
        scan: Boolean = true,
        onFound: (HostInfo) -> Unit,
        onProgress: (Float) -> Unit = {},
    ): List<HostInfo> = coroutineScope {
        val found = LinkedHashMap<String, HostInfo>()
        val lock = Any()
        fun add(h: HostInfo) {
            val isNew = synchronized(lock) { found.put("${h.ip}:${h.port}", h) == null }
            if (isNew) onFound(h)
        }
        val udp = async { if (broadcast) broadcast(network).forEach(::add) }
        val tcp = async { if (scan) scanSubnet(network, port, ::add, onProgress) }
        udp.await(); tcp.await()
        synchronized(lock) { found.values.toList() }
    }

    /** بثّ سريع فقط (يُستخدم أيضاً لإيجاد الكمبيوتر نفسه بمعرّفه إذا تغيّر عنوانه). */
    suspend fun broadcast(network: NetworkInfo, rounds: Int = 2): List<HostInfo> = withContext(Dispatchers.IO) {
        val results = mutableListOf<HostInfo>()
        runCatching {
            DatagramSocket().use { sock ->
                sock.broadcast = true
                sock.soTimeout = 300
                val payload = MAGIC.toByteArray()
                val targets = buildSet {
                    add("255.255.255.255")
                    val ip = network.phoneIp
                    if (ip != null) NetUtils.broadcastAddress(ip, network.prefix ?: 24)?.let(::add)
                }
                repeat(rounds) {
                    for (t in targets) runCatching {
                        sock.send(DatagramPacket(payload, payload.size, InetAddress.getByName(t), NetUtils.DISCOVERY_PORT))
                    }
                    val until = System.currentTimeMillis() + 600
                    val buf = ByteArray(4096)
                    while (System.currentTimeMillis() < until) {
                        val packet = DatagramPacket(buf, buf.size)
                        try {
                            sock.receive(packet)
                        } catch (e: SocketTimeoutException) {
                            continue
                        }
                        runCatching {
                            val json = JSONObject(String(packet.data, 0, packet.length, Charsets.UTF_8))
                            if (json.optString("app") == "lanlink") {
                                val addrs = json.optJSONArray("addresses")
                                results += HostInfo(
                                    packet.address.hostAddress ?: return@runCatching,
                                    json.optInt("port", NetUtils.DEFAULT_PORT),
                                    json.optString("name"), json.optString("version"),
                                    json.optString("id").ifBlank { null },
                                    buildList { if (addrs != null) for (i in 0 until addrs.length()) add(addrs.getString(i)) },
                                )
                            }
                        }
                    }
                }
            }
        }
        results.distinctBy { "${it.ip}:${it.port}" }
    }

    private suspend fun scanSubnet(
        network: NetworkInfo,
        port: Int,
        onFound: (HostInfo) -> Unit,
        onProgress: (Float) -> Unit,
    ) = coroutineScope {
        val phoneIp = network.phoneIp ?: return@coroutineScope
        val candidates = NetUtils.scanCandidates(phoneIp)
        val gate = Semaphore(64)
        val done = AtomicInteger(0)
        candidates.map { ip ->
            async(Dispatchers.IO) {
                gate.withPermit {
                    runCatching { LanLinkClient(ip, port).info(timeoutMs = 500) }.getOrNull()?.let(onFound)
                    onProgress(done.incrementAndGet() / candidates.size.toFloat())
                }
            }
        }.awaitAll()
    }
}
