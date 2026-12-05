package com.lanlink.mobile

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.lanlink.mobile.net.NetUtils
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

/**
 * خدمة أمامية تُبقي الاتصال حياً عند قفل الشاشة أو الخروج من التطبيق:
 * تحمل قفل Wi-Fi (حتى لا يدخل Wi-Fi في وضع توفير الطاقة) وقفل معالج جزئي للنبضات،
 * وتعرض إشعاراً دائماً بحالة الاتصال وزمن الاستجابة. يمكن إيقافها من قائمة التطبيق.
 */
class LinkService : Service() {

    companion object {
        private const val CHANNEL_STATUS = "link_status"
        private const val CHANNEL_MESSAGES = "pc_messages"
        private const val ID_STATUS = 1
        private const val ID_MESSAGE = 2

        fun start(context: Context) {
            runCatching { ContextCompat.startForegroundService(context, Intent(context, LinkService::class.java)) }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, LinkService::class.java))
        }

        /** إشعار برسالة جديدة من الكمبيوتر عندما يكون التطبيق في الخلفية. */
        fun notifyMessage(context: Context, text: String, appVisible: Boolean) {
            if (appVisible) return
            ensureChannels(context)
            val n = NotificationCompat.Builder(context, CHANNEL_MESSAGES)
                .setSmallIcon(android.R.drawable.stat_notify_chat)
                .setContentTitle("رسالة من الكمبيوتر")
                .setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().bigText(text))
                .setContentIntent(openApp(context))
                .setAutoCancel(true)
                .build()
            runCatching { context.getSystemService(NotificationManager::class.java).notify(ID_MESSAGE, n) }
        }

        private fun openApp(context: Context): PendingIntent = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        private fun ensureChannels(context: Context) {
            val nm = context.getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(CHANNEL_STATUS, "حالة الاتصال", NotificationManager.IMPORTANCE_LOW))
            nm.createNotificationChannel(NotificationChannel(CHANNEL_MESSAGES, "رسائل الكمبيوتر", NotificationManager.IMPORTANCE_DEFAULT))
        }
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var wifiLock: WifiManager.WifiLock? = null
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    @SuppressLint("WakelockTimeout")
    override fun onCreate() {
        super.onCreate()
        ensureChannels(this)
        val type = if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE else 0
        try {
            ServiceCompat.startForeground(this, ID_STATUS, build("جارٍ الاتصال بالكمبيوتر…"), type)
        } catch (e: Exception) {
            // أندرويد 12+ قد يرفض بدء خدمة أمامية من الخلفية؛ الاتصال يستمر طالما التطبيق مفتوح
            stopSelf()
            return
        }

        val wifi = applicationContext.getSystemService(WifiManager::class.java)
        @Suppress("DEPRECATION")
        val mode = if (Build.VERSION.SDK_INT >= 29) WifiManager.WIFI_MODE_FULL_LOW_LATENCY else WifiManager.WIFI_MODE_FULL_HIGH_PERF
        wifiLock = runCatching { wifi?.createWifiLock(mode, "LanLink:wifi")?.apply { setReferenceCounted(false); acquire() } }.getOrNull()
        wakeLock = runCatching {
            getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "LanLink:heartbeat")
                .apply { setReferenceCounted(false); acquire() }
        }.getOrNull()

        val engine = LinkEngine.get(this)
        scope.launch {
            engine.state.collectLatest { st ->
                val name = engine.saved.value?.serverName ?: "الكمبيوتر"
                val text = when (st) {
                    is LinkState.Connected -> "متصل بـ $name عبر ${st.route.label} · ${st.latencyMs} ms (${NetUtils.latencyLabel(st.latencyMs)})"
                    is LinkState.Connecting -> "جارٍ الاتصال" + (st.trying?.let { " عبر $it" } ?: "") + "…"
                    is LinkState.Retrying -> "انقطاع: ${st.error.title} — إعادة المحاولة تلقائياً (${st.attempt})"
                    is LinkState.NeedsAction -> st.error.title
                    LinkState.NotPaired -> { stopSelf(); return@collectLatest }
                }
                runCatching { getSystemService(NotificationManager::class.java).notify(ID_STATUS, build(text)) }
            }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

    private fun build(text: String): Notification =
        NotificationCompat.Builder(this, CHANNEL_STATUS)
            .setSmallIcon(android.R.drawable.stat_sys_upload_done)
            .setContentTitle("LanLink")
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openApp(this))
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()

    override fun onDestroy() {
        scope.cancel()
        runCatching { wifiLock?.release() }
        runCatching { wakeLock?.release() }
        super.onDestroy()
    }
}
