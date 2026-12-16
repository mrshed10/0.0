package com.routerremote.service

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder
import android.os.PowerManager
import com.routerremote.R
import com.routerremote.core.RootShell
import com.routerremote.core.Settings
import com.routerremote.ui.MainActivity
import com.routerremote.web.AccessPolicy
import com.routerremote.web.Auth
import com.routerremote.web.HttpServer
import com.routerremote.web.SelfSignedCert
import com.routerremote.web.WebApi
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONObject
import java.io.File
import java.net.InetAddress
import java.text.SimpleDateFormat
import java.util.ArrayDeque
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

/** Snapshot shown in the app's main screen. */
data class ServiceSnapshot(
    val running: Boolean = false,
    val rootOk: Boolean? = null,
    val daemonConnected: Boolean = false,
    val daemonUid: Int = -1,
    val method: String = "",
    val video: String = "",
    val viewers: Int = 0,
    val fps: Int = 0,
    val kbps: Int = 0,
    val error: String? = null,
    val servers: List<String> = emptyList(),
)

object ServiceState {
    val snapshot = MutableStateFlow(ServiceSnapshot())
    private val lines = ArrayDeque<String>()
    val logVersion = MutableStateFlow(0)
    private val fmt = SimpleDateFormat("HH:mm:ss", Locale.US)

    fun log(msg: String) {
        android.util.Log.i("RouterRemote", msg)
        val line = if (msg.startsWith("[daemon]")) msg else "${fmt.format(Date())} $msg"
        synchronized(lines) {
            lines.addLast(line)
            while (lines.size > 400) lines.removeFirst()
        }
        logVersion.value++
    }

    fun logText(): String = synchronized(lines) { lines.joinToString("\n") }
    val state: StateFlow<ServiceSnapshot> get() = snapshot
}

/**
 * Persistent foreground service: web servers (HTTP + HTTPS), the root daemon connection, the
 * stream hub and status pushes. Holds a partial wake lock while someone is watching (or always,
 * if configured).
 */
class RemoteService : Service() {
    private lateinit var settings: Settings
    private var daemon: DaemonClient? = null
    private lateinit var hub: StreamHub
    private lateinit var status: StatusCollector
    private val servers = ArrayList<HttpServer>()
    private var wakeLock: PowerManager.WakeLock? = null
    private val scheduler = Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "service-timer").apply { isDaemon = true } }
    @Volatile private var lastStatus: JSONObject = JSONObject()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        settings = Settings(this)
        startInForeground()
        ServiceState.log("service starting")
        hub = StreamHub({ daemon }, ServiceState::log).apply {
            maxSize = settings.maxSize; targetBitrate = settings.bitrate; fps = settings.fps; adaptive = settings.adaptive
        }
        status = StatusCollector(this)
        Thread({ boot() }, "service-boot").start()
    }

    private fun boot() {
        val root = RootShell.available()
        ServiceState.snapshot.value = ServiceState.snapshot.value.copy(running = true, rootOk = root)
        if (!root) ServiceState.log("ROOT NOT AVAILABLE — grant superuser to ريموت الراوتر in Magisk")
        else prepareWithRoot()
        status.start()

        val d = DaemonClient(
            apkPath = { applicationInfo.sourceDir },
            identity = { settings.daemonIdentity },
            secureCapture = { settings.secureCapture },
            listener = object : DaemonClient.Listener {
                override fun onConnected() { ServiceState.log("daemon connected"); hub.onDaemonConnected(); publish() }
                override fun onDisconnected() { publish() }
                override fun onVideo(packet: ByteArray) = hub.onVideo(packet)
                override fun onInfo(info: JSONObject) { hub.onInfo(info); publish() }
            },
            log = ServiceState::log,
        )
        daemon = d
        if (root) d.start()
        startServers()

        scheduler.scheduleWithFixedDelay({
            try {
                if (hub.viewers.isNotEmpty()) {
                    lastStatus = collectStatus()
                    hub.broadcastText(lastStatus.toString())
                }
                updateWakeLock()
                publish()
            } catch (t: Throwable) {
                ServiceState.log("status error: $t")
            }
        }, 1, 3, TimeUnit.SECONDS)
    }

    /** One-time root setup: permissions for status, and keep this app out of battery restrictions. */
    private fun prepareWithRoot() {
        val pkg = packageName
        RootShell.run(
            "pm grant $pkg android.permission.READ_PHONE_STATE; pm grant $pkg android.permission.POST_NOTIFICATIONS; " +
                "dumpsys deviceidle whitelist +$pkg; cmd appops set $pkg RUN_ANY_IN_BACKGROUND allow; " +
                "cmd appops set $pkg RUN_IN_BACKGROUND allow; am set-standby-bucket $pkg active",
            20,
        )
    }

    private fun collectStatus(): JSONObject = status.collect().apply {
        put("stream", JSONObject().put("fps", hub.statFps).put("kbps", hub.statKbps).put("viewers", hub.viewers.size)
            .put("bitrate", hub.currentBitrate))
        put("daemon", JSONObject().put("connected", daemon?.connected == true).put("uid", daemon?.currentUid ?: -1)
            .put("method", hub.lastInfo.optString("method")).put("error", daemon?.lastError ?: JSONObject.NULL))
    }

    private fun startServers() {
        val allow = { s: java.net.Socket ->
            !settings.restrictLocal || AccessPolicy.isAllowed(s.inetAddress, s.localAddress)
        }
        val certDir = File(createDeviceProtectedStorageContext().filesDir, "tls")
        val auth = Auth({ settings.passwordHash }, { settings.sessions }, { settings.sessions = it })
        AuthHolder.auth = auth
        val actions = RouterActions(settings, { daemon }, { daemon?.restart() }, ServiceState::log)
        val api = WebApi(
            assets = { name -> runCatching { assets.open("web/$name").use { it.readBytes() } }.getOrNull() },
            auth = auth,
            hub = hub,
            status = { collectStatus().also { lastStatus = it } },
            actions = { name -> actions.run(name).let { it.ok to it.message } },
            input = ::forwardInput,
            certDir = certDir,
            log = ServiceState::log,
        )
        val urls = ArrayList<String>()
        if (settings.httpEnabled) try {
            HttpServer(settings.httpPort, null, allow, api, ServiceState::log).also { it.start(); servers += it }
            urls += "http:${settings.httpPort}"
        } catch (t: Throwable) { ServiceState.log("HTTP :${settings.httpPort} failed: $t") }
        if (settings.httpsEnabled) try {
            val ips = StatusCollector.accessAddresses().mapNotNull { runCatching { InetAddress.getByName(it.second) }.getOrNull() } +
                InetAddress.getByName("127.0.0.1")
            val ssl = SelfSignedCert.sslContext(certDir, ips)
            HttpServer(settings.httpsPort, ssl, allow, api, ServiceState::log).also { it.start(); servers += it }
            urls += "https:${settings.httpsPort}"
        } catch (t: Throwable) { ServiceState.log("HTTPS :${settings.httpsPort} failed: $t") }
        ServiceState.snapshot.value = ServiceState.snapshot.value.copy(servers = urls)
    }

    private fun forwardInput(type: String, j: JSONObject) {
        val d = daemon
        if (d != null && d.connected && d.input(j.toString())) return
        // Slow fallback while the daemon is (re)starting: only discrete key presses.
        if (type == "key" && j.optString("a", "p") != "u") {
            val code = j.optInt("k", 0)
            if (code > 0) Thread { RootShell.run("input keyevent $code", 5) }.start()
        }
    }

    private fun updateWakeLock() {
        val want = settings.keepAwake || hub.viewers.isNotEmpty()
        val wl = wakeLock ?: getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "RouterRemote:stream").also { it.setReferenceCounted(false); wakeLock = it }
        if (want && !wl.isHeld) wl.acquire()
        else if (!want && wl.isHeld) wl.release()
    }

    private var lastNotifViewers = -1

    private fun publish() {
        val d = daemon
        val info = hub.lastInfo
        ServiceState.snapshot.value = ServiceState.snapshot.value.copy(
            running = true,
            daemonConnected = d?.connected == true,
            daemonUid = d?.currentUid ?: -1,
            method = info.optString("method"),
            video = if (info.has("videoW")) "${info.optInt("videoW")}×${info.optInt("videoH")}" else "",
            viewers = hub.viewers.size, fps = hub.statFps, kbps = hub.statKbps,
            error = d?.lastError,
        )
        if (hub.viewers.size != lastNotifViewers) {
            lastNotifViewers = hub.viewers.size
            getSystemService(NotificationManager::class.java).notify(NOTIF_ID, notification())
        }
    }

    private fun startInForeground() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL, "خدمة الريموت", NotificationManager.IMPORTANCE_LOW))
        startForeground(NOTIF_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
    }

    private fun notification(): Notification {
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(this, 1, Intent(this, RemoteService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE)
        val viewers = if (::hub.isInitialized) hub.viewers.size else 0
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_remote)
            .setContentTitle("ريموت الراوتر يعمل")
            .setContentText(if (viewers > 0) "متصل الآن: $viewers" else "بانتظار الاتصال من المتصفح")
            .setOngoing(true)
            .setContentIntent(open)
            .addAction(Notification.Action.Builder(null, "إيقاف", stop).build())
            .build()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                settings.serviceWanted = false
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_RESTART_DAEMON -> daemon?.restart()
            ACTION_APPLY_QUALITY -> {
                hub.maxSize = settings.maxSize; hub.fps = settings.fps; hub.adaptive = settings.adaptive
                hub.applyQuality(settings.maxSize, settings.bitrate, settings.fps, settings.adaptive)
            }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        ServiceState.log("service stopping")
        scheduler.shutdownNow()
        servers.forEach { it.stop() }; servers.clear()
        if (::hub.isInitialized) hub.shutdown()
        daemon?.stop()
        if (::status.isInitialized) status.stop()
        wakeLock?.let { if (it.isHeld) it.release() }
        ServiceState.snapshot.value = ServiceSnapshot(running = false, rootOk = ServiceState.snapshot.value.rootOk)
        super.onDestroy()
    }

    companion object {
        const val CHANNEL = "remote"
        const val NOTIF_ID = 1
        const val ACTION_STOP = "com.routerremote.STOP"
        const val ACTION_RESTART_DAEMON = "com.routerremote.RESTART_DAEMON"
        const val ACTION_APPLY_QUALITY = "com.routerremote.APPLY_QUALITY"

        fun start(ctx: Context, action: String? = null) {
            ctx.startForegroundService(Intent(ctx, RemoteService::class.java).setAction(action))
        }

        fun stop(ctx: Context) {
            Settings(ctx).serviceWanted = false
            ctx.stopService(Intent(ctx, RemoteService::class.java))
        }

        /** Restart so port/TLS/identity settings take effect. */
        fun restart(ctx: Context) {
            ctx.stopService(Intent(ctx, RemoteService::class.java))
            android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({ start(ctx) }, 800)
        }
    }
}

/** Lets the settings screen invalidate web sessions (e.g. after a password change). */
object AuthHolder {
    @Volatile var auth: Auth? = null
}
