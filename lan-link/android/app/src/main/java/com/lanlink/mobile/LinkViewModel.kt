package com.lanlink.mobile

import android.app.Application
import android.content.Context
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.lanlink.mobile.net.Discovery
import com.lanlink.mobile.net.HostInfo
import com.lanlink.mobile.net.LanLinkClient
import com.lanlink.mobile.net.LinkError
import com.lanlink.mobile.net.LinkException
import com.lanlink.mobile.net.NetUtils
import com.lanlink.mobile.net.NetworkInfo
import com.lanlink.mobile.net.NetworkMonitor
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.selects.onTimeout
import kotlinx.coroutines.selects.select
import kotlinx.coroutines.withContext
import java.io.File
import java.security.MessageDigest
import java.util.UUID

/** حالة الاتصال بالكمبيوتر كما تظهر في شريط الحالة. */
sealed interface LinkState {
    data object NotPaired : LinkState
    data object Connecting : LinkState
    data class Connected(val latencyMs: Long) : LinkState
    data class Retrying(val attempt: Int, val nextRetryAt: Long, val error: LinkError) : LinkState
    data class NeedsAction(val error: LinkError) : LinkState
}

enum class ItemStatus { PENDING, SENDING, SENT, FAILED }

sealed interface OutKind {
    data class Text(val text: String) : OutKind
    data class Command(val command: String, val args: Map<String, String>, val label: String) : OutKind
    data class FileUpload(val uri: Uri, val name: String, val size: Long) : OutKind
}

/** عنصر في المحادثة: إما صادر من الهاتف (kind != null) أو وارد من الكمبيوتر. */
data class ChatItem(
    val id: String,
    val time: Long,
    val fromPc: Boolean,
    val text: String,
    val kind: OutKind? = null,
    val status: ItemStatus = ItemStatus.SENT,
    val progress: Float? = null,
    val note: String? = null,
    val attempts: Int = 0,
)

data class Saved(val host: String, val port: Int, val token: String, val serverName: String)

data class DiscoveryState(
    val running: Boolean = false,
    val progress: Float = 0f,
    val results: List<HostInfo> = emptyList(),
    val message: String? = null,
)

private const val MAX_AUTO_RETRIES = 6

class LinkViewModel(app: Application) : AndroidViewModel(app) {

    private val prefs = app.getSharedPreferences("lanlink", Context.MODE_PRIVATE)

    private val _saved = MutableStateFlow(loadSaved())
    val saved: StateFlow<Saved?> = _saved.asStateFlow()

    private val _state = MutableStateFlow<LinkState>(if (_saved.value == null) LinkState.NotPaired else LinkState.Connecting)
    val state: StateFlow<LinkState> = _state.asStateFlow()

    private val _items = MutableStateFlow<List<ChatItem>>(emptyList())
    val items: StateFlow<List<ChatItem>> = _items.asStateFlow()

    private val _discovery = MutableStateFlow(DiscoveryState())
    val discovery: StateFlow<DiscoveryState> = _discovery.asStateFlow()

    private val _pairing = MutableStateFlow<String?>(null) // رسالة خطأ الاقتران
    val pairingError: StateFlow<String?> = _pairing.asStateFlow()
    private val _pairingBusy = MutableStateFlow(false)
    val pairingBusy: StateFlow<Boolean> = _pairingBusy.asStateFlow()

    /** إشارة "حاول الآن" (عودة الشبكة أو ضغط المستخدم) توقظ حلقة النبض فوراً. */
    private val kick = Channel<Unit>(Channel.CONFLATED)
    private val queueKick = Channel<Unit>(Channel.CONFLATED)

    private val monitor = NetworkMonitor(app) { info ->
        if (info.available) kick.trySend(Unit)
    }
    val network: StateFlow<NetworkInfo> = monitor.state

    private var sessionJobs: List<Job> = emptyList()
    private var discoveryJob: Job? = null
    private var client: LanLinkClient? = null

    init {
        monitor.start()
        _saved.value?.let { startSession(it) }
    }

    override fun onCleared() {
        monitor.stop()
        super.onCleared()
    }

    // ------------------------------------------------------------------ pairing

    fun discover(portText: String) {
        val port = portText.toIntOrNull()?.takeIf { NetUtils.isValidPort(it) } ?: NetUtils.DEFAULT_PORT
        discoveryJob?.cancel()
        val net = network.value
        val warn = net.warningFor(null)
        if (!net.available || net.isCellularOnly) {
            _discovery.value = DiscoveryState(message = warn)
            return
        }
        _discovery.value = DiscoveryState(running = true)
        discoveryJob = viewModelScope.launch {
            val found = Discovery.discover(
                net, port,
                onFound = { h -> _discovery.update { it.copy(results = (it.results + h).distinctBy { r -> r.ip to r.port }) } },
                onProgress = { p -> _discovery.update { it.copy(progress = p) } },
            )
            _discovery.update {
                it.copy(
                    running = false, progress = 1f,
                    message = if (found.isEmpty())
                        "لم يُعثر على برنامج الكمبيوتر. تأكد أنه يعمل وعلى نفس شبكة Wi-Fi، أو أدخل العنوان يدوياً." else null,
                )
            }
        }
    }

    fun pair(hostText: String, portText: String, code: String) {
        val host = hostText.trim()
        val port = portText.trim().toIntOrNull()
        if (NetUtils.parseIpv4(host) == null) { _pairing.value = LinkError.BadAddress.fullText; return }
        if (!NetUtils.isValidPort(port)) { _pairing.value = "رقم المنفذ يجب أن يكون بين 1 و 65535"; return }
        if (code.trim().length != 6) { _pairing.value = "رمز الاقتران مكوّن من 6 أرقام"; return }
        _pairing.value = null
        _pairingBusy.value = true
        viewModelScope.launch {
            try {
                val c = LanLinkClient(host, port!!)
                c.info()
                val result = c.pair(code.trim(), deviceName())
                val authed = LanLinkClient(host, port, result.token)
                // تجاهل الرسائل القديمة التي أُرسلت قبل اقتران هذا الهاتف
                val latest = runCatching { authed.inbox(0, 0).latestId }.getOrDefault(0L)
                prefs.edit().putLong("inbox_since", latest).apply()
                val s = Saved(host, port, result.token, result.serverName)
                saveSaved(s)
                startSession(s)
            } catch (e: Exception) {
                val err = LinkError.from(e)
                val net = network.value.warningFor(host)
                _pairing.value = err.fullText + (net?.let { "\n⚠ $it" } ?: "")
            } finally {
                _pairingBusy.value = false
            }
        }
    }

    fun unpair() {
        stopSession()
        prefs.edit().remove("host").remove("port").remove("token").remove("server_name").remove("inbox_since").apply()
        _saved.value = null
        _items.value = emptyList()
        _state.value = LinkState.NotPaired
    }

    fun retryNow() {
        if (_state.value is LinkState.NeedsAction) _state.value = LinkState.Connecting
        kick.trySend(Unit)
    }

    // ------------------------------------------------------------------ session

    private fun startSession(s: Saved) {
        stopSession()
        val c = LanLinkClient(s.host, s.port, s.token)
        client = c
        _state.value = LinkState.Connecting
        sessionJobs = listOf(
            viewModelScope.launch { heartbeatLoop(c) },
            viewModelScope.launch { inboxLoop(c) },
            viewModelScope.launch { queueLoop(c) },
        )
    }

    private fun stopSession() {
        sessionJobs.forEach { it.cancel() }
        sessionJobs = emptyList()
        client = null
    }

    /** نبضة كل ثانيتين؛ عند الفشل: إعادة محاولة بتأخير متزايد 1، 2، 4، 8، 10 ث. */
    @OptIn(ExperimentalCoroutinesApi::class)
    private suspend fun heartbeatLoop(c: LanLinkClient) {
        var failures = 0
        while (viewModelScope.isActive) {
            if (_state.value is LinkState.NeedsAction) {
                kick.receive()
                continue
            }
            val wait = try {
                val rtt = c.ping()
                val wasConnected = _state.value is LinkState.Connected
                _state.value = LinkState.Connected(rtt)
                failures = 0
                if (!wasConnected) queueKick.trySend(Unit)
                2000L
            } catch (e: Exception) {
                val err = LinkError.from(e)
                if (!err.retryable) {
                    _state.value = LinkState.NeedsAction(err)
                    continue
                }
                failures++
                val delayMs = NetUtils.backoffMillis(failures)
                val shown = if (!network.value.available) LinkError.NoNetwork else err
                _state.value = LinkState.Retrying(failures, System.currentTimeMillis() + delayMs, shown)
                delayMs
            }
            // ننتظر المدة أو إشارة "حاول الآن" أيهما أسبق
            select<Unit> {
                kick.onReceive { }
                onTimeout(wait) { }
            }
        }
    }

    /** استقبال رسائل الكمبيوتر بالاستطلاع الطويل (long-poll) أثناء الاتصال. */
    private suspend fun inboxLoop(c: LanLinkClient) {
        while (viewModelScope.isActive) {
            state.first { it is LinkState.Connected }
            val since = prefs.getLong("inbox_since", 0L)
            try {
                val batch = c.inbox(since, waitSec = 20)
                if (batch.messages.isNotEmpty()) {
                    _items.update { list ->
                        list + batch.messages.map {
                            ChatItem("pc-${it.id}", (it.ts * 1000).toLong(), fromPc = true, text = it.text)
                        }
                    }
                }
                prefs.edit().putLong("inbox_since", maxOf(since, batch.messages.maxOfOrNull { it.id } ?: since)).apply()
            } catch (e: Exception) {
                delay(1500) // حلقة النبض هي من تحدد الحالة وتعيد المحاولة
            }
        }
    }

    /** يرسل العناصر المعلّقة بالترتيب كلما كان الاتصال قائماً. */
    private suspend fun queueLoop(c: LanLinkClient) {
        while (viewModelScope.isActive) {
            queueKick.receive()
            while (_state.value is LinkState.Connected) {
                val next = _items.value.firstOrNull { it.status == ItemStatus.PENDING } ?: break
                sendItem(c, next)
            }
        }
    }

    private suspend fun sendItem(c: LanLinkClient, item: ChatItem) {
        setItem(item.id) { it.copy(status = ItemStatus.SENDING, note = null, progress = null) }
        try {
            when (val k = item.kind) {
                is OutKind.Text -> c.sendText(k.text, item.id)
                is OutKind.Command -> {
                    val result = c.command(k.command, k.args)
                    if (result.length() > 0 && k.command == "system_info") {
                        val text = buildString {
                            append("معلومات الكمبيوتر:\n")
                            append("الاسم: ${result.optString("hostname")}\n")
                            append("النظام: ${result.optString("os")}\n")
                            append("المساحة الحرة: ${result.optString("diskFreeGb")} GB\n")
                            append("مدة التشغيل: ${result.optLong("uptimeSec") / 60} دقيقة")
                        }
                        _items.update { it + ChatItem("res-${item.id}", System.currentTimeMillis(), true, text) }
                    }
                }
                is OutKind.FileUpload -> uploadFile(c, item, k)
                null -> Unit
            }
            setItem(item.id) { it.copy(status = ItemStatus.SENT, progress = null) }
        } catch (e: Exception) {
            val err = LinkError.from(e)
            val attempts = item.attempts + 1
            if (err.retryable && attempts < MAX_AUTO_RETRIES) {
                setItem(item.id) {
                    it.copy(status = ItemStatus.PENDING, progress = null, attempts = attempts,
                        note = "${err.title} — سيُعاد الإرسال تلقائياً (محاولة $attempts)")
                }
                kick.trySend(Unit) // تحقق من الاتصال فوراً
                delay(NetUtils.backoffMillis(attempts))
            } else {
                setItem(item.id) { it.copy(status = ItemStatus.FAILED, progress = null, note = err.fullText) }
                if (err is LinkError.Unauthorized) _state.value = LinkState.NeedsAction(err)
            }
        }
    }

    private suspend fun uploadFile(c: LanLinkClient, item: ChatItem, k: OutKind.FileUpload) {
        val resolver = getApplication<Application>().contentResolver
        var size = k.size
        var source: () -> java.io.InputStream = {
            resolver.openInputStream(k.uri) ?: throw LinkException(LinkError.Server("FILE", "تعذّر قراءة الملف من الهاتف"))
        }
        // الحجم غير معروف (بعض المزودين): ننسخ مؤقتاً لمعرفة الحجم بدقة
        val temp: File? = if (size < 0) withContext(Dispatchers.IO) {
            File.createTempFile("upload", null, getApplication<Application>().cacheDir).also { f ->
                source().use { input -> f.outputStream().use { input.copyTo(it) } }
            }
        } else null
        try {
            if (temp != null) { size = temp.length(); source = { temp.inputStream() } }
            setItem(item.id) { it.copy(note = "حساب البصمة…") }
            val sha = withContext(Dispatchers.IO) { sha256(source()) }
            setItem(item.id) { it.copy(note = null, progress = 0f) }
            val total = size
            val res = c.uploadFile(k.name, total, sha, source) { sent ->
                setItem(item.id) { it.copy(progress = if (total > 0) sent / total.toFloat() else null) }
            }
            setItem(item.id) { it.copy(note = "حُفظ في الكمبيوتر باسم: ${res.savedAs}") }
        } finally {
            temp?.delete()
        }
    }

    // ------------------------------------------------------------------ user actions

    fun sendText(text: String) {
        val t = text.trim()
        if (t.isEmpty()) return
        enqueue(OutKind.Text(t), t)
    }

    fun sendCommand(command: String, label: String, args: Map<String, String> = emptyMap()) =
        enqueue(OutKind.Command(command, args, label), "⚙ $label")

    fun sendFiles(uris: List<Uri>) {
        val resolver = getApplication<Application>().contentResolver
        for (uri in uris) {
            var name = "file"
            var size = -1L
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use { cur ->
                if (cur.moveToFirst()) {
                    name = cur.getString(0) ?: name
                    if (!cur.isNull(1)) size = cur.getLong(1)
                }
            }
            enqueue(OutKind.FileUpload(uri, name, size), "📎 $name" + if (size >= 0) " (${NetUtils.formatBytes(size)})" else "")
        }
    }

    fun retryItem(id: String) {
        setItem(id) { it.copy(status = ItemStatus.PENDING, note = null, attempts = 0) }
        queueKick.trySend(Unit)
    }

    fun clearChat() {
        _items.update { list -> list.filter { it.status == ItemStatus.PENDING || it.status == ItemStatus.SENDING } }
    }

    private fun enqueue(kind: OutKind, text: String) {
        val item = ChatItem(UUID.randomUUID().toString(), System.currentTimeMillis(), false, text, kind, ItemStatus.PENDING,
            note = if (_state.value !is LinkState.Connected) "في الانتظار — سيُرسل عند الاتصال" else null)
        _items.update { it + item }
        queueKick.trySend(Unit)
    }

    private fun setItem(id: String, f: (ChatItem) -> ChatItem) {
        _items.update { list -> list.map { if (it.id == id) f(it) else it } }
    }

    // ------------------------------------------------------------------ storage

    private fun loadSaved(): Saved? {
        val host = prefs.getString("host", null) ?: return null
        val token = prefs.getString("token", null) ?: return null
        return Saved(host, prefs.getInt("port", NetUtils.DEFAULT_PORT), token, prefs.getString("server_name", host) ?: host)
    }

    private fun saveSaved(s: Saved) {
        prefs.edit().putString("host", s.host).putInt("port", s.port).putString("token", s.token)
            .putString("server_name", s.serverName).apply()
        _saved.value = s
    }

    fun lastHost(): Pair<String, String> =
        (prefs.getString("last_host", "") ?: "") to prefs.getInt("last_port", NetUtils.DEFAULT_PORT).toString()

    fun rememberHost(host: String, port: String) {
        prefs.edit().putString("last_host", host).putInt("last_port", port.toIntOrNull() ?: NetUtils.DEFAULT_PORT).apply()
    }

    private fun deviceName(): String =
        listOf(Build.MANUFACTURER, Build.MODEL).filter { !it.isNullOrBlank() }.joinToString(" ").ifBlank { "Android" }

    private fun sha256(input: java.io.InputStream): String = input.use {
        val md = MessageDigest.getInstance("SHA-256")
        val buf = ByteArray(64 * 1024)
        while (true) {
            val n = it.read(buf)
            if (n < 0) break
            md.update(buf, 0, n)
        }
        md.digest().joinToString("") { b -> "%02x".format(b) }
    }
}
