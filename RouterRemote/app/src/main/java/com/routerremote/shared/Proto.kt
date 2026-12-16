package com.routerremote.shared

import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.IOException

/**
 * Wire protocol between the app (foreground service) and the root daemon, over a
 * 127.0.0.1-only TCP socket. Every packet is: type (1 byte) + length (4 bytes BE) + payload.
 * The first packet from the app must be [C_AUTH] with the random token the daemon got on stdin.
 */
object Proto {
    const val DEFAULT_PORT = 27199
    const val MAX_PACKET = 16 * 1024 * 1024

    // app -> daemon
    const val C_AUTH = 0x01
    const val C_CONFIG = 0x02      // JSON {enabled, maxSize, bitrate, fps}
    const val C_KEYFRAME = 0x03    // empty
    const val C_BITRATE = 0x04     // int32
    const val C_INPUT = 0x05       // JSON input event
    const val C_PING = 0x06

    // daemon -> app
    const val D_VIDEO = 0x41       // flags(1) + pts µs (8) + Annex-B data
    const val D_INFO = 0x42        // JSON
    const val D_LOG = 0x43         // UTF-8 text
    const val D_PONG = 0x44

    const val FLAG_CONFIG = 1
    const val FLAG_KEY = 2

    @Throws(IOException::class)
    fun write(out: DataOutputStream, type: Int, payload: ByteArray, off: Int = 0, len: Int = payload.size) {
        synchronized(out) {
            out.writeByte(type)
            out.writeInt(len)
            out.write(payload, off, len)
            out.flush()
        }
    }

    class Packet(val type: Int, val data: ByteArray)

    @Throws(IOException::class)
    fun read(input: DataInputStream): Packet {
        val type = input.readUnsignedByte()
        val len = input.readInt()
        if (len < 0 || len > MAX_PACKET) throw IOException("bad packet length $len")
        val data = ByteArray(len)
        input.readFully(data)
        return Packet(type, data)
    }
}
