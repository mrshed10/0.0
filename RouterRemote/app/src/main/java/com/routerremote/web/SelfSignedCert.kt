package com.routerremote.web

import java.io.ByteArrayOutputStream
import java.io.File
import java.math.BigInteger
import java.net.InetAddress
import java.security.KeyFactory
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.SecureRandom
import java.security.Signature
import java.security.cert.CertificateFactory
import java.security.cert.X509Certificate
import java.security.spec.PKCS8EncodedKeySpec
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import javax.net.ssl.KeyManagerFactory
import javax.net.ssl.SSLContext

/**
 * Minimal X.509 v3 self-signed certificate generator (RSA-2048 / SHA-256), no BouncyCastle.
 * HTTPS is what makes the page a "secure context", which browsers require for WebCodecs.
 * Validity is kept under 825 days so iOS accepts the certificate exception.
 */
object SelfSignedCert {
    private const val VALID_DAYS = 800L

    fun generate(cn: String, dnsNames: List<String>, ips: List<InetAddress>, keyPair: KeyPair = newKeyPair()): X509Certificate {
        val now = System.currentTimeMillis()
        val notBefore = Date(now - 86_400_000L)
        val notAfter = Date(now + VALID_DAYS * 86_400_000L)
        val sigAlg = seq(oid("1.2.840.113549.1.1.11"), byteArrayOf(0x05, 0x00))
        val name = seq(set(seq(oid("2.5.4.3"), tlv(0x0c, cn.toByteArray()))))
        val san = ByteArrayOutputStream().apply {
            dnsNames.forEach { write(tlv(0x82, it.toByteArray())) }
            ips.forEach { write(tlv(0x87, it.address)) }
        }.toByteArray()
        val extensions = seq(
            seq(oid("2.5.29.19"), tlv(0x04, seq())), // basicConstraints: CA=false
            seq(oid("2.5.29.15"), tlv(0x01, byteArrayOf(0xff.toByte())), tlv(0x04, tlv(0x03, byteArrayOf(0x05, 0xa0.toByte())))), // keyUsage critical: digitalSignature, keyEncipherment
            seq(oid("2.5.29.37"), tlv(0x04, seq(oid("1.3.6.1.5.5.7.3.1")))), // extKeyUsage: serverAuth
            seq(oid("2.5.29.17"), tlv(0x04, tlv(0x30, san))), // subjectAltName
        )
        val serial = BigInteger(64, SecureRandom()).abs().add(BigInteger.ONE)
        val tbs = seq(
            tlv(0xa0, tlv(0x02, byteArrayOf(2))),
            tlv(0x02, serial.toByteArray()),
            sigAlg,
            name,
            seq(time(notBefore), time(notAfter)),
            name,
            keyPair.public.encoded,
            tlv(0xa3, extensions),
        )
        val sig = Signature.getInstance("SHA256withRSA").run {
            initSign(keyPair.private); update(tbs); sign()
        }
        val der = seq(tbs, sigAlg, tlv(0x03, byteArrayOf(0) + sig))
        return CertificateFactory.getInstance("X.509").generateCertificate(der.inputStream()) as X509Certificate
    }

    fun newKeyPair(): KeyPair = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.genKeyPair()

    /** Loads (or creates) the server identity in [dir] and builds an SSLContext from it. */
    fun sslContext(dir: File, ips: List<InetAddress>): SSLContext {
        dir.mkdirs()
        val keyFile = File(dir, "tls.key")
        val certFile = File(dir, "tls.crt")
        var cert: X509Certificate? = null
        var key: PrivateKey? = null
        if (keyFile.exists() && certFile.exists()) {
            try {
                cert = CertificateFactory.getInstance("X.509").generateCertificate(certFile.inputStream()) as X509Certificate
                key = KeyFactory.getInstance("RSA").generatePrivate(PKCS8EncodedKeySpec(keyFile.readBytes()))
                if (cert.notAfter.time - System.currentTimeMillis() < 30L * 86_400_000L) { cert = null; key = null }
            } catch (_: Throwable) { cert = null; key = null }
        }
        if (cert == null || key == null) {
            val kp = newKeyPair()
            cert = generate("Router Remote", listOf("localhost", "router.local"), ips, kp)
            key = kp.private
            keyFile.writeBytes(key.encoded)
            certFile.writeBytes(cert.encoded)
        }
        val ks = KeyStore.getInstance("PKCS12").apply { load(null, null) }
        val pw = "router-remote".toCharArray()
        ks.setKeyEntry("server", key, pw, arrayOf(cert))
        val kmf = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm()).apply { init(ks, pw) }
        return SSLContext.getInstance("TLS").apply { init(kmf.keyManagers, null, SecureRandom()) }
    }

    fun fingerprint(dir: File): String? = try {
        val der = File(dir, "tls.crt").readBytes()
        java.security.MessageDigest.getInstance("SHA-256").digest(der).joinToString(":") { "%02X".format(it) }
    } catch (_: Throwable) { null }

    // ---- DER helpers ----
    fun tlv(tag: Int, content: ByteArray): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(tag)
        val n = content.size
        when {
            n < 0x80 -> out.write(n)
            n < 0x100 -> { out.write(0x81); out.write(n) }
            n < 0x10000 -> { out.write(0x82); out.write(n shr 8); out.write(n and 0xff) }
            else -> { out.write(0x83); out.write(n shr 16); out.write((n shr 8) and 0xff); out.write(n and 0xff) }
        }
        out.write(content)
        return out.toByteArray()
    }

    private fun seq(vararg parts: ByteArray) = tlv(0x30, concat(parts))
    private fun set(vararg parts: ByteArray) = tlv(0x31, concat(parts))
    private fun concat(parts: Array<out ByteArray>) = ByteArrayOutputStream().apply { parts.forEach { write(it) } }.toByteArray()

    fun oid(dotted: String): ByteArray {
        val p = dotted.split('.').map { it.toLong() }
        val out = ByteArrayOutputStream()
        out.write((p[0] * 40 + p[1]).toInt())
        for (v in p.drop(2)) {
            val stack = ArrayList<Int>()
            var x = v
            stack.add((x and 0x7f).toInt()); x = x shr 7
            while (x > 0) { stack.add(((x and 0x7f) or 0x80).toInt()); x = x shr 7 }
            for (b in stack.reversed()) out.write(b)
        }
        return tlv(0x06, out.toByteArray())
    }

    private fun time(d: Date): ByteArray {
        val utc = TimeZone.getTimeZone("UTC")
        val year = java.util.Calendar.getInstance(utc).apply { time = d }.get(java.util.Calendar.YEAR)
        return if (year < 2050) {
            tlv(0x17, SimpleDateFormat("yyMMddHHmmss'Z'", Locale.US).apply { timeZone = utc }.format(d).toByteArray())
        } else {
            tlv(0x18, SimpleDateFormat("yyyyMMddHHmmss'Z'", Locale.US).apply { timeZone = utc }.format(d).toByteArray())
        }
    }
}
