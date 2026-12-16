package com.routerremote.web

import java.io.ByteArrayOutputStream
import java.io.EOFException
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.Socket
import java.security.MessageDigest
import java.util.Base64

/** Server side of RFC 6455 (no extensions). Writes are thread-safe; reading happens in [readLoop]. */
class WebSocket(private val socket: Socket, private val input: InputStream, private val output: OutputStream) {
    @Volatile var closed = false; private set
    val remote: String = socket.inetAddress.hostAddress ?: "?"

    interface Listener {
        fun onText(ws: WebSocket, text: String)
        fun onClose(ws: WebSocket)
    }

    fun sendText(s: String) = sendFrame(OP_TEXT, s.toByteArray(), 0, -1, null)

    /** Binary message made of [prefix] followed by data[off, off+len). */
    fun sendBinary(prefix: ByteArray?, data: ByteArray, off: Int = 0, len: Int = data.size) =
        sendFrame(OP_BINARY, data, off, len, prefix)

    private val header = ByteArray(10)

    private fun sendFrame(op: Int, data: ByteArray, off: Int, lenArg: Int, prefix: ByteArray?): Boolean {
        if (closed) return false
        val len = if (lenArg < 0) data.size else lenArg
        val total = len + (prefix?.size ?: 0)
        try {
            synchronized(output) {
                header[0] = (0x80 or op).toByte()
                val hl = when {
                    total < 126 -> { header[1] = total.toByte(); 2 }
                    total < 65536 -> { header[1] = 126; header[2] = (total shr 8).toByte(); header[3] = total.toByte(); 4 }
                    else -> {
                        header[1] = 127
                        for (i in 0 until 8) header[2 + i] = (total.toLong() ushr (56 - 8 * i)).toByte()
                        10
                    }
                }
                output.write(header, 0, hl)
                if (prefix != null) output.write(prefix)
                output.write(data, off, len)
                output.flush()
            }
            return true
        } catch (_: IOException) {
            close(); return false
        }
    }

    fun readLoop(listener: Listener) {
        val message = ByteArrayOutputStream()
        var messageOp = 0
        try {
            socket.soTimeout = 0
            while (!closed) {
                val b0 = readByte()
                val b1 = readByte()
                val fin = b0 and 0x80 != 0
                val op = b0 and 0x0f
                val masked = b1 and 0x80 != 0
                var len = (b1 and 0x7f).toLong()
                if (len == 126L) len = ((readByte() shl 8) or readByte()).toLong()
                else if (len == 127L) { len = 0; repeat(8) { len = (len shl 8) or readByte().toLong() } }
                if (len > MAX_MESSAGE) throw IOException("frame too large")
                if (!masked) throw IOException("client frames must be masked")
                val mask = ByteArray(4).also { readFully(it) }
                val payload = ByteArray(len.toInt()).also { readFully(it) }
                for (i in payload.indices) payload[i] = (payload[i].toInt() xor mask[i and 3].toInt()).toByte()
                when (op) {
                    OP_CLOSE -> { sendFrame(OP_CLOSE, payload, 0, minOf(payload.size, 2), null); break }
                    OP_PING -> sendFrame(OP_PONG, payload, 0, -1, null)
                    OP_PONG -> {}
                    OP_TEXT, OP_BINARY, OP_CONT -> {
                        if (op != OP_CONT) { message.reset(); messageOp = op }
                        message.write(payload)
                        if (message.size() > MAX_MESSAGE) throw IOException("message too large")
                        if (fin && messageOp == OP_TEXT) listener.onText(this, message.toString("UTF-8"))
                    }
                }
            }
        } catch (_: Throwable) {
        } finally {
            close()
            listener.onClose(this)
        }
    }

    private fun readByte(): Int {
        val b = input.read()
        if (b < 0) throw EOFException()
        return b
    }

    private fun readFully(buf: ByteArray) {
        var off = 0
        while (off < buf.size) {
            val n = input.read(buf, off, buf.size - off)
            if (n < 0) throw EOFException()
            off += n
        }
    }

    fun close() {
        if (closed) return
        closed = true
        try { socket.close() } catch (_: Throwable) {}
    }

    companion object {
        const val OP_CONT = 0; const val OP_TEXT = 1; const val OP_BINARY = 2
        const val OP_CLOSE = 8; const val OP_PING = 9; const val OP_PONG = 10
        const val MAX_MESSAGE = 1L shl 20

        fun acceptKey(key: String): String = Base64.getEncoder().encodeToString(
            MessageDigest.getInstance("SHA-1").digest((key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").toByteArray()),
        )

        /** Completes the upgrade handshake; returns null if the request isn't a valid upgrade. */
        fun upgrade(req: Request, conn: Connection): WebSocket? {
            val key = req.header("sec-websocket-key") ?: return null
            if (!req.header("upgrade").equals("websocket", true)) return null
            val resp = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" +
                "Sec-WebSocket-Accept: ${acceptKey(key)}\r\n\r\n"
            conn.output.write(resp.toByteArray())
            conn.output.flush()
            conn.upgraded = true
            return WebSocket(conn.socket, conn.input, conn.output)
        }
    }
}
