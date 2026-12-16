package com.routerremote.web

import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketException
import java.net.URLDecoder
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocket

class Request(
    val method: String,
    val path: String,
    val query: Map<String, String>,
    val headers: Map<String, String>,
    val body: ByteArray,
    val remote: InetAddress,
    val secure: Boolean,
) {
    fun header(name: String) = headers[name.lowercase()]
    fun cookie(name: String): String? = header("cookie")?.split(';')?.map { it.trim() }
        ?.firstOrNull { it.startsWith("$name=") }?.substringAfter('=')
}

class Response(
    val status: Int,
    val contentType: String = "application/json; charset=utf-8",
    val body: ByteArray = ByteArray(0),
    val headers: Map<String, String> = emptyMap(),
) {
    companion object {
        fun json(status: Int, json: String, headers: Map<String, String> = emptyMap()) =
            Response(status, "application/json; charset=utf-8", json.toByteArray(), headers)
        fun text(status: Int, s: String) = Response(status, "text/plain; charset=utf-8", s.toByteArray())
    }
}

/** Handed to the handler: lets a route take over the socket (WebSocket upgrade). */
class Connection(val socket: Socket, val input: InputStream, val output: OutputStream) {
    @Volatile var upgraded = false
}

fun interface HttpHandler {
    /** Return null after taking over the connection (WebSocket). */
    fun handle(req: Request, conn: Connection): Response?
}

/**
 * Small blocking HTTP/1.1 server (keep-alive, Content-Length bodies) with optional TLS and an
 * access filter applied at accept time. One thread per connection: the number of clients of a
 * personal remote is tiny, and blocking I/O keeps per-frame latency minimal.
 */
class HttpServer(
    private val port: Int,
    private val ssl: SSLContext?,
    private val accessAllowed: (Socket) -> Boolean,
    private val handler: HttpHandler,
    private val log: (String) -> Unit,
) {
    private val running = AtomicBoolean(false)
    private var server: ServerSocket? = null
    private val pool = Executors.newCachedThreadPool { r -> Thread(r, "http-$port").apply { isDaemon = true } }
    val secure get() = ssl != null

    fun start() {
        val ss = if (ssl != null) ssl.serverSocketFactory.createServerSocket() else ServerSocket()
        ss.reuseAddress = true
        ss.bind(InetSocketAddress(port), 64)
        server = ss
        running.set(true)
        Thread({
            while (running.get()) {
                val s = try { ss.accept() } catch (e: IOException) { if (running.get()) log("accept: ${e.message}"); continue }
                if (!accessAllowed(s)) {
                    log("blocked ${s.inetAddress.hostAddress} (outside Local/Tailscale)")
                    try { s.close() } catch (_: Throwable) {}
                    continue
                }
                pool.execute { serve(s) }
            }
        }, "http-accept-$port").apply { isDaemon = true; start() }
        log("${if (ssl != null) "HTTPS" else "HTTP"} listening on :$port")
    }

    fun stop() {
        running.set(false)
        try { server?.close() } catch (_: Throwable) {}
        pool.shutdownNow()
    }

    private fun serve(s: Socket) {
        val conn: Connection
        try {
            s.tcpNoDelay = true
            s.soTimeout = 30_000
            if (s is SSLSocket) {
                s.enabledProtocols = s.supportedProtocols.filter { it == "TLSv1.2" || it == "TLSv1.3" }.toTypedArray()
                s.startHandshake()
            }
            conn = Connection(s, BufferedInputStream(s.getInputStream(), 16 * 1024), BufferedOutputStream(s.getOutputStream(), 64 * 1024))
        } catch (_: Throwable) {
            try { s.close() } catch (_: Throwable) {}
            return
        }
        try {
            while (true) {
                val req = readRequest(conn.input, s.inetAddress, s is SSLSocket) ?: break
                val resp = try {
                    handler.handle(req, conn)
                } catch (t: Throwable) {
                    log("handler error ${req.path}: $t")
                    Response.text(500, "internal error")
                }
                if (conn.upgraded || resp == null) return // socket owned by the WebSocket now
                val keepAlive = !req.header("connection").equals("close", true)
                writeResponse(conn.output, resp, keepAlive, req.method == "HEAD")
                if (!keepAlive) break
            }
        } catch (_: SocketException) {
        } catch (_: IOException) {
        } catch (t: Throwable) {
            log("connection error: $t")
        } finally {
            if (!conn.upgraded) try { s.close() } catch (_: Throwable) {}
        }
    }

    private fun readLine(input: InputStream, max: Int = 8192): String? {
        val sb = StringBuilder()
        while (true) {
            val c = input.read()
            if (c < 0) return if (sb.isEmpty()) null else sb.toString()
            if (c == '\n'.code) break
            if (c != '\r'.code) sb.append(c.toChar())
            if (sb.length > max) throw IOException("line too long")
        }
        return sb.toString()
    }

    private fun readRequest(input: InputStream, remote: InetAddress, secure: Boolean): Request? {
        val line = readLine(input) ?: return null
        val parts = line.split(' ')
        if (parts.size < 3) throw IOException("bad request line")
        val headers = HashMap<String, String>()
        var count = 0
        while (true) {
            val h = readLine(input) ?: throw IOException("eof in headers")
            if (h.isEmpty()) break
            if (++count > 100) throw IOException("too many headers")
            val i = h.indexOf(':')
            if (i > 0) headers[h.substring(0, i).trim().lowercase()] = h.substring(i + 1).trim()
        }
        val len = headers["content-length"]?.toIntOrNull() ?: 0
        if (len < 0 || len > MAX_BODY) throw IOException("body too large")
        val body = ByteArray(len)
        var off = 0
        while (off < len) {
            val n = input.read(body, off, len - off)
            if (n < 0) throw IOException("eof in body")
            off += n
        }
        val target = parts[1]
        val q = target.indexOf('?')
        val path = if (q >= 0) target.substring(0, q) else target
        val query = if (q >= 0) parseQuery(target.substring(q + 1)) else emptyMap()
        return Request(parts[0].uppercase(), URLDecoder.decode(path, "UTF-8"), query, headers, body, remote, secure)
    }

    private fun writeResponse(out: OutputStream, r: Response, keepAlive: Boolean, head: Boolean) {
        val sb = StringBuilder()
        sb.append("HTTP/1.1 ${r.status} ${reason(r.status)}\r\n")
        sb.append("Content-Type: ${r.contentType}\r\n")
        sb.append("Content-Length: ${r.body.size}\r\n")
        sb.append("Connection: ${if (keepAlive) "keep-alive" else "close"}\r\n")
        sb.append("X-Content-Type-Options: nosniff\r\n")
        sb.append("X-Frame-Options: DENY\r\n")
        sb.append("Referrer-Policy: no-referrer\r\n")
        if (!r.headers.containsKey("Cache-Control")) sb.append("Cache-Control: no-store\r\n")
        for ((k, v) in r.headers) sb.append("$k: $v\r\n")
        sb.append("\r\n")
        out.write(sb.toString().toByteArray())
        if (!head) out.write(r.body)
        out.flush()
    }

    companion object {
        const val MAX_BODY = 256 * 1024

        fun parseQuery(q: String): Map<String, String> = q.split('&').filter { it.isNotEmpty() }.associate {
            val i = it.indexOf('=')
            if (i < 0) URLDecoder.decode(it, "UTF-8") to ""
            else URLDecoder.decode(it.substring(0, i), "UTF-8") to URLDecoder.decode(it.substring(i + 1), "UTF-8")
        }

        fun reason(code: Int) = when (code) {
            101 -> "Switching Protocols"; 200 -> "OK"; 204 -> "No Content"; 301 -> "Moved Permanently"
            302 -> "Found"; 400 -> "Bad Request"; 401 -> "Unauthorized"; 403 -> "Forbidden"
            404 -> "Not Found"; 405 -> "Method Not Allowed"; 429 -> "Too Many Requests"
            503 -> "Service Unavailable"; else -> if (code >= 500) "Server Error" else "OK"
        }
    }
}
