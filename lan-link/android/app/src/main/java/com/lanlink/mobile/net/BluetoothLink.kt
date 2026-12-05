package com.lanlink.mobile.net

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Base64
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.TimeoutCancellationException
import org.json.JSONObject
import java.io.IOException
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicLong

class RawResponse(val status: Int, val body: ByteArray)

/**
 * قناة بلوتوث Classic (SPP) واحدة لكل كمبيوتر. تحمل طلبات الـ API داخل إطارات JSON سطرية
 * (انظر bt_bridge.py)، وتدعم عدة طلبات متزامنة (مثل الاستطلاع الطويل + النبضة) عبر أرقام الإطارات.
 */
class BluetoothLink private constructor(private val context: Context, val address: String) {

    companion object {
        val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
        const val MAX_FILE_BYTES = 20L * 1024 * 1024
        private val links = ConcurrentHashMap<String, BluetoothLink>()

        fun get(context: Context, address: String): BluetoothLink =
            links.getOrPut(address) { BluetoothLink(context.applicationContext, address) }

        fun closeAll() = links.values.forEach { it.close() }

        fun hasPermission(context: Context): Boolean =
            Build.VERSION.SDK_INT < 31 ||
                ContextCompat.checkSelfPermission(context, Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

        fun adapter(context: Context): BluetoothAdapter? =
            context.getSystemService(BluetoothManager::class.java)?.adapter

        /** الأجهزة المقترنة في إعدادات بلوتوث الهاتف (يجب اقتران الكمبيوتر أولاً من النظام). */
        @SuppressLint("MissingPermission")
        fun bondedDevices(context: Context): List<Pair<String, String>> {
            if (!hasPermission(context)) return emptyList()
            val a = adapter(context) ?: return emptyList()
            return runCatching {
                a.bondedDevices.map { (it.name ?: it.address) to it.address }
                    .sortedBy { (name, _) -> if (name.contains("PC", true) || name.contains("DESKTOP", true) || name.contains("LAPTOP", true)) 0 else 1 }
            }.getOrDefault(emptyList())
        }
    }

    private val connectLock = Mutex()
    private val writeLock = Any()
    @Volatile private var socket: BluetoothSocket? = null
    @Volatile private var out: OutputStream? = null
    private val pending = ConcurrentHashMap<Long, CompletableDeferred<RawResponse>>()
    private val ids = AtomicLong(1)

    val isConnected: Boolean get() = socket?.isConnected == true

    @SuppressLint("MissingPermission")
    private suspend fun ensureConnected() {
        if (isConnected) return
        connectLock.withLock {
            if (isConnected) return
            if (!hasPermission(context)) throw LinkException(LinkError.BluetoothPermission)
            val adapter = adapter(context) ?: throw LinkException(LinkError.BluetoothFailed)
            if (!adapter.isEnabled) throw LinkException(LinkError.BluetoothOff)
            val device = adapter.getRemoteDevice(address)
            val s = withContext(Dispatchers.IO) { connectSocket(device) }
            socket = s
            out = s.outputStream
            val input = s.inputStream
            Thread({ readLoop(s, input) }, "bt-reader").apply { isDaemon = true }.start()
        }
    }

    /** ثلاث محاولات: SPP الآمن، SPP غير الآمن، ثم القناة 1 مباشرة (لخوادم لينكس بدون سجل SDP). */
    @SuppressLint("MissingPermission")
    private fun connectSocket(device: BluetoothDevice): BluetoothSocket {
        val factories: List<() -> BluetoothSocket> = listOf(
            { device.createRfcommSocketToServiceRecord(SPP_UUID) },
            { device.createInsecureRfcommSocketToServiceRecord(SPP_UUID) },
            {
                device.javaClass.getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
                    .invoke(device, 1) as BluetoothSocket
            },
        )
        var last: Exception? = null
        for (make in factories) {
            val s = try { make() } catch (e: Exception) { last = e; continue }
            try {
                s.connect()
                return s
            } catch (e: Exception) {
                last = e
                runCatching { s.close() }
            }
        }
        throw LinkException(LinkError.BluetoothFailed).also { it.initCause(last) }
    }

    private fun readLoop(s: BluetoothSocket, input: java.io.InputStream) {
        try {
            val reader = input.bufferedReader(Charsets.UTF_8)
            while (true) {
                val line = reader.readLine() ?: break
                val json = runCatching { JSONObject(line) }.getOrNull() ?: continue
                if (!json.has("i")) continue
                val id = json.optLong("i")
                val body = Base64.decode(json.optString("b"), Base64.DEFAULT)
                pending.remove(id)?.complete(RawResponse(json.optInt("s", 502), body))
            }
        } catch (_: IOException) {
        } finally {
            if (socket === s) close()
        }
    }

    suspend fun call(
        method: String,
        path: String,
        headers: Map<String, String>,
        body: ByteArray?,
        timeoutMs: Long,
    ): RawResponse {
        ensureConnected()
        val id = ids.getAndIncrement()
        val deferred = CompletableDeferred<RawResponse>()
        pending[id] = deferred
        val frame = JSONObject()
            .put("i", id).put("m", method).put("p", path)
            .put("h", JSONObject(headers as Map<*, *>))
            .put("b", if (body == null || body.isEmpty()) "" else Base64.encodeToString(body, Base64.NO_WRAP))
        val bytes = (frame.toString() + "\n").toByteArray(Charsets.UTF_8)
        try {
            withContext(Dispatchers.IO) {
                synchronized(writeLock) {
                    val o = out ?: throw LinkException(LinkError.BluetoothFailed)
                    o.write(bytes)
                    o.flush()
                }
            }
            return withTimeout(timeoutMs) { deferred.await() }
        } catch (e: TimeoutCancellationException) {
            throw LinkException(LinkError.Timeout)
        } catch (e: IOException) {
            close()
            throw if (e is LinkException) e else LinkException(LinkError.Interrupted)
        } finally {
            pending.remove(id)
        }
    }

    fun close() {
        val s = socket
        socket = null
        out = null
        runCatching { s?.close() }
        pending.values.forEach { it.completeExceptionally(LinkException(LinkError.Interrupted)) }
        pending.clear()
    }
}
