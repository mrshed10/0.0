package com.routerremote.daemon

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.os.Build
import android.os.Bundle
import com.routerremote.shared.Proto
import org.json.JSONObject
import java.io.InputStream
import java.util.concurrent.atomic.AtomicBoolean

interface FrameSink {
    fun onFrame(flags: Int, ptsUs: Long, data: ByteArray, off: Int, len: Int)
    fun onInfo(info: JSONObject)
}

data class StreamConfig(val maxSize: Int, val bitrate: Int, val fps: Int) {
    companion object {
        fun from(j: JSONObject) = StreamConfig(
            maxSize = j.optInt("maxSize", 1280).coerceIn(0, 4096),
            bitrate = j.optInt("bitrate", 6_000_000).coerceIn(200_000, 40_000_000),
            fps = j.optInt("fps", 60).coerceIn(5, 120),
        )
    }
}

/**
 * Capture → hardware H.264 encoder loop. Restarts itself on rotation/size change and on encoder
 * errors (with smaller sizes). If no in-process capture strategy works it switches to the
 * `screenrecord` fallback for the rest of the daemon's life.
 */
class VideoStreamer(
    private val sink: FrameSink,
    @Volatile var config: StreamConfig,
    private val preferSecure: Boolean,
) : Thread("video") {
    private val running = AtomicBoolean(true)
    private val restart = AtomicBoolean(false)
    @Volatile private var codec: MediaCodec? = null
    @Volatile private var recorder: ScreenRecordFallback? = null
    @Volatile private var lastDisplay: DeviceState.Display? = null
    @Volatile var currentBitrate = config.bitrate; private set
    @Volatile var method = "none"; private set
    private var sizeCap = Int.MAX_VALUE

    fun requestRestart() { restart.set(true) }

    fun shutdown() {
        running.set(false)
        restart.set(true)
        recorder?.stop()
        interrupt()
    }

    fun requestKeyFrame() {
        val c = codec
        if (c != null) {
            try { c.setParameters(Bundle().apply { putInt(MediaCodec.PARAMETER_KEY_REQUEST_SYNC_FRAME, 0) }) } catch (_: Throwable) {}
        } else recorder?.requestKeyFrame()
    }

    fun setBitrate(bps: Int) {
        currentBitrate = bps.coerceIn(200_000, 40_000_000)
        val c = codec
        if (c != null) {
            try { c.setParameters(Bundle().apply { putInt(MediaCodec.PARAMETER_KEY_VIDEO_BITRATE, currentBitrate) }) } catch (_: Throwable) {}
        }
    }

    /** Called by the monitor thread; restarts the encoder when the display geometry changes. */
    fun checkDisplay(d: DeviceState.Display) {
        val last = lastDisplay ?: return
        if (last.width != d.width || last.height != d.height || last.rotation != d.rotation) {
            Log.i("display changed ${last.width}x${last.height}@${last.rotation} -> ${d.width}x${d.height}@${d.rotation}")
            restart.set(true)
            recorder?.stop()
        }
    }

    override fun run() {
        var failures = 0
        var captureBroken = false
        while (running.get()) {
            restart.set(false)
            val display = DeviceState.display()
            if (display == null) {
                Log.e("no display info"); sleepQuiet(1000); continue
            }
            lastDisplay = display
            val cfg = config
            val (w, h) = computeSize(display.width, display.height, minOf(if (cfg.maxSize <= 0) Int.MAX_VALUE else cfg.maxSize, sizeCap))
            try {
                if (captureBroken) runScreenRecord(display, w, h, cfg) else runEncoder(display, w, h, cfg)
                failures = 0
            } catch (e: CaptureException) {
                Log.e("capture unavailable, switching to screenrecord fallback", e)
                captureBroken = true
            } catch (t: Throwable) {
                if (!running.get()) break
                failures++
                Log.e("encoder failure #$failures at ${w}x$h", t)
                // Downsize on repeated failures: some encoders reject large/odd sizes.
                sizeCap = SIZE_STEPS.firstOrNull { it < maxOf(w, h) } ?: 640
                if (failures > 6) {
                    sendInfo(display, w, h, "encoder failed: ${Log.describe(t)}")
                    sleepQuiet(3000)
                } else sleepQuiet(200)
            }
        }
        Log.i("video thread exit")
    }

    private class CaptureException(msg: String) : Exception(msg)

    private fun runEncoder(display: DeviceState.Display, w: Int, h: Int, cfg: StreamConfig) {
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, w, h).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface)
            setInteger(MediaFormat.KEY_BIT_RATE, currentBitrate)
            setInteger(MediaFormat.KEY_FRAME_RATE, 60)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 10)
            // Keep emitting frames on a static screen so late joiners/players don't stall.
            setLong(MediaFormat.KEY_REPEAT_PREVIOUS_FRAME_AFTER, 100_000)
            setFloat("max-fps-to-encoder", cfg.fps.toFloat())
            setInteger(MediaFormat.KEY_PRIORITY, 0)
            if (Build.VERSION.SDK_INT >= 29) setInteger(MediaFormat.KEY_MAX_B_FRAMES, 0)
        }
        val c = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        val capture = ScreenCapture(preferSecure)
        var surface: android.view.Surface? = null
        try {
            c.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            surface = c.createInputSurface()
            try {
                capture.start(surface, display, w, h)
            } catch (t: Throwable) {
                throw CaptureException(Log.describe(t))
            }
            c.start()
            codec = c
            method = capture.method + " / " + c.name
            sendInfo(display, w, h, null)
            val info = MediaCodec.BufferInfo()
            var buf = ByteArray(256 * 1024)
            while (running.get() && !restart.get()) {
                val idx = c.dequeueOutputBuffer(info, 100_000)
                if (idx < 0) continue
                try {
                    if (info.size > 0) {
                        val bb = c.getOutputBuffer(idx)!!
                        if (buf.size < info.size) buf = ByteArray(info.size + 64 * 1024)
                        bb.position(info.offset); bb.get(buf, 0, info.size)
                        var flags = 0
                        if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) flags = flags or Proto.FLAG_CONFIG
                        if (info.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME != 0) flags = flags or Proto.FLAG_KEY
                        sink.onFrame(flags, info.presentationTimeUs, buf, 0, info.size)
                    }
                } finally {
                    c.releaseOutputBuffer(idx, false)
                }
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) break
            }
        } finally {
            codec = null
            capture.stop()
            try { c.stop() } catch (_: Throwable) {}
            try { c.release() } catch (_: Throwable) {}
            try { surface?.release() } catch (_: Throwable) {}
        }
    }

    private fun runScreenRecord(display: DeviceState.Display, w: Int, h: Int, cfg: StreamConfig) {
        val r = ScreenRecordFallback(sink, w, h, currentBitrate)
        recorder = r
        method = "screenrecord (fallback)"
        sendInfo(display, w, h, null)
        try {
            r.run { !running.get() || restart.get() }
        } finally {
            recorder = null
            r.stop()
        }
    }

    private fun sendInfo(d: DeviceState.Display, w: Int, h: Int, error: String?) {
        sink.onInfo(JSONObject().apply {
            put("displayW", d.width); put("displayH", d.height); put("rotation", d.rotation)
            put("videoW", w); put("videoH", h); put("method", method)
            put("bitrate", currentBitrate); put("fps", config.fps)
            if (error != null) put("error", error)
        })
    }

    companion object {
        val SIZE_STEPS = intArrayOf(1920, 1600, 1280, 1024, 800, 640)

        fun computeSize(dw: Int, dh: Int, maxSize: Int): Pair<Int, Int> {
            var w = dw; var h = dh
            val longest = maxOf(w, h)
            if (longest > maxSize) {
                if (w >= h) { h = (h.toLong() * maxSize / w).toInt(); w = maxSize }
                else { w = (w.toLong() * maxSize / h).toInt(); h = maxSize }
            }
            return Pair(maxOf(16, w and 7.inv()), maxOf(16, h and 7.inv()))
        }

        fun sleepQuiet(ms: Long) = try { sleep(ms) } catch (_: InterruptedException) {}
    }
}

/**
 * Last-resort capture: the system `screenrecord` binary streaming raw H.264 (Annex-B) to stdout.
 * Restarted every ~3 minutes (its time limit) and on key-frame requests.
 */
class ScreenRecordFallback(private val sink: FrameSink, private val w: Int, private val h: Int, private val bitrate: Int) {
    @Volatile private var proc: Process? = null
    @Volatile private var stopped = false
    @Volatile private var lastRestart = 0L
    private var fastFailures = 0

    fun stop() { stopped = true; proc?.destroy() }

    fun requestKeyFrame() {
        val now = System.currentTimeMillis()
        if (now - lastRestart > 3000) proc?.destroy() // a new process starts with SPS/PPS + IDR
    }

    fun run(shouldStop: () -> Boolean) {
        val t0 = System.nanoTime()
        while (!stopped && !shouldStop()) {
            lastRestart = System.currentTimeMillis()
            val p = ProcessBuilder(
                "screenrecord", "--output-format=h264", "--size", "${w}x$h",
                "--bit-rate", bitrate.toString(), "--time-limit", "180", "-",
            ).redirectErrorStream(false).start()
            proc = p
            var produced = false
            try {
                AnnexBSplitter { flags, data, len ->
                    produced = true
                    sink.onFrame(flags, (System.nanoTime() - t0) / 1000, data, 0, len)
                }.pump(p.inputStream) { stopped || shouldStop() }
            } catch (t: Throwable) {
                if (!stopped) Log.w("screenrecord stream ended", t)
            } finally {
                p.destroy()
            }
            if (!produced && !stopped) {
                val err = try { p.errorStream.bufferedReader().readText().take(300) } catch (_: Throwable) { "" }
                if (++fastFailures >= 3) throw IllegalStateException("screenrecord produced no video: $err")
                VideoStreamer.sleepQuiet(1000)
            } else fastFailures = 0
            if (!stopped && !shouldStop()) VideoStreamer.sleepQuiet(100)
        }
    }
}

/** Splits an Annex-B byte stream into access units: SPS/PPS -> config packet, slices -> frames. */
class AnnexBSplitter(private val emit: (flags: Int, data: ByteArray, len: Int) -> Unit) {
    private var buf = ByteArray(1 shl 20)
    private var len = 0

    fun pump(input: InputStream, stop: () -> Boolean) {
        val tmp = ByteArray(64 * 1024)
        while (!stop()) {
            val n = input.read(tmp)
            if (n < 0) break
            feed(tmp, n)
        }
    }

    fun feed(data: ByteArray, n: Int) {
        if (len + n > buf.size) buf = buf.copyOf(maxOf(buf.size * 2, len + n))
        System.arraycopy(data, 0, buf, len, n); len += n
        drain()
    }

    private val pending = java.io.ByteArrayOutputStream()
    private var pendingConfig = false
    private var pendingKey = false

    private fun startCodeAt(i: Int) = i + 3 < len && buf[i].toInt() == 0 && buf[i + 1].toInt() == 0 &&
        (buf[i + 2].toInt() == 1 || (buf[i + 2].toInt() == 0 && buf[i + 3].toInt() == 1))

    private fun drain() {
        // Find complete NAL units (start code .. next start code).
        var first = -1
        var i = 0
        while (i < len) { if (startCodeAt(i)) { first = i; break }; i++ }
        if (first < 0) return
        var start = first
        var j = start + 3
        while (j < len) {
            if (startCodeAt(j)) {
                nal(start, j)
                start = j
                j += 3
            } else j++
        }
        System.arraycopy(buf, start, buf, 0, len - start)
        len -= start
    }

    private fun nal(s: Int, e: Int) {
        val hdr = if (buf[s + 2].toInt() == 1) s + 3 else s + 4
        if (hdr >= e) return
        val type = buf[hdr].toInt() and 0x1f
        when (type) {
            7, 8 -> { // SPS / PPS
                if (!pendingConfig) pending.reset() // drop stray SEI before the parameter sets
                pendingConfig = true
                pending.write(buf, s, e - s)
                if (type == 8) flush()
            }
            1, 5 -> {
                if (pendingConfig) flush()
                if (type == 5) pendingKey = true
                pending.write(buf, s, e - s)
                flush()
            }
            9 -> {} // access unit delimiter: not needed
            else -> pending.write(buf, s, e - s) // SEI etc. travel with the next unit
        }
    }

    private fun flush() {
        if (pending.size() == 0) return
        val bytes = pending.toByteArray()
        val flags = (if (pendingConfig) Proto.FLAG_CONFIG else 0) or (if (pendingKey) Proto.FLAG_KEY else 0)
        emit(flags, bytes, bytes.size)
        pending.reset(); pendingConfig = false; pendingKey = false
    }
}
