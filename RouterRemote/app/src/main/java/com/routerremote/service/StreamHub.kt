package com.routerremote.service

import com.routerremote.shared.Proto
import com.routerremote.web.WebSocket
import org.json.JSONObject
import java.util.ArrayDeque
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

/**
 * Fans the single daemon H.264 stream out to every browser.
 *
 * Each viewer has its own bounded send queue and sender thread, so one slow phone never delays
 * another. When a viewer's queue backs up, its queue is dropped, it waits for the next key frame,
 * and (adaptive mode) the encoder bitrate is lowered; it creeps back up while the network is calm.
 */
class StreamHub(
    private val daemon: () -> DaemonClient?,
    private val log: (String) -> Unit,
) {
    @Volatile var maxSize = 1280
    @Volatile var targetBitrate = 6_000_000
    @Volatile var fps = 60
    @Volatile var adaptive = true
    @Volatile var currentBitrate = targetBitrate; private set

    @Volatile private var lastConfig: ByteArray? = null
    @Volatile var lastInfo: JSONObject = JSONObject(); private set
    val viewers = CopyOnWriteArrayList<Viewer>()
    private val timer = Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "hub-timer").apply { isDaemon = true } }
    private var disableTask: ScheduledFuture<*>? = null
    @Volatile private var lastCongestion = 0L
    @Volatile private var lastKeyRequest = 0L
    private val mjpeg = MjpegTranscoder({ jpeg -> broadcastJpeg(jpeg) }, log)

    // Stats (per second)
    @Volatile var statFps = 0; private set
    @Volatile var statKbps = 0; private set
    private var frames = 0
    private var bytes = 0L

    init {
        timer.scheduleWithFixedDelay({ tick() }, 1, 1, TimeUnit.SECONDS)
    }

    inner class Viewer(val ws: WebSocket, val mode: String) {
        private val queue = ArrayDeque<ByteArray>()
        private var queuedBytes = 0
        @Volatile var needKey = true
        private var pendingJpeg: ByteArray? = null
        private val lock = Object()
        private val sender = Thread({ sendLoop() }, "viewer-${ws.remote}").apply { isDaemon = true }

        fun start() = sender.start()

        fun offerVideo(pk: ByteArray) {
            val flags = pk[0].toInt()
            synchronized(lock) {
                if (flags and Proto.FLAG_CONFIG != 0) {
                    enqueue(pk); return
                }
                if (needKey) {
                    if (flags and Proto.FLAG_KEY == 0) return
                    needKey = false
                    lastConfig?.let { enqueue(it) }
                }
                if (queuedBytes > MAX_QUEUE_BYTES || queue.size > MAX_QUEUE_FRAMES) {
                    queue.clear(); queuedBytes = 0
                    needKey = true
                    onCongestion(this)
                    return
                }
                enqueue(pk)
            }
        }

        private fun enqueue(pk: ByteArray) {
            queue.addLast(pk); queuedBytes += pk.size
            lock.notifyAll()
        }

        fun offerJpeg(jpeg: ByteArray) {
            synchronized(lock) { pendingJpeg = jpeg; lock.notifyAll() } // latest frame wins
        }

        private fun sendLoop() {
            while (!ws.closed) {
                var pk: ByteArray? = null
                var jpeg: ByteArray? = null
                synchronized(lock) {
                    while (queue.isEmpty() && pendingJpeg == null && !ws.closed) lock.wait(1000)
                    if (queue.isNotEmpty()) { pk = queue.pollFirst(); queuedBytes -= pk!!.size }
                    else { jpeg = pendingJpeg; pendingJpeg = null }
                }
                pk?.let { ws.sendBinary(TYPE_VIDEO, it) }
                jpeg?.let { ws.sendBinary(TYPE_JPEG, it) }
            }
        }

        fun wake() = synchronized(lock) { lock.notifyAll() }
    }

    fun addViewer(ws: WebSocket, mode: String): Viewer {
        val v = Viewer(ws, if (mode == "mjpeg") "mjpeg" else "h264")
        viewers += v
        v.start()
        disableTask?.cancel(false); disableTask = null
        ws.sendText(infoMessage().toString())
        if (v.mode == "mjpeg") { mjpeg.start(); lastConfig?.let { mjpeg.feed(it) } }
        updateDaemon()
        requestKeyFrame(force = true)
        log("viewer connected ${ws.remote} (${v.mode}), total ${viewers.size}")
        return v
    }

    fun removeViewer(v: Viewer) {
        if (!viewers.remove(v)) return
        v.wake()
        log("viewer left ${v.ws.remote}, total ${viewers.size}")
        if (viewers.none { it.mode == "mjpeg" }) mjpeg.stop()
        if (viewers.isEmpty()) {
            // Short grace period so a page reload doesn't restart the encoder.
            disableTask = timer.schedule({ if (viewers.isEmpty()) updateDaemon() }, 5, TimeUnit.SECONDS)
        }
    }

    fun onDaemonConnected() {
        lastConfig = null
        currentBitrate = targetBitrate
        updateDaemon()
    }

    fun updateDaemon() {
        daemon()?.configure(viewers.isNotEmpty(), maxSize, currentBitrate.coerceAtMost(targetBitrate), fps)
    }

    fun applyQuality(maxSize: Int?, bitrate: Int?, fps: Int?, adaptive: Boolean?) {
        maxSize?.let { this.maxSize = it.coerceIn(0, 4096) }
        bitrate?.let { targetBitrate = it.coerceIn(300_000, 40_000_000); currentBitrate = targetBitrate }
        fps?.let { this.fps = it.coerceIn(5, 120) }
        adaptive?.let { this.adaptive = it }
        for (v in viewers) v.needKey = true
        updateDaemon()
        broadcastText(infoMessage().toString())
    }

    fun requestKeyFrame(force: Boolean = false) {
        val now = System.currentTimeMillis()
        if (!force && now - lastKeyRequest < 500) return
        lastKeyRequest = now
        daemon()?.requestKeyFrame()
    }

    fun viewerWantsKey(v: Viewer) { v.needKey = true; requestKeyFrame() }

    /** Called from the daemon reader thread for every encoded packet. */
    fun onVideo(pk: ByteArray) {
        if (pk[0].toInt() and Proto.FLAG_CONFIG != 0) lastConfig = pk
        frames++; bytes += pk.size
        for (v in viewers) if (v.mode == "h264") v.offerVideo(pk)
        if (viewers.any { it.mode == "mjpeg" }) mjpeg.feed(pk)
    }

    fun onInfo(info: JSONObject) {
        lastInfo = info
        mjpeg.setSize(info.optInt("videoW", 0), info.optInt("videoH", 0))
        broadcastText(infoMessage().toString())
    }

    fun infoMessage(): JSONObject = JSONObject(lastInfo.toString()).apply {
        put("t", "info")
        put("maxSize", maxSize); put("targetBitrate", targetBitrate); put("currentBitrate", currentBitrate)
        put("fpsLimit", fps); put("adaptive", adaptive); put("viewers", viewers.size)
        put("daemon", daemon()?.connected == true)
    }

    fun broadcastText(s: String) { for (v in viewers) v.ws.sendText(s) }

    private fun broadcastJpeg(jpeg: ByteArray) { for (v in viewers) if (v.mode == "mjpeg") v.offerJpeg(jpeg) }

    private fun onCongestion(v: Viewer) {
        val now = System.currentTimeMillis()
        if (adaptive && now - lastCongestion > 1500) {
            currentBitrate = maxOf(MIN_BITRATE, (currentBitrate * 0.7).toInt())
            daemon()?.setBitrate(currentBitrate)
            log("congestion at ${v.ws.remote}: bitrate → ${currentBitrate / 1000} kbps")
        }
        lastCongestion = now
        requestKeyFrame()
    }

    private fun tick() {
        statFps = frames; statKbps = (bytes * 8 / 1000).toInt()
        frames = 0; bytes = 0
        val now = System.currentTimeMillis()
        if (adaptive && currentBitrate < targetBitrate && now - lastCongestion > 6000 && viewers.isNotEmpty()) {
            currentBitrate = minOf(targetBitrate, (currentBitrate * 1.15).toInt() + 100_000)
            daemon()?.setBitrate(currentBitrate)
            lastCongestion = now - 3000 // step again in ~3 s
        }
    }

    fun shutdown() {
        mjpeg.stop()
        for (v in viewers) v.ws.close()
        viewers.clear()
        timer.shutdownNow()
    }

    companion object {
        val TYPE_VIDEO = byteArrayOf(1)
        val TYPE_JPEG = byteArrayOf(2)
        const val MAX_QUEUE_BYTES = 2_000_000
        const val MAX_QUEUE_FRAMES = 40
        const val MIN_BITRATE = 600_000
    }
}
