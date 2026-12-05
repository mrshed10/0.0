package com.lanlink.mobile

import android.annotation.SuppressLint
import android.app.Application
import android.content.Context
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import com.lanlink.mobile.net.BluetoothLink
import com.lanlink.mobile.net.ConnMode
import com.lanlink.mobile.net.DiagInput
import com.lanlink.mobile.net.DiagStep
import com.lanlink.mobile.net.Diagnosis
import com.lanlink.mobile.net.Diagnostics
import com.lanlink.mobile.net.Discovery
import com.lanlink.mobile.net.HostInfo
import com.lanlink.mobile.net.LanLinkClient
import com.lanlink.mobile.net.LinkError
import com.lanlink.mobile.net.LinkException
import com.lanlink.mobile.net.NetUtils
import com.lanlink.mobile.net.NetworkInfo
import com.lanlink.mobile.net.NetworkMonitor
import com.lanlink.mobile.net.PairLink
import com.lanlink.mobile.net.Route
import com.lanlink.mobile.net.Saved
import com.lanlink.mobile.net.TcpResult
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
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
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.ConnectException
import java.net.InetSocketAddress
import java.net.Socket
import java.security.MessageDigest
import java.util.UUID

/** حالة الاتصال بالكمبيوتر كما تظهر في شريط الحالة. */
sealed interface LinkState {
    data object NotPaired : LinkState
    data class Connecting(val trying: String? = null) : LinkState
    data class Connected(val latencyMs: Long, val route: Route) : LinkState
    data class Retrying(val attempt: Int, val nextRetryAt: Long, val error: LinkError, val route: Route?) : LinkState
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

data class DiscoveryState(
    val running: Boolean = false,
    val progress: Float = 0f,
    val results: List<HostInfo> = emptyList(),
    val message: String? = null,
    val scanning: Boolean = false,
)

data class DiagState(val running: Boolean = false, val result: Diagnosis? = null)

private const val MAX_AUTO_RETRIES = 6

/**
 * محرك الاتصال: كائن واحد على مستوى التطبيق (وليس ViewModel) حتى تستمر النبضات وإعادة الاتصال
 * في الخدمة الأمامية عند قفل الشاشة أو الخروج من التطبيق.
 */
class LinkEngine private constructor(private val app: Application) {

    companion object {
        @Volatile private var instance: LinkEngine? = null
        fun get(context: Context): LinkEngine = instance ?: synchronized(this) {
            instance ?: LinkEngine(context.applicationContext as Application).also { instance = it }
        }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val prefs = app.getSharedPreferences("lanlink", Context.MODE_PRIVATE)

    private val _saved = MutableStateFlow(loadSaved())
    val saved: StateFlow<Saved?> = _saved.asStateFlow()

    private val _state = MutableStateFlow<LinkState>(if (_saved.value == null) LinkState.NotPaired else LinkState.Connecting())
    val state: StateFlow<LinkState> = _state.asStateFlow()

    private val _items = MutableStateFlow<List<ChatItem>>(emptyList())
    val items: StateFlow<List<ChatItem>> = _items.asStateFlow()

    private val _discovery = MutableStateFlow(DiscoveryState())
    val discovery: StateFlow<DiscoveryState> = _discovery.asStateFlow()

    private val _pairingError = MutableStateFlow<String?>(null)
    val pairingError: StateFlow<String?> = _pairingError.asStateFlow()
    private val _pairingBusy = MutableStateFlow<String?>(null) // نص ما يجري الآن، أو null
    val pairingBusy: StateFlow<String?> = _pairingBusy.asStateFlow()

    private val _diag = MutableStateFlow(DiagState())
    val diag: StateFlow<DiagState> = _diag.asStateFlow()

    private val _notice = MutableStateFlow<String?>(null)
    val notice: StateFlow<String?> = _notice.asStateFlow()

    private val _keepAlive = MutableStateFlow(prefs.getBoolean("keep_alive", true))
    val keepAlive: StateFlow<Boolean> = _keepAlive.asStateFlow()

    /** هل واجهة التطبيق ظاهرة؟ (النبضة كل 2 ث في الواجهة، وكل 5 ث في الخلفية لتوفير البطارية) */
    @Volatile var foreground: Boolean = true

    private val kick = Channel<Unit>(Channel.CONFLATED)
    private val queueKick = Channel<Unit>(Channel.CONFLATED)

    private val monitor = NetworkMonitor(app) { info ->
        if (info.available) {
            current = null            // شبكة جديدة: أعد اختيار أفضل طريق فوراً
            kick.trySend(Unit)
        }
    }
    val network: StateFlow<NetworkInfo> = monitor.state

    @Volatile private var current: LanLinkClient? = null
    private var sessionJobs: List<Job> = emptyList()
    private var discoveryJob: Job? = null

    init {
        monitor.start()
        _saved.value?.let { startSession() }
    }

    // ================================================================== الاقتران

    fun discover(portText: String, broadcast: Boolean, scan: Boolean) {
        val port = portText.toIntOrNull()?.takeIf { NetUtils.isValidPort(it) } ?: NetUtils.DEFAULT_PORT
        discoveryJob?.cancel()
        val net = network.value
        if (!net.available || net.isCellularOnly || net.phoneIp == null) {
            _discovery.value = DiscoveryState(message = net.warningFor(null) ?: "لا يوجد عنوان IP للهاتف على Wi-Fi.")
            return
        }
        _discovery.value = DiscoveryState(running = true, scanning = scan)
        discoveryJob = scope.launch {
            val found = Discovery.discover(
                net, port, broadcast, scan,
                onFound = { h -> _discovery.update { it.copy(results = (it.results + h).distinctBy { r -> r.ip to r.port }) } },
                onProgress = { p -> _discovery.update { it.copy(progress = p) } },
            )
            _discovery.update {
                it.copy(
                    running = false, progress = 1f,
                    message = when {
                        found.isNotEmpty() -> null
                        scan -> "لا يوجد جهاز يستجيب على المنفذ $port في ${NetUtils.scanRangeLabel(net.phoneIp)}. " +
                            "تأكد أن LanLink يعمل، ثم اضغط \"تشخيص\"، أو استخدم رمز QR / USB."
                        else -> "لم يرد الكمبيوتر على البث (قد يحجبه الراوتر). جرّب \"فحص الشبكة المحلية\"."
                    },
                )
            }
        }
    }

    fun pairManual(hostText: String, portText: String, code: String) {
        val host = hostText.trim()
        val port = portText.trim().toIntOrNull()
        if (NetUtils.parseIpv4(host) == null) { _pairingError.value = LinkError.BadAddress.fullText; return }
        if (!NetUtils.isValidPort(port)) { _pairingError.value = "رقم المنفذ يجب أن يكون بين 1 و 65535"; return }
        pairVia(listOf(Route.Lan(host, port!!)), code, null, ConnMode.AUTO)
    }

    fun pairUsb(portText: String, code: String) {
        val port = portText.trim().toIntOrNull()?.takeIf { NetUtils.isValidPort(it) } ?: NetUtils.DEFAULT_PORT
        pairVia(listOf(Route.Usb(port)), code, null, ConnMode.USB)
    }

    fun pairBluetooth(address: String, name: String, code: String) =
        pairVia(listOf(Route.Bluetooth(address, name)), code, null, ConnMode.BLUETOOTH)

    /** من رمز QR أو رابط lanlink://pair — يجرب العنوان الرئيسي ثم البدائل ثم USB. */
    fun pairFromLink(text: String): Boolean {
        val link = PairLink.parse(text) ?: run {
            _pairingError.value = "هذا ليس رمز QR الخاص ببرنامج LanLink."
            return false
        }
        val routes = link.allHosts.map { Route.Lan(it, link.port) } + Route.Usb(link.port)
        pairVia(routes, link.code, link.serverId, ConnMode.AUTO)
        return true
    }

    private fun pairVia(routes: List<Route>, code: String, expectedId: String?, mode: ConnMode) {
        if (code.trim().length != 6) { _pairingError.value = "رمز الاقتران مكوّن من 6 أرقام"; return }
        _pairingError.value = null
        scope.launch {
            var firstError: LinkError? = null
            try {
                var chosen: Route? = null
                var info: HostInfo? = null
                for (r in routes) {
                    _pairingBusy.value = "جارٍ الاتصال عبر ${r.label}…"
                    try {
                        val i = LanLinkClient(r, null, app).info(timeoutMs = if (r is Route.Bluetooth) 15000 else 2500)
                        if (expectedId != null && i.serverId != null && i.serverId != expectedId) {
                            firstError = firstError ?: LinkError.OtherServer
                            continue
                        }
                        chosen = r; info = i
                        break
                    } catch (e: Exception) {
                        firstError = firstError ?: LinkError.from(e).forRoute(r)
                    }
                }
                if (chosen == null || info == null) throw LinkException(firstError ?: LinkError.Timeout)
                _pairingBusy.value = "جارٍ الاقتران…"
                val result = LanLinkClient(chosen, null, app).pair(code.trim(), deviceName())
                val authed = LanLinkClient(chosen, result.token, app)
                // تجاهل الرسائل القديمة التي أُرسلت قبل اقتران هذا الهاتف
                val latest = runCatching { authed.inbox(0, 0).latestId }.getOrDefault(0L)
                prefs.edit().putLong("inbox_since", latest).apply()
                val lanHost = (chosen as? Route.Lan)?.host
                val hosts = (listOfNotNull(lanHost) + info.addresses + routes.filterIsInstance<Route.Lan>().map { it.host })
                    .filter { NetUtils.parseIpv4(it) != null }.distinct()
                val port = when (chosen) { is Route.Lan -> chosen.port; is Route.Usb -> chosen.port; else -> info.port }
                val bt = chosen as? Route.Bluetooth
                saveSaved(Saved(
                    token = result.token, serverName = result.serverName.ifBlank { info.name }, port = port,
                    hosts = hosts, serverId = info.serverId, mode = mode,
                    btAddress = bt?.address, btName = bt?.name,
                ))
                _items.value = emptyList()
                startSession()
            } catch (e: Exception) {
                val err = LinkError.from(e)
                val host = (routes.firstOrNull() as? Route.Lan)?.host
                val net = network.value.warningFor(host)
                _pairingError.value = err.fullText + (net?.let { "\n⚠ $it" } ?: "")
            } finally {
                _pairingBusy.value = null
            }
        }
    }

    fun unpair() {
        stopSession()
        prefs.edit().remove("saved_v2").remove("inbox_since").apply()
        _saved.value = null
        _items.value = emptyList()
        _state.value = LinkState.NotPaired
        LinkService.stop(app)
    }

    fun retryNow() {
        if (_state.value is LinkState.NeedsAction) _state.value = LinkState.Connecting()
        current = null
        kick.trySend(Unit)
    }

    fun setMode(mode: ConnMode, btAddress: String? = null, btName: String? = null) {
        val s = _saved.value ?: return
        saveSaved(s.copy(mode = mode, btAddress = btAddress ?: s.btAddress, btName = btName ?: s.btName))
        retryNow()
    }

    fun setKeepAlive(on: Boolean) {
        _keepAlive.value = on
        prefs.edit().putBoolean("keep_alive", on).apply()
        if (on && _saved.value != null) LinkService.start(app) else LinkService.stop(app)
    }

    fun clearNotice() { _notice.value = null }

    // ================================================================== الجلسة

    private fun startSession() {
        stopSession()
        current = null
        _state.value = LinkState.Connecting()
        sessionJobs = listOf(
            scope.launch { heartbeatLoop() },
            scope.launch { inboxLoop() },
            scope.launch { queueLoop() },
        )
        if (_keepAlive.value) LinkService.start(app)
    }

    private fun stopSession() {
        sessionJobs.forEach { it.cancel() }
        sessionJobs = emptyList()
        current = null
        BluetoothLink.closeAll()
    }

    private data class Found(val client: LanLinkClient?, val rtt: Long, val error: LinkError?)

    /**
     * يجرب طرق الاتصال بالترتيب حتى ينجح أحدها. في الوضع التلقائي: عناوين Wi-Fi المعروفة، ثم USB،
     * ثم البلوتوث (أبطأ، لذلك كل ثالث محاولة فقط).
     */
    private suspend fun findRoute(s: Saved, exclude: Route?, includeSlow: Boolean): Found {
        var firstError: LinkError? = null
        for (r in s.candidateRoutes()) {
            if (r == exclude) continue
            if (r is Route.Bluetooth && s.mode == ConnMode.AUTO && !includeSlow) continue
            _state.update { if (it is LinkState.Connecting) LinkState.Connecting(r.label) else it }
            val c = LanLinkClient(r, s.token, app)
            try {
                val rtt = c.ping(timeoutMs = if (r is Route.Bluetooth) 12000 else 1800)
                return Found(c, rtt, null)
            } catch (e: Exception) {
                val err = identify(c, s, LinkError.from(e).forRoute(r))
                if (!err.retryable && s.candidateRoutes().size == 1) return Found(null, 0, err)
                firstError = firstError ?: err
            }
        }
        return Found(null, 0, firstError ?: LinkError.Timeout)
    }

    /** رفض الرمز من عنوان قديم قد يعني أن كمبيوتراً آخر أخذ هذا العنوان، وليس أن الاقتران أُلغي. */
    private suspend fun identify(c: LanLinkClient, s: Saved, err: LinkError): LinkError {
        if (err != LinkError.Unauthorized || s.serverId == null) return err
        val id = runCatching { c.info(2000).serverId }.getOrNull()
        return if (id != null && id != s.serverId) LinkError.OtherServer else err
    }

    @OptIn(ExperimentalCoroutinesApi::class)
    private suspend fun heartbeatLoop() {
        var failures = 0
        var lastUpgradeCheck = 0L
        while (scope.isActive) {
            val s = _saved.value ?: return
            if (_state.value is LinkState.NeedsAction) {
                kick.receive()
                continue
            }
            var c = current
            var err: LinkError? = null
            var rtt = 0L
            if (c != null) {
                try {
                    rtt = c.ping()
                } catch (e: Exception) {
                    err = identify(c, s, LinkError.from(e).forRoute(c.route))
                    if (err.retryable) {
                        // فشل الطريق الحالي: جرّب البدائل فوراً قبل الانتظار
                        val alt = findRoute(s, exclude = c.route, includeSlow = failures % 3 == 2)
                        c = alt.client
                        if (c != null) { rtt = alt.rtt; err = null; current = c }
                        else current = null
                    }
                }
            } else {
                val found = findRoute(s, exclude = null, includeSlow = failures % 3 == 0)
                c = found.client
                rtt = found.rtt
                err = found.error
                current = c
            }

            val wait: Long = if (c != null && err == null) {
                onConnected(s, c, rtt)
                failures = 0
                // عند الاتصال عبر البلوتوث في الوضع التلقائي: تحقق دورياً من عودة Wi-Fi/USB (أسرع بكثير)
                if (c.route is Route.Bluetooth && s.mode == ConnMode.AUTO &&
                    System.currentTimeMillis() - lastUpgradeCheck > 20_000
                ) {
                    lastUpgradeCheck = System.currentTimeMillis()
                    val better = findRoute(s, exclude = c.route, includeSlow = false)
                    if (better.client != null) {
                        current = better.client
                        _notice.value = "عاد الاتصال عبر ${better.client.route.label} — تم التحويل من البلوتوث تلقائياً"
                    }
                }
                if (foreground) 2000L else 5000L
            } else {
                val e = err ?: LinkError.Timeout
                if (!e.retryable) {
                    _state.value = LinkState.NeedsAction(e)
                    continue
                }
                failures++
                if (s.mode == ConnMode.AUTO && s.serverId != null && network.value.isLocal && failures % 2 == 1 && heal(s)) {
                    continue   // وجدنا الكمبيوتر على عنوان جديد: اتصل فوراً
                }
                val delayMs = NetUtils.backoffMillis(failures)
                val shown = if (!network.value.available && s.mode == ConnMode.AUTO) LinkError.NoNetwork else e
                _state.value = LinkState.Retrying(failures, System.currentTimeMillis() + delayMs, shown, c?.route)
                delayMs
            }
            select<Unit> {
                kick.onReceive { }
                onTimeout(wait) { }
            }
        }
    }

    private fun onConnected(s: Saved, c: LanLinkClient, rtt: Long) {
        val was = _state.value
        _state.value = LinkState.Connected(rtt, c.route)
        val route = c.route
        if (route is Route.Lan && s.hosts.firstOrNull() != route.host) saveSaved(s.withGoodHost(route.host))
        if (was !is LinkState.Connected) queueKick.trySend(Unit)
        else if (was.route != route) _notice.value = "تحوّل الاتصال إلى ${route.label} تلقائياً"
    }

    /** الكمبيوتر غيّر عنوانه (DHCP)؟ ابحث عنه بمعرّفه عبر البث وحدّث العنوان المحفوظ. */
    private suspend fun heal(s: Saved): Boolean {
        val found = Discovery.broadcast(network.value, rounds = 1).firstOrNull { it.serverId == s.serverId } ?: return false
        if (found.ip in s.hosts.take(1)) return false
        val updated = s.copy(hosts = (listOf(found.ip) + found.addresses + s.hosts).distinct().take(6), port = found.port)
        saveSaved(updated)
        current = null
        _notice.value = "تغيّر عنوان الكمبيوتر إلى ${found.ip} — تم التحديث تلقائياً"
        return true
    }

    /** استقبال رسائل الكمبيوتر بالاستطلاع الطويل (long-poll) أثناء الاتصال. */
    private suspend fun inboxLoop() {
        while (scope.isActive) {
            state.first { it is LinkState.Connected }
            val c = current ?: run { delay(500); null } ?: continue
            val since = prefs.getLong("inbox_since", 0L)
            try {
                val batch = c.inbox(since, waitSec = 20)
                if (batch.messages.isNotEmpty()) {
                    _items.update { list ->
                        list + batch.messages.filter { m -> list.none { it.id == "pc-${m.id}" } }.map {
                            ChatItem("pc-${it.id}", (it.ts * 1000).toLong(), fromPc = true, text = it.text)
                        }
                    }
                    LinkService.notifyMessage(app, batch.messages.last().text, foreground)
                }
                prefs.edit().putLong("inbox_since", maxOf(since, batch.messages.maxOfOrNull { it.id } ?: since)).apply()
            } catch (e: Exception) {
                delay(1500) // حلقة النبض هي من تحدد الحالة وتعيد المحاولة
            }
        }
    }

    /** يرسل العناصر المعلّقة بالترتيب كلما كان الاتصال قائماً. */
    private suspend fun queueLoop() {
        while (scope.isActive) {
            queueKick.receive()
            while (_state.value is LinkState.Connected) {
                val c = current ?: break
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
            val err = LinkError.from(e).forRoute(c.route)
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
        val resolver = app.contentResolver
        var size = k.size
        var source: () -> java.io.InputStream = {
            resolver.openInputStream(k.uri) ?: throw LinkException(LinkError.Server("FILE", "تعذّر قراءة الملف من الهاتف"))
        }
        // الحجم غير معروف (بعض المزودين): ننسخ مؤقتاً لمعرفة الحجم بدقة
        val temp: File? = if (size < 0) withContext(Dispatchers.IO) {
            File.createTempFile("upload", null, app.cacheDir).also { f ->
                source().use { input -> f.outputStream().use { input.copyTo(it) } }
            }
        } else null
        try {
            if (temp != null) { size = temp.length(); source = { temp.inputStream() } }
            setItem(item.id) { it.copy(note = "حساب البصمة…") }
            val sha = withContext(Dispatchers.IO) { sha256(source()) }
            setItem(item.id) { it.copy(note = if (c.route is Route.Bluetooth) "يُرسل عبر البلوتوث (أبطأ)…" else null, progress = 0f) }
            val total = size
            val res = c.uploadFile(k.name, total, sha, source) { sent ->
                setItem(item.id) { it.copy(progress = if (total > 0) sent / total.toFloat() else null) }
            }
            setItem(item.id) { it.copy(note = "حُفظ في الكمبيوتر باسم: ${res.savedAs} (عبر ${c.route.label})") }
        } finally {
            temp?.delete()
        }
    }

    // ================================================================== التشخيص

    /** يفحص الشبكة خطوة بخطوة ويحدد السبب: Wi-Fi، شبكة مختلفة، جدار حماية، عزل الأجهزة، البرنامج مغلق… */
    fun runDiagnostics(hostOverride: String? = null, portOverride: Int? = null) {
        if (_diag.value.running) return
        _diag.value = DiagState(running = true)
        scope.launch {
            val s = _saved.value
            val result = try {
                if (s != null && s.mode != ConnMode.AUTO && hostOverride == null) simpleDiag(s) else lanDiag(s, hostOverride, portOverride)
            } catch (e: Exception) {
                Diagnosis(emptyList(), "تعذّر إكمال التشخيص: ${LinkError.from(e).title}", emptyList(), false)
            }
            _diag.value = DiagState(false, result)
        }
    }

    fun dismissDiagnostics() { _diag.value = DiagState() }

    private suspend fun lanDiag(s: Saved?, hostOverride: String?, portOverride: Int?): Diagnosis {
        val net = network.value
        val host = hostOverride?.takeIf { NetUtils.parseIpv4(it) != null }
            ?: ((current?.route as? Route.Lan)?.host) ?: s?.hosts?.firstOrNull()
            ?: return Diagnosis(emptyList(), "أدخل عنوان IP للكمبيوتر أولاً (أو امسح رمز QR).", emptyList(), false)
        val port = portOverride ?: s?.port ?: NetUtils.DEFAULT_PORT
        val gateway = net.gateway?.let { probeHost(it) }
        val udp = if (net.isLocal) Discovery.broadcast(net, rounds = 1) else emptyList()
        val sameServer = s?.serverId?.let { id -> udp.firstOrNull { it.serverId == id }?.ip }
        val tcp: TcpResult = try {
            val info = LanLinkClient(host, port).info(2500)
            if (s?.serverId != null && info.serverId != null && info.serverId != s.serverId) TcpResult.NOT_LANLINK else TcpResult.OK
        } catch (e: Exception) {
            when (LinkError.from(e)) {
                LinkError.Refused -> TcpResult.REFUSED
                LinkError.Unreachable -> TcpResult.UNREACHABLE
                LinkError.NotLanLink -> TcpResult.NOT_LANLINK
                else -> TcpResult.TIMEOUT
            }
        }
        val auth: Boolean? = if (tcp == TcpResult.OK && s != null) {
            try { LanLinkClient(host, port, s.token).ping(); true } catch (e: Exception) {
                if (LinkError.from(e) == LinkError.Unauthorized) false else null
            }
        } else null
        val d = Diagnostics.conclude(DiagInput(
            wifi = net.isLocal, cellularOnly = net.isCellularOnly, phoneIp = net.phoneIp, prefix = net.prefix,
            hostIp = host, port = port, gatewayReachable = gateway, udpReplyFrom = udp.map { it.ip },
            udpReplySameServer = sameServer, tcp = tcp, authOk = auth,
        ))
        if (s != null && sameServer != null && sameServer != host) {
            saveSaved(s.withGoodHost(sameServer))
            retryNow()
        }
        return d
    }

    private suspend fun simpleDiag(s: Saved): Diagnosis {
        val route = s.candidateRoutes().firstOrNull()
            ?: return Diagnosis(emptyList(), "لم يُختر جهاز بلوتوث.", listOf("اختر الكمبيوتر من \"طريقة الاتصال\"."), false)
        val err: LinkError? = try { LanLinkClient(route, s.token, app).ping(12000); null } catch (e: Exception) {
            LinkError.from(e).forRoute(route)
        }
        val step = DiagStep("الاتصال عبر ${route.label}", err == null, err?.fullText ?: "يعمل")
        val fixes = when (route) {
            is Route.Usb -> listOf("وصّل الكابل وفعّل \"تصحيح USB\" ووافق على نافذة الهاتف.",
                "في برنامج الكمبيوتر فعّل \"وضع USB\" وتأكد أنه يجد أداة adb ويظهر الهاتف \"جاهز\".")
            is Route.Bluetooth -> listOf("اقرن الهاتف بالكمبيوتر من إعدادات البلوتوث.",
                "في ويندوز أنشئ منفذ COM \"وارد\" وشغّل جسر البلوتوث عليه من لوحة LanLink.")
            else -> emptyList()
        }
        return Diagnosis(listOf(step), if (err == null) "الاتصال سليم ✓" else err.title, if (err == null) emptyList() else fixes, err == null)
    }

    /** هل يستجيب جهاز ما؟ نجاح الاتصال أو الرفض الفوري كلاهما يعني أنه موجود. */
    private suspend fun probeHost(ip: String): Boolean? = withContext(Dispatchers.IO) {
        for (port in listOf(80, 53, 443)) {
            try {
                Socket().use { it.connect(InetSocketAddress(ip, port), 700) }
                return@withContext true
            } catch (e: ConnectException) {
                if ("ECONNREFUSED" in (e.message ?: "") || "refused" in (e.message ?: "").lowercase()) return@withContext true
            } catch (_: Exception) {
            }
        }
        false
    }

    // ================================================================== إجراءات المستخدم

    fun sendText(text: String) {
        val t = text.trim()
        if (t.isEmpty()) return
        enqueue(OutKind.Text(t), t)
    }

    fun sendCommand(command: String, label: String, args: Map<String, String> = emptyMap()) =
        enqueue(OutKind.Command(command, args, label), "⚙ $label")

    fun sendFiles(uris: List<Uri>) {
        val resolver = app.contentResolver
        for (uri in uris) {
            var name = "file"
            var size = -1L
            runCatching {
                resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use { cur ->
                    if (cur.moveToFirst()) {
                        name = cur.getString(0) ?: name
                        if (!cur.isNull(1)) size = cur.getLong(1)
                    }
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

    fun bondedDevices(): List<Pair<String, String>> = BluetoothLink.bondedDevices(app)

    // ================================================================== التخزين

    private fun loadSaved(): Saved? {
        prefs.getString("saved_v2", null)?.let { raw ->
            return runCatching {
                val j = JSONObject(raw)
                val hosts = j.optJSONArray("hosts") ?: JSONArray()
                Saved(
                    token = j.getString("token"), serverName = j.optString("serverName"),
                    port = j.optInt("port", NetUtils.DEFAULT_PORT),
                    hosts = (0 until hosts.length()).map { hosts.getString(it) },
                    serverId = j.optString("serverId").ifBlank { null },
                    mode = runCatching { ConnMode.valueOf(j.optString("mode")) }.getOrDefault(ConnMode.AUTO),
                    btAddress = j.optString("btAddress").ifBlank { null }, btName = j.optString("btName").ifBlank { null },
                )
            }.getOrNull()
        }
        // ترحيل من الإصدار 1.0
        val host = prefs.getString("host", null) ?: return null
        val token = prefs.getString("token", null) ?: return null
        val s = Saved(token, prefs.getString("server_name", host) ?: host, prefs.getInt("port", NetUtils.DEFAULT_PORT), listOf(host))
        prefs.edit().remove("host").remove("token").remove("port").remove("server_name").apply()
        persist(s)
        return s
    }

    private fun persist(s: Saved) {
        val j = JSONObject()
            .put("token", s.token).put("serverName", s.serverName).put("port", s.port)
            .put("hosts", JSONArray(s.hosts)).put("serverId", s.serverId ?: "")
            .put("mode", s.mode.name).put("btAddress", s.btAddress ?: "").put("btName", s.btName ?: "")
        prefs.edit().putString("saved_v2", j.toString()).apply()
    }

    private fun saveSaved(s: Saved) {
        persist(s)
        _saved.value = s
    }

    fun lastHost(): Pair<String, String> =
        (prefs.getString("last_host", "") ?: "") to prefs.getInt("last_port", NetUtils.DEFAULT_PORT).toString()

    fun rememberHost(host: String, port: String) {
        prefs.edit().putString("last_host", host).putInt("last_port", port.toIntOrNull() ?: NetUtils.DEFAULT_PORT).apply()
    }

    @SuppressLint("HardwareIds")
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
