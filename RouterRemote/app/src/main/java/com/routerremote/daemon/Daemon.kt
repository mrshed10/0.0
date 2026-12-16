package com.routerremote.daemon

import com.routerremote.shared.Proto
import org.json.JSONObject
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.nio.ByteBuffer
import java.security.MessageDigest

/**
 * Privileged daemon. Started by the app through Magisk `su` as:
 *
 *   CLASSPATH=<base.apk> app_process /system/bin com.routerremote.daemon.Daemon <port> <secure 0|1>
 *
 * It reads a one-line random token from stdin, listens on 127.0.0.1:<port> only, and serves one
 * authenticated app connection at a time. It exits when no app has been connected for 2 minutes,
 * so a crashed/killed app never leaves an orphan daemon.
 */
object Daemon {
    @Volatile private var lastClientSeen = System.currentTimeMillis()
    @Volatile private var session: Session? = null

    @JvmStatic
    fun main(args: Array<String>) {
        val port = args.getOrNull(0)?.toIntOrNull() ?: Proto.DEFAULT_PORT
        val secure = args.getOrNull(1) == "1"
        val token = readLine()?.trim().orEmpty()
        if (token.length < 16) {
            System.err.println("missing token on stdin"); System.exit(2)
        }
        Log.i("daemon start uid=${android.os.Process.myUid()} sdk=${android.os.Build.VERSION.SDK_INT} port=$port secure=$secure")
        Thread.setDefaultUncaughtExceptionHandler { t, e -> Log.e("uncaught in ${t.name}", e) }
        Hidden.prepare()

        val injector = try { InputInjector() } catch (t: Throwable) { Log.e("input injector unavailable", t); null }

        val server = ServerSocket()
        server.reuseAddress = true
        server.bind(java.net.InetSocketAddress(InetAddress.getByName("127.0.0.1"), port), 2)
        Log.i("listening on 127.0.0.1:$port")

        // Watchdog + display monitor.
        Thread({
            var lastScreen: Boolean? = null
            while (true) {
                VideoStreamer.sleepQuiet(500)
                val s = session
                if (s == null && System.currentTimeMillis() - lastClientSeen > 120_000) {
                    Log.i("no app connected for 2 min, exiting"); System.exit(0)
                }
                if (s != null) {
                    lastClientSeen = System.currentTimeMillis()
                    DeviceState.display()?.let { s.streamer?.checkDisplay(it) }
                    val on = DeviceState.screenOn()
                    if (on != lastScreen) { lastScreen = on; s.sendState(on) }
                }
            }
        }, "monitor").apply { isDaemon = true; start() }

        val expected = MessageDigest.getInstance("SHA-256").digest(token.toByteArray())
        while (true) {
            val sock = try { server.accept() } catch (t: Throwable) { Log.e("accept", t); continue }
            Thread({
                try {
                    sock.tcpNoDelay = true
                    sock.soTimeout = 5000
                    val input = DataInputStream(BufferedInputStream(sock.getInputStream()))
                    val auth = Proto.read(input)
                    val got = MessageDigest.getInstance("SHA-256").digest(auth.data)
                    if (auth.type != Proto.C_AUTH || !MessageDigest.isEqual(expected, got)) {
                        Log.w("rejected unauthenticated connection"); sock.close(); return@Thread
                    }
                    sock.soTimeout = 0
                    session?.close()
                    val s = Session(sock, input, injector, secure)
                    session = s
                    s.run()
                    if (session === s) session = null
                    lastClientSeen = System.currentTimeMillis()
                } catch (t: Throwable) {
                    Log.w("session ended", t)
                    try { sock.close() } catch (_: Throwable) {}
                }
            }, "session").start()
        }
    }

    class Session(
        private val sock: Socket,
        private val input: DataInputStream,
        private val injector: InputInjector?,
        private val secure: Boolean,
    ) : FrameSink {
        private val out = DataOutputStream(BufferedOutputStream(sock.getOutputStream(), 256 * 1024))
        @Volatile var streamer: VideoStreamer? = null
        @Volatile private var closed = false
        @Volatile private var lastInfo: JSONObject? = null

        fun run() {
            Log.sink = { line -> send(Proto.D_LOG, line.toByteArray()) }
            Log.i("app connected")
            sendState(DeviceState.screenOn())
            try {
                while (!closed) {
                    val p = Proto.read(input)
                    when (p.type) {
                        Proto.C_CONFIG -> configure(JSONObject(String(p.data)))
                        Proto.C_KEYFRAME -> streamer?.requestKeyFrame()
                        Proto.C_BITRATE -> streamer?.setBitrate(ByteBuffer.wrap(p.data).int)
                        Proto.C_INPUT -> {
                            val j = JSONObject(String(p.data))
                            injector?.handle(j)
                            if (j.optString("t") == "power") sendState(DeviceState.screenOn())
                        }
                        Proto.C_PING -> send(Proto.D_PONG, p.data)
                    }
                }
            } catch (t: Throwable) {
                if (!closed) Log.i("app disconnected (${Log.describe(t)})")
            } finally {
                close()
            }
        }

        private fun configure(j: JSONObject) {
            val enabled = j.optBoolean("enabled", false)
            val cfg = StreamConfig.from(j)
            val cur = streamer
            if (!enabled) {
                if (cur != null) { Log.i("streaming paused (no viewers)"); cur.shutdown(); streamer = null }
                return
            }
            if (cur != null) {
                val old = cur.config
                cur.config = cfg
                if (old.bitrate != cfg.bitrate) cur.setBitrate(cfg.bitrate)
                if (old.maxSize != cfg.maxSize || old.fps != cfg.fps) cur.requestRestart() else cur.requestKeyFrame()
                return
            }
            Log.i("streaming start maxSize=${cfg.maxSize} bitrate=${cfg.bitrate} fps=${cfg.fps}")
            streamer = VideoStreamer(this, cfg, secure).also { it.start() }
        }

        fun sendState(screenOn: Boolean) {
            val info = (lastInfo?.let { JSONObject(it.toString()) } ?: JSONObject())
            info.put("screenOn", screenOn)
            info.put("uid", android.os.Process.myUid())
            info.put("input", injector != null)
            send(Proto.D_INFO, info.toString().toByteArray())
        }

        override fun onInfo(info: JSONObject) {
            lastInfo = info
            sendState(DeviceState.screenOn())
        }

        private val header = ByteArray(9)

        override fun onFrame(flags: Int, ptsUs: Long, data: ByteArray, off: Int, len: Int) {
            if (closed) return
            try {
                synchronized(out) {
                    out.writeByte(Proto.D_VIDEO)
                    out.writeInt(len + 9)
                    header[0] = flags.toByte()
                    for (i in 0 until 8) header[1 + i] = (ptsUs ushr (56 - 8 * i)).toByte()
                    out.write(header)
                    out.write(data, off, len)
                    out.flush()
                }
            } catch (t: Throwable) {
                close()
            }
        }

        private fun send(type: Int, data: ByteArray) {
            if (closed) return
            try { Proto.write(out, type, data) } catch (_: Throwable) { close() }
        }

        fun close() {
            if (closed) return
            closed = true
            Log.sink = null
            streamer?.shutdown(); streamer = null
            try { sock.close() } catch (_: Throwable) {}
        }
    }
}
