package com.lanlink.mobile.net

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

data class HostInfo(val ip: String, val port: Int, val name: String, val version: String)
data class PairResult(val token: String, val serverName: String)
data class InboxMessage(val id: Long, val ts: Double, val text: String)
data class InboxBatch(val messages: List<InboxMessage>, val latestId: Long)
data class UploadResult(val savedAs: String, val size: Long)

/**
 * عميل HTTP/REST لبرنامج الكمبيوتر (انظر PROTOCOL.md).
 * كل الدوال suspend وتعمل على Dispatchers.IO، وترمي LinkException بخطأ مفهوم عند الفشل.
 */
class LanLinkClient(val host: String, val port: Int, private val token: String? = null) {

    private val base = "http://$host:$port"

    @Volatile var lastLatencyMs: Long? = null

    suspend fun info(timeoutMs: Int = 3000): HostInfo {
        val json = request("GET", "/api/info", connectTimeout = timeoutMs, readTimeout = timeoutMs, auth = false)
        if (json.optString("app") != "lanlink") throw LinkException(LinkError.NotLanLink)
        return HostInfo(host, port, json.optString("name", host), json.optString("version"))
    }

    suspend fun pair(code: String, deviceName: String): PairResult {
        val body = JSONObject().put("code", code).put("deviceName", deviceName)
        val json = request("POST", "/api/pair", body = body, auth = false)
        return PairResult(json.getString("token"), json.optString("serverName", host))
    }

    /** نبضة: تُرجع زمن الذهاب والعودة بالمللي ثانية. */
    suspend fun ping(): Long {
        val start = System.nanoTime()
        request("GET", "/api/ping", connectTimeout = 3000, readTimeout = 3000)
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
        val json = request(
            "GET", "/api/inbox?since=$since&wait=$waitSec",
            readTimeout = (waitSec + 10) * 1000,
        )
        val arr = json.optJSONArray("messages")
        val list = buildList {
            if (arr != null) for (i in 0 until arr.length()) {
                val m = arr.getJSONObject(i)
                add(InboxMessage(m.getLong("id"), m.optDouble("ts"), m.optString("text")))
            }
        }
        return InboxBatch(list, json.optLong("latestId", since))
    }

    /** رفع ملف بالبث المباشر (بدون تحميله كاملاً في الذاكرة) مع تقدّم وتحقق SHA-256. */
    suspend fun uploadFile(
        name: String,
        size: Long,
        sha256: String?,
        openStream: () -> InputStream,
        onProgress: (Long) -> Unit,
    ): UploadResult = withContext(Dispatchers.IO) {
        val conn = openConnection("PUT", "/api/files", connectTimeout = 4000, readTimeout = 30_000, auth = true)
        try {
            conn.doOutput = true
            conn.setFixedLengthStreamingMode(size)
            conn.setRequestProperty("Content-Type", "application/octet-stream")
            conn.setRequestProperty("X-File-Name", URLEncoder.encode(name, "UTF-8").replace("+", "%20"))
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
            throw LinkException(LinkError.from(e))
        } finally {
            conn.disconnect()
        }
    }

    // ------------------------------------------------------------ internals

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
        conn.setRequestProperty("Accept", "application/json")
        if (auth) token?.let { conn.setRequestProperty("Authorization", "Bearer $it") }
        lastLatencyMs?.let { conn.setRequestProperty("X-Client-Latency-Ms", it.toString()) }
        return conn
    }

    private suspend fun request(
        method: String,
        path: String,
        body: JSONObject? = null,
        connectTimeout: Int = 4000,
        readTimeout: Int = 8000,
        auth: Boolean = true,
    ): JSONObject = withContext(Dispatchers.IO) {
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
            throw LinkException(LinkError.from(e))
        } finally {
            conn.disconnect()
        }
    }

    private fun readResponse(conn: HttpURLConnection): JSONObject {
        val status = conn.responseCode
        val stream = if (status in 200..299) conn.inputStream else conn.errorStream
        val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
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
