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

/**
 * الاكتشاف التلقائي لبرنامج الكمبيوتر على الشبكة بطريقتين تعملان معاً:
 *  1) بثّ UDP على المنفذ 8766 (أسرع: أقل من ثانية).
 *  2) فحص الشبكة الفرعية /24 عبر GET /api/info (احتياطي إذا كان الراوتر يحجب البث).
 */
object Discovery {
    private const val MAGIC = "LANLINK_DISCOVER_V1"

    suspend fun discover(
        network: NetworkInfo,
        port: Int,
        onFound: (HostInfo) -> Unit,
        onProgress: (Float) -> Unit = {},
    ): List<HostInfo> = coroutineScope {
        val found = LinkedHashMap<String, HostInfo>()
        val lock = Any()
        fun add(h: HostInfo) {
            val isNew = synchronized(lock) { found.put("${h.ip}:${h.port}", h) == null }
            if (isNew) onFound(h)
        }
        val udp = async { broadcast(network).forEach(::add) }
        val scan = async { scanSubnet(network, port, ::add, onProgress) }
        udp.await(); scan.await()
        synchronized(lock) { found.values.toList() }
    }

    private suspend fun broadcast(network: NetworkInfo): List<HostInfo> = withContext(Dispatchers.IO) {
        val results = mutableListOf<HostInfo>()
        runCatching {
            DatagramSocket().use { sock ->
                sock.broadcast = true
                sock.soTimeout = 400
                val payload = MAGIC.toByteArray()
                val targets = buildSet {
                    add("255.255.255.255")
                    val ip = network.phoneIp
                    if (ip != null) NetUtils.broadcastAddress(ip, network.prefix ?: 24)?.let(::add)
                }
                repeat(2) {
                    for (t in targets) runCatching {
                        sock.send(DatagramPacket(payload, payload.size, InetAddress.getByName(t), NetUtils.DISCOVERY_PORT))
                    }
                    val until = System.currentTimeMillis() + 700
                    val buf = ByteArray(2048)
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
                                results += HostInfo(
                                    packet.address.hostAddress ?: return@runCatching,
                                    json.optInt("port", NetUtils.DEFAULT_PORT),
                                    json.optString("name"), json.optString("version"),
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
        val gate = Semaphore(48)
        var done = 0
        candidates.map { ip ->
            async(Dispatchers.IO) {
                gate.withPermit {
                    runCatching { LanLinkClient(ip, port).info(timeoutMs = 600) }.getOrNull()?.let(onFound)
                    synchronized(this@Discovery) { done++; onProgress(done / candidates.size.toFloat()) }
                }
            }
        }.awaitAll()
    }
}
