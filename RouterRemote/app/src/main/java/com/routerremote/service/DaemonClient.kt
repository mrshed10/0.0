package com.routerremote.service

import com.routerremote.core.RootShell
import com.routerremote.shared.Proto
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.nio.ByteBuffer
import java.security.SecureRandom
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Launches the privileged daemon through Magisk `su` (as the chosen uid) and keeps one
 * authenticated localhost connection to it. Restarts it with back-off; in "auto" identity mode it
 * walks shell → system → root until capture works.
 */
class DaemonClient(
    private val apkPath: () -> String,
    private val identity: () -> String,
    private val secureCapture: () -> Boolean,
    private val listener: Listener,
    private val log: (String) -> Unit,
) {
    interface Listener {
        fun onConnected()
        fun onDisconnected()
        fun onVideo(packet: ByteArray) // flags(1) + pts(8) + data
        fun onInfo(info: JSONObject)
    }

    private val running = AtomicBoolean(false)
    @Volatile private var out: DataOutputStream? = null
    @Volatile private var socket: Socket? = null
    @Volatile private var process: Process? = null
    @Volatile var connected = false; private set
    @Volatile var currentUid: Int = -1; private set
    @Volatile var lastError: String? = null; private set
    private var autoIndex = 0
    private var thread: Thread? = null
    private val port = Proto.DEFAULT_PORT

    fun start() {
        if (!running.compareAndSet(false, true)) return
        thread = Thread({ loop() }, "daemon-client").apply { isDaemon = true; start() }
    }

    fun stop() {
        running.set(false)
        try { socket?.close() } catch (_: Throwable) {}
        process?.destroy()
        thread?.interrupt()
        Thread { RootShell.run("pkill -f com.routerremote.daemon.Daemo[n]", 5) }.start()
    }

    /** Kill and relaunch (e.g. identity changed in settings). */
    fun restart() {
        try { socket?.close() } catch (_: Throwable) {}
        process?.destroy()
    }

    private fun uidFor(id: String): Int = when (id) {
        "shell" -> 2000; "system" -> 1000; "root" -> 0
        else -> AUTO_ORDER[autoIndex % AUTO_ORDER.size]
    }

    private fun loop() {
        var backoff = 1000L
        while (running.get()) {
            val uid = uidFor(identity())
            val started = System.currentTimeMillis()
            var gotVideo = false
            try {
                gotVideo = session(uid)
            } catch (t: Throwable) {
                lastError = t.message ?: t.toString()
                log("daemon: ${lastError}")
            }
            connected = false
            listener.onDisconnected()
            process?.destroy(); process = null
            if (!running.get()) break
            val lived = System.currentTimeMillis() - started
            if (identity() == "auto" && (!gotVideo && lived < 20_000 || captureFailed)) {
                autoIndex++
                log("daemon: trying next identity (uid ${uidFor("auto")})")
            }
            captureFailed = false
            backoff = if (lived > 60_000) 1000L else minOf(backoff * 2, 30_000L)
            try { Thread.sleep(backoff) } catch (_: InterruptedException) {}
        }
    }

    @Volatile private var captureFailed = false

    /** One daemon lifetime. Returns true if video frames were received. */
    private fun session(uid: Int): Boolean {
        RootShell.run("pkill -f com.routerremote.daemon.Daemo[n]", 5)
        val token = ByteArray(24).also { SecureRandom().nextBytes(it) }.joinToString("") { "%02x".format(it) }
        val apk = apkPath()
        val inner = "CLASSPATH='$apk' exec /system/bin/app_process /system/bin com.routerremote.daemon.Daemon $port ${if (secureCapture()) 1 else 0}"
        // Magisk su: `su <uid> -c <cmd>` runs as that uid (still unconfined); uid 0 = plain root.
        val cmd = if (uid == 0) listOf("su", "-c", inner) else listOf("su", uid.toString(), "-c", inner)
        log("daemon: launching as uid $uid")
        val p = ProcessBuilder(cmd).redirectErrorStream(true).start()
        process = p
        p.outputStream.write((token + "\n").toByteArray()); p.outputStream.flush()
        Thread({
            try {
                p.inputStream.bufferedReader().forEachLine { log("[daemon] $it") }
            } catch (_: Throwable) {}
        }, "daemon-stdout").apply { isDaemon = true; start() }

        // Connect (the daemon needs a moment for ART start-up).
        var s: Socket? = null
        val deadline = System.currentTimeMillis() + 15_000
        while (System.currentTimeMillis() < deadline && running.get()) {
            if (!p.isAlive) throw IllegalStateException("daemon exited (code ${p.exitValue()})")
            try {
                s = Socket().apply { tcpNoDelay = true; connect(InetSocketAddress("127.0.0.1", port), 1000) }
                break
            } catch (_: Throwable) { Thread.sleep(200) }
        }
        if (s == null) throw IllegalStateException("could not connect to daemon")
        socket = s
        val o = DataOutputStream(BufferedOutputStream(s.getOutputStream(), 64 * 1024))
        Proto.write(o, Proto.C_AUTH, token.toByteArray())
        out = o
        currentUid = uid
        connected = true
        lastError = null
        listener.onConnected()
        val input = DataInputStream(BufferedInputStream(s.getInputStream(), 256 * 1024))
        var gotVideo = false
        try {
            while (running.get()) {
                val pk = Proto.read(input)
                when (pk.type) {
                    Proto.D_VIDEO -> { gotVideo = true; listener.onVideo(pk.data) }
                    Proto.D_INFO -> {
                        val j = JSONObject(String(pk.data))
                        if (j.has("error")) {
                            lastError = j.getString("error")
                            if (!gotVideo) captureFailed = true
                        }
                        listener.onInfo(j)
                        if (captureFailed && identity() == "auto") throw IllegalStateException("capture failed as uid $uid: $lastError")
                    }
                    Proto.D_LOG -> {} // already captured from stdout
                }
            }
        } finally {
            out = null
            try { s.close() } catch (_: Throwable) {}
        }
        return gotVideo
    }

    private fun send(type: Int, data: ByteArray): Boolean {
        val o = out ?: return false
        return try { Proto.write(o, type, data); true } catch (_: Throwable) { false }
    }

    fun configure(enabled: Boolean, maxSize: Int, bitrate: Int, fps: Int) = send(
        Proto.C_CONFIG,
        JSONObject().put("enabled", enabled).put("maxSize", maxSize).put("bitrate", bitrate).put("fps", fps).toString().toByteArray(),
    )

    fun requestKeyFrame() = send(Proto.C_KEYFRAME, ByteArray(0))
    fun setBitrate(bps: Int) = send(Proto.C_BITRATE, ByteBuffer.allocate(4).putInt(bps).array())
    fun input(json: String) = send(Proto.C_INPUT, json.toByteArray())

    companion object {
        val AUTO_ORDER = intArrayOf(2000, 1000, 0)
    }
}
