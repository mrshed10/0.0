package com.routerremote.service

import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.YuvImage
import android.media.Image
import android.media.MediaCodec
import android.media.MediaFormat
import com.routerremote.shared.Proto
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

/**
 * Universal fallback for browsers that can decode neither WebCodecs nor MSE H.264: decodes the
 * shared H.264 stream with the phone's hardware decoder and re-encodes ~12 JPEG frames per second.
 * Only runs while at least one MJPEG viewer is connected.
 */
class MjpegTranscoder(private val onJpeg: (ByteArray) -> Unit, private val log: (String) -> Unit) {
    @Volatile var fps = 12
    @Volatile var quality = 60
    private val queue = LinkedBlockingQueue<ByteArray>(90)
    @Volatile private var thread: Thread? = null
    @Volatile private var width = 0
    @Volatile private var height = 0
    @Volatile private var csd: ByteArray? = null

    @Synchronized
    fun start() {
        if (thread != null) return
        queue.clear()
        thread = Thread({ loop() }, "mjpeg").apply { isDaemon = true; start() }
        log("MJPEG transcoder started")
    }

    @Synchronized
    fun stop() {
        thread?.interrupt(); thread = null
    }

    fun setSize(w: Int, h: Int) { width = w; height = h }

    fun feed(pk: ByteArray) {
        if (thread == null) return
        if (!queue.offer(pk)) queue.clear() // decoder fell behind: resync at the next key frame
    }

    private fun loop() {
        var codec: MediaCodec? = null
        var lastEmit = 0L
        val info = MediaCodec.BufferInfo()
        try {
            while (!Thread.currentThread().isInterrupted) {
                val pk = queue.poll(200, TimeUnit.MILLISECONDS) ?: continue
                val flags = pk[0].toInt()
                val pts = ByteBuffer.wrap(pk, 1, 8).long
                if (flags and Proto.FLAG_CONFIG != 0) {
                    csd = pk.copyOfRange(9, pk.size)
                    codec?.let { release(it) }; codec = null
                    continue
                }
                if (codec == null) {
                    val c = csd ?: continue
                    if (flags and Proto.FLAG_KEY == 0 || width <= 0) continue
                    codec = try {
                        MediaCodec.createDecoderByType(MediaFormat.MIMETYPE_VIDEO_AVC).apply {
                            val f = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height)
                            f.setByteBuffer("csd-0", ByteBuffer.wrap(c))
                            configure(f, null, null, 0)
                            start()
                        }
                    } catch (t: Throwable) {
                        log("MJPEG decoder: $t"); Thread.sleep(2000); null
                    } ?: continue
                }
                val dec = codec!!
                try {
                    val inIdx = dec.dequeueInputBuffer(20_000)
                    if (inIdx >= 0) {
                        val buf = dec.getInputBuffer(inIdx)!!
                        buf.clear(); buf.put(pk, 9, pk.size - 9)
                        dec.queueInputBuffer(inIdx, 0, pk.size - 9, pts, 0)
                    }
                    while (true) {
                        val outIdx = dec.dequeueOutputBuffer(info, 0)
                        if (outIdx < 0) break
                        val now = System.currentTimeMillis()
                        if (now - lastEmit >= 1000L / fps) {
                            lastEmit = now
                            dec.getOutputImage(outIdx)?.use { img -> onJpeg(toJpeg(img, quality)) }
                        }
                        dec.releaseOutputBuffer(outIdx, false)
                    }
                } catch (t: Throwable) {
                    log("MJPEG decode error: $t")
                    release(dec); codec = null
                }
            }
        } catch (_: InterruptedException) {
        } finally {
            codec?.let { release(it) }
            log("MJPEG transcoder stopped")
        }
    }

    private fun release(c: MediaCodec) {
        try { c.stop() } catch (_: Throwable) {}
        try { c.release() } catch (_: Throwable) {}
    }

    companion object {
        /** YUV_420_888 → NV21 → JPEG (YuvImage does the encoding natively). */
        fun toJpeg(img: Image, quality: Int): ByteArray {
            val crop = img.cropRect
            val w = crop.width() and 1.inv()
            val h = crop.height() and 1.inv()
            val nv21 = ByteArray(w * h * 3 / 2)
            val y = img.planes[0]; val u = img.planes[1]; val v = img.planes[2]
            val yb = y.buffer; val ub = u.buffer; val vb = v.buffer
            var o = 0
            for (row in 0 until h) {
                val base = (row + crop.top) * y.rowStride + crop.left * y.pixelStride
                if (y.pixelStride == 1) {
                    yb.position(base); yb.get(nv21, o, w); o += w
                } else for (col in 0 until w) nv21[o++] = yb.get(base + col * y.pixelStride)
            }
            for (row in 0 until h / 2) {
                val ur = (row + crop.top / 2) * u.rowStride
                val vr = (row + crop.top / 2) * v.rowStride
                for (col in 0 until w / 2) {
                    val cx = col + crop.left / 2
                    nv21[o++] = vb.get(vr + cx * v.pixelStride)
                    nv21[o++] = ub.get(ur + cx * u.pixelStride)
                }
            }
            val out = ByteArrayOutputStream(w * h / 4)
            YuvImage(nv21, ImageFormat.NV21, w, h, null).compressToJpeg(Rect(0, 0, w, h), quality, out)
            return out.toByteArray()
        }
    }
}
