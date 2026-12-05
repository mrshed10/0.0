package com.lanlink.mobile.net

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import kotlin.coroutines.coroutineContext

data class HostInfo(
    val ip: String,
    val port: Int,
    val name: String,
    val version: String,
    val serverId: String? = null,
    val addresses: List<String> = emptyList(),
)
data class PairResult(val token: String, val serverName: String)
data class InboxMessage(val id: Long, val ts: Double, val text: String)
data class InboxBatch(val messages: List<InboxMessage>, val latestId: Long)
data class UploadResult(val savedAs: String, val size: Long)

/**
 * عميل الـ API (انظر PROTOCOL.md) فوق أي طريق: Wi-Fi/USB عبر HTTP، أو البلوتوث عبر إطارات.
 * كل الدوال suspend وترمي LinkException بخطأ مفهوم عند الفشل.
 */
class LanLinkClient(
    val route: Route,
    private val token: String? = null,
    private val context: Context? = null,
) {
    constructor(host: String, port: Int, token: String? = null) : this(Route.Lan(host, port), token)

    private val base: String? = when (route) {
        is Route.Lan -> "http://${route.host}:${route.port}"
        is Route.Usb -> "http://127.0.0.1:${route.port}"
        is Route.Bluetooth -> null
    }

    @Volatile var lastLatencyMs: Long? = null

    suspend fun info(timeoutMs: Int = 3000): HostInfo {
        val json = request("GET", "/api/info", connectTimeout = timeoutMs, readTimeout = timeoutMs, auth = false)
        if (json.optString("app") != "lanlink") throw LinkException(LinkError.NotLanLink)
        val addrs = json.optJSONArray("addresses")
        val ip = when (route) { is Route.Lan -> route.host; is Route.Usb -> "127.0.0.1"; is Route.Bluetooth -> route.address }
        return HostInfo(
            ip, json.optInt("port", NetUtils.DEFAULT_PORT), json.optString("name", ip), json.optString("version"),
            json.optString("id").ifBlank { null },
            buildList { if (addrs != null) for (i in 0 until addrs.length()) add(addrs.getString(i)) },
        )
    }

    suspend fun pair(code: String, deviceName: String): PairResult {
        val body = JSONObject().put("code", code).put("deviceName", deviceName)
        val json = request("POST", "/api/pair", body = body, auth = false)
        return PairResult(json.getString("token"), json.optString("serverName"))
    }

    /** نبضة: تُرجع زمن الذهاب والعودة بالمللي ثانية. */
    suspend fun ping(timeoutMs: Int = 3000): Long {
        val start = System.nanoTime()
        request("GET", "/api/ping", connectTimeout = timeoutMs, readTimeout = timeoutMs)
        val rtt = (System.nanoTime() - start) / 1_000_000
        lastLatencyMs = rtt
        return rtt
    }

    suspend fun sendText(text: String, clientId: String) {
        request("POST", "/api/messages", body = JSONObject().put("text", text).put("clientId", clientId))
    }

    suspend fun command(command: String, args: Map<String, String> = emptyMap()): JSONObject {
        val body = JSONObject().put("command", command).put("args", JSONObject(args as Map<*, *>))
        return request("POST", "/api/commands", body = body).optJSONObject("result") ?: JSONObject()
    }

    suspend fun inbox(since: Long, waitSec: Int): InboxBatch {
        val json = request("GET", "/api/inbox?since=$since&wait=$waitSec", readTimeout = (waitSec + 10) * 1000)
        val arr = json.optJSONArray("messages")
        val list = buildList {
            if (arr != null) for (i in 0 until arr.length()) {
                val m = arr.getJSONObject(i)
                add(InboxMessage(m.getLong("id"), m.optDouble("ts"), m.optString("text")))
            }
        }
        return InboxBatch(list, json.optLong("latestId", since))
    }

    /** رفع ملف: بث مباشر عبر HTTP، أو دفعة واحدة عبر البلوتوث (حد 20MB). مع تحقق SHA-256. */
    suspend fun uploadFile(
        name: String,
        size: Long,
        sha256: String?,
        openStream: () -> InputStream,
        onProgress: (Long) -> Unit,
    ): UploadResult {
        val encodedName = URLEncoder.encode(name, "UTF-8").replace("+", "%20")
        if (route is Route.Bluetooth) {
            if (size > BluetoothLink.MAX_FILE_BYTES) {
                throw LinkException(LinkError.Server("BT_FILE_TOO_LARGE", "الملف أكبر من 20MB؛ استخدم Wi-Fi أو USB للملفات الكبيرة"))
            }
            val bytes = withContext(Dispatchers.IO) { openStream().use { it.readBytes() } }
            val headers = mutableMapOf("X-File-Name" to encodedName, "Content-Type" to "application/octet-stream")
            sha256?.let { headers["X-Content-SHA256"] = it }
            val json = viaBluetooth("PUT", "/api/files", headers, bytes, timeoutMs = 10 * 60_000L)
            onProgress(size)
            return UploadResult(json.optString("savedAs", name), json.optLong("size", size))
        }
        return withContext(Dispatchers.IO) {
            val conn = openConnection("PUT", "/api/files", connectTimeout = 4000, readTimeout = 30_000, auth = true)
            try {
                conn.doOutput = true
                conn.setFixedLengthStreamingMode(size)
                conn.setRequestProperty("Content-Type", "application/octet-stream")
                conn.setRequestProperty("X-File-Name", encodedName)
                sha256?.let { conn.setRequestProperty("X-Content-SHA256", it) }
                openStream().use { input ->
                    conn.outputStream.use { out ->
                        val buf = ByteArray(64 * 1024)
                        var sent = 0L
                        var lastReport = 0L
                        while (true) {
                            coroutineContext.ensureActive()
                            val n = input.read(buf)
                            if (n < 0) break
                            out.write(buf, 0, n)
                            sent += n
                            if (sent - lastReport > 128 * 1024 || sent == size) {
                                onProgress(sent); lastReport = sent
                            }
                        }
                    }
                }
                val json = readResponse(conn)
                UploadResult(json.optString("savedAs", name), json.optLong("size", size))
            } catch (e: Exception) {
                throw LinkException(LinkError.from(e).forRoute(route))
            } finally {
                conn.disconnect()
            }
        }
    }

    // ------------------------------------------------------------ internals

    private fun headers(auth: Boolean): MutableMap<String, String> {
        val h = mutableMapOf("Accept" to "application/json")
        if (auth) token?.let { h["Authorization"] = "Bearer $it" }
        lastLatencyMs?.let { h["X-Client-Latency-Ms"] = it.toString() }
        return h
    }

    private fun openConnection(method: String, path: String, connectTimeout: Int, readTimeout: Int, auth: Boolean): HttpURLConnection {
        val conn = try {
            URL(base + path).openConnection() as HttpURLConnection
        } catch (e: Exception) {
            throw LinkException(LinkError.BadAddress)
        }
        conn.requestMethod = method
        conn.connectTimeout = connectTimeout
        conn.readTimeout = readTimeout
        conn.useCaches = false
        headers(auth).forEach { (k, v) -> conn.setRequestProperty(k, v) }
        return conn
    }

    private suspend fun viaBluetooth(
        method: String, path: String, headers: Map<String, String>, body: ByteArray?, timeoutMs: Long,
    ): JSONObject {
        val r = route as Route.Bluetooth
        val ctx = context ?: throw LinkException(LinkError.BluetoothFailed)
        val resp = BluetoothLink.get(ctx, r.address).call(method, path, headers, body, timeoutMs)
        return parse(resp.status, String(resp.body, Charsets.UTF_8))
    }

    private suspend fun request(
        method: String,
        path: String,
        body: JSONObject? = null,
        connectTimeout: Int = 4000,
        readTimeout: Int = 8000,
        auth: Boolean = true,
    ): JSONObject {
        if (route is Route.Bluetooth) {
            val h = headers(auth)
            val bytes = body?.toString()?.toByteArray(Charsets.UTF_8)
            if (bytes != null) h["Content-Type"] = "application/json; charset=utf-8"
            return viaBluetooth(method, path, h, bytes, (connectTimeout + readTimeout).toLong() + 4000)
        }
        return withContext(Dispatchers.IO) {
            val conn = openConnection(method, path, connectTimeout, readTimeout, auth)
            try {
                if (body != null) {
                    val bytes = body.toString().toByteArray(Charsets.UTF_8)
                    conn.doOutput = true
                    conn.setFixedLengthStreamingMode(bytes.size)
                    conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                    conn.outputStream.use { it.write(bytes) }
                }
                readResponse(conn)
            } catch (e: Exception) {
                throw LinkException(LinkError.from(e).forRoute(route))
            } finally {
                conn.disconnect()
            }
        }
    }

    private fun readResponse(conn: HttpURLConnection): JSONObject {
        val status = conn.responseCode
        val stream = if (status in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
        return parse(status, text)
    }

    private fun parse(status: Int, text: String): JSONObject {
        val json = try {
            JSONObject(text)
        } catch (e: JSONException) {
            throw LinkException(LinkError.NotLanLink)
        }
        if (status !in 200..299 || !json.optBoolean("ok", false)) {
            val err = json.optJSONObject("error")
            throw LinkException(LinkError.fromHttp(status, err?.optString("code"), err?.optString("message")))
        }
        return json
    }
}
