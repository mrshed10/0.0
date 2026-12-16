package com.routerremote.web

import com.routerremote.core.PasswordHasher
import com.routerremote.service.StreamHub
import org.json.JSONObject
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.net.InetAddress
import java.nio.ByteBuffer
import java.nio.file.Files

/**
 * Not a regular unit test: with RR_LIVE=<seconds> it runs the real web stack (HttpServer, TLS,
 * WebSocket, Auth, WebApi, StreamHub) on :18090/:18443, streaming RR_H264 (Annex-B file) like the
 * daemon would, so a browser (Playwright) can be pointed at it. Inputs go to RR_INPUT_LOG.
 */
class LiveServerTest {
    @Test fun live() {
        val seconds = System.getenv("RR_LIVE")?.toIntOrNull()
        assumeTrue(seconds != null)
        val web = File(System.getenv("RR_WEB")!!)
        val inputLog = File(System.getenv("RR_INPUT_LOG")!!).apply { writeText("") }
        val hash = PasswordHasher.hash("123456", 1000)
        var sessions: Set<String> = emptySet()
        val auth = Auth({ hash }, { sessions }, { sessions = it })
        val hub = StreamHub({ null }, { println("hub: $it") })
        val certDir = Files.createTempDirectory("tls").toFile()
        val api = WebApi(
            assets = { File(web, it).takeIf { f -> f.exists() }?.readBytes() },
            auth = auth, hub = hub,
            status = { JSONObject().put("t", "status").put("battery", JSONObject().put("percent", 64).put("tempC", 33.0)) },
            actions = { true to "ok:$it" },
            input = { _, j -> synchronized(inputLog) { inputLog.appendText(j.toString() + "\n") } },
            certDir = certDir, log = { println("web: $it") },
        )
        val http = HttpServer(18090, null, { true }, api) { println(it) }.apply { start() }
        val https = HttpServer(18443, SelfSignedCert.sslContext(certDir, listOf(InetAddress.getByName("127.0.0.1"))), { true }, api) { println(it) }.apply { start() }
        hub.onInfo(JSONObject().put("videoW", 720).put("videoH", 1600).put("displayW", 1080).put("displayH", 2400)
            .put("screenOn", true).put("method", "test"))

        // Split the Annex-B file into config + frames exactly like the daemon output.
        val data = File(System.getenv("RR_H264")!!).readBytes()
        val starts = ArrayList<Int>()
        var i = 0
        while (i + 2 < data.size) { // 3- and 4-byte start codes
            if (data[i].toInt() == 0 && data[i + 1].toInt() == 0 && data[i + 2].toInt() == 1) { starts += i; i += 3 } else i++
        }
        starts += data.size
        val config = java.io.ByteArrayOutputStream()
        val frames = ArrayList<Pair<Boolean, ByteArray>>()
        for (k in 0 until starts.size - 1) {
            val body = data.copyOfRange(starts[k] + 3, starts[k + 1]).let { if (it.isNotEmpty() && it.last().toInt() == 0 && k + 1 < starts.size - 1) it.copyOf(it.size - 1) else it }
            val nal = byteArrayOf(0, 0, 0, 1) + body
            when (nal[4].toInt() and 0x1f) {
                7, 8 -> if (frames.isEmpty()) config.write(nal)
                5 -> frames += true to nal
                1 -> frames += false to nal
            }
        }
        fun packet(flags: Int, pts: Long, d: ByteArray) = ByteBuffer.allocate(9 + d.size).put(flags.toByte()).putLong(pts).put(d).array()
        val end = System.currentTimeMillis() + seconds!! * 1000L
        var n = 0L
        var lastConfig = 0L
        while (System.currentTimeMillis() < end) {
            if (System.currentTimeMillis() - lastConfig > 3000) { hub.onVideo(packet(1, 0, config.toByteArray())); lastConfig = System.currentTimeMillis() }
            val (key, f) = frames[(n % frames.size).toInt()]
            hub.onVideo(packet(if (key) 2 else 0, n * 16_667, f))
            n++
            Thread.sleep(16)
        }
        http.stop(); https.stop(); hub.shutdown()
    }
}
