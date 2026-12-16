package com.routerremote.web

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.DataInputStream
import java.io.File
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.nio.file.Files
import java.security.SecureRandom
import java.security.cert.X509Certificate
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.TrustManager
import javax.net.ssl.X509TrustManager

class TlsAndServerTest {
    private val servers = ArrayList<HttpServer>()
    @After fun stop() = servers.forEach { it.stop() }

    private fun freePort() = ServerSocket(0).use { it.localPort }

    private val echo = HttpHandler { req, conn ->
        if (req.path == "/ws") {
            val ws = WebSocket.upgrade(req, conn)!!
            ws.readLoop(object : WebSocket.Listener {
                override fun onText(ws: WebSocket, text: String) {
                    ws.sendText("echo:$text")
                    ws.sendBinary(byteArrayOf(1), ByteArray(70_000) { it.toByte() })
                }
                override fun onClose(ws: WebSocket) {}
            })
            null
        } else Response.json(200, """{"path":"${req.path}","q":"${req.query["a"]}","body":${req.body.size}}""")
    }

    @Test fun selfSignedCertificateIsValid() {
        val cert = SelfSignedCert.generate("Router Remote", listOf("localhost"), listOf(InetAddress.getByName("192.168.43.1")))
        cert.checkValidity()
        cert.verify(cert.publicKey)
        assertEquals(3, cert.version)
        assertTrue(cert.extendedKeyUsage.contains("1.3.6.1.5.5.7.3.1"))
        val sans = cert.subjectAlternativeNames.map { it[1].toString() }
        assertTrue(sans.contains("localhost") && sans.contains("192.168.43.1"))
        assertTrue((cert.notAfter.time - cert.notBefore.time) / 86_400_000L <= 825)
    }

    @Test fun httpsServesRequests() {
        val dir = Files.createTempDirectory("tls").toFile()
        val ctx = SelfSignedCert.sslContext(dir, listOf(InetAddress.getByName("127.0.0.1")))
        assertTrue(File(dir, "tls.crt").exists())
        // Reload from disk path.
        SelfSignedCert.sslContext(dir, emptyList())
        val port = freePort()
        HttpServer(port, ctx, { true }, echo, {}).also { it.start(); servers += it }
        val trustAll = SSLContext.getInstance("TLS").apply {
            init(null, arrayOf<TrustManager>(object : X509TrustManager {
                override fun checkClientTrusted(c: Array<out X509Certificate>?, a: String?) {}
                override fun checkServerTrusted(c: Array<out X509Certificate>?, a: String?) {}
                override fun getAcceptedIssuers() = arrayOf<X509Certificate>()
            }), SecureRandom())
        }
        val c = java.net.URI("https://127.0.0.1:$port/api/x?a=%D8%A8").toURL().openConnection() as HttpsURLConnection
        c.sslSocketFactory = trustAll.socketFactory
        c.setHostnameVerifier { _, _ -> true }
        assertEquals(200, c.responseCode)
        assertEquals("""{"path":"/api/x","q":"ب","body":0}""", c.inputStream.bufferedReader().readText())
    }

    @Test fun accessFilterClosesConnection() {
        val port = freePort()
        HttpServer(port, null, { false }, echo, {}).also { it.start(); servers += it }
        Socket("127.0.0.1", port).use { s ->
            s.soTimeout = 3000
            s.getOutputStream().write("GET / HTTP/1.1\r\nHost: x\r\n\r\n".toByteArray())
            assertEquals(-1, s.getInputStream().read())
        }
    }

    @Test fun keepAliveAndWebSocket() {
        val port = freePort()
        HttpServer(port, null, { true }, echo, {}).also { it.start(); servers += it }
        Socket("127.0.0.1", port).use { s ->
            s.soTimeout = 5000
            val out = s.getOutputStream()
            val inp = DataInputStream(s.getInputStream())
            // Two requests on one connection, then upgrade.
            out.write("POST /a HTTP/1.1\r\nHost: x\r\nContent-Length: 3\r\n\r\nabc".toByteArray())
            val first = readHttp(inp); assertTrue(first, first.endsWith("""{"path":"/a","q":"null","body":3}"""))
            out.write("GET /b HTTP/1.1\r\nHost: x\r\n\r\n".toByteArray())
            assertTrue(readHttp(inp).contains("\"/b\""))
            out.write("GET /ws HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n".toByteArray())
            val head = readHeaders(inp)
            assertTrue(head.startsWith("HTTP/1.1 101"))
            assertTrue(head, head.contains("Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo="))
            // Masked client text frame "hi".
            val mask = byteArrayOf(1, 2, 3, 4)
            val payload = "hi".toByteArray().mapIndexed { i, b -> (b.toInt() xor mask[i % 4].toInt()).toByte() }.toByteArray()
            out.write(byteArrayOf(0x81.toByte(), (0x80 or 2).toByte()) + mask + payload)
            assertEquals(0x81, inp.readUnsignedByte())
            val len = inp.readUnsignedByte()
            assertEquals("echo:hi", String(ByteArray(len).also { inp.readFully(it) }))
            assertEquals(0x82, inp.readUnsignedByte())
            assertEquals(127, inp.readUnsignedByte())
            assertEquals(70_001L, inp.readLong())
            val bin = ByteArray(70_001).also { inp.readFully(it) }
            assertEquals(1, bin[0].toInt())
            assertEquals(5.toByte(), bin[6])
        }
    }

    private fun readHeaders(inp: DataInputStream): String {
        val sb = StringBuilder()
        while (!sb.endsWith("\r\n\r\n")) sb.append(inp.readUnsignedByte().toChar())
        return sb.toString()
    }

    private fun readHttp(inp: DataInputStream): String {
        val h = readHeaders(inp)
        val len = Regex("Content-Length: (\\d+)").find(h)!!.groupValues[1].toInt()
        return h + String(ByteArray(len).also { inp.readFully(it) }, Charsets.UTF_8)
    }
}
