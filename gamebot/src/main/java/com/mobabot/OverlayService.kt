package com.mobabot

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.mobabot.bot.BotEngine
import com.mobabot.bot.BotState
import com.mobabot.bot.LayoutStore
import com.mobabot.root.ScreenCapturer
import com.mobabot.root.TouchInjector

/** خدمة أمامية تعرض النافذة العائمة وتملك محرك البوت. */
class OverlayService : Service() {

    private lateinit var wm: WindowManager
    private var root: View? = null
    private lateinit var statusText: TextView
    private val main = Handler(Looper.getMainLooper())
    private var engine: BotEngine? = null
    private var touch: TouchInjector? = null
    private val capturer = ScreenCapturer()
    private var calibration: CalibrationOverlay? = null
    /** مستطيل النافذة العائمة على الشاشة [l,t,r,b] — يُستثنى من التحليل واللمس. */
    @Volatile private var panelRect: IntArray? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        wm = getSystemService(WINDOW_SERVICE) as WindowManager
        startAsForeground()
        showOverlay()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) stopSelf()
        // START_STICKY: لو أغلق النظام العملية تعود النافذة العائمة تلقائياً
        return START_STICKY
    }

    override fun onDestroy() {
        engine?.stop()
        calibration?.dismiss()
        Thread { touch?.stop(); capturer.stop() }.start()
        root?.let { runCatching { wm.removeView(it) } }
        root = null
        super.onDestroy()
    }

    // ------------------------------------------------------------------ واجهة النافذة العائمة

    @SuppressLint("ClickableViewAccessibility", "SetTextI18n")
    private fun showOverlay() {
        val d = resources.displayMetrics.density
        fun dp(v: Int) = (v * d).toInt()

        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(8), dp(6), dp(8), dp(8))
            background = GradientDrawable().apply {
                cornerRadius = dp(12).toFloat()
                setColor(Color.argb(200, 20, 20, 20))
            }
        }
        val handle = TextView(this).apply {
            text = "⠿ MOBA Bot"
            setTextColor(Color.WHITE)
            textSize = 12f
            gravity = Gravity.CENTER
        }
        statusText = TextView(this).apply {
            text = "الحالة: متوقف"
            setTextColor(Color.rgb(255, 213, 79))
            textSize = 11f
            gravity = Gravity.CENTER
            setPadding(0, dp(2), 0, dp(4))
        }
        fun button(label: String, color: Int, onClick: () -> Unit) = Button(this).apply {
            text = label
            setTextColor(Color.WHITE)
            textSize = 12f
            minHeight = 0; minimumHeight = 0
            setPadding(dp(14), dp(4), dp(14), dp(4))
            background = GradientDrawable().apply { cornerRadius = dp(8).toFloat(); setColor(color) }
            setOnClickListener { onClick() }
        }
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, dp(34)).apply {
                marginStart = dp(3); marginEnd = dp(3)
            }
            addView(button("تشغيل", Color.rgb(46, 160, 67)) { startBot() }, lp)
            addView(button("إيقاف", Color.rgb(211, 47, 47)) { stopBot() }, lp)
            addView(button("ضبط", Color.rgb(25, 118, 210)) { calibrate() }, lp)
        }
        panel.addView(handle)
        panel.addView(statusText)
        panel.addView(row)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = resources.displayMetrics.widthPixels / 2 - dp(80)
            y = dp(4)
        }

        // السحب من أي مكان في اللوحة (عدا الأزرار)
        var startX = 0; var startY = 0; var touchX = 0f; var touchY = 0f
        val drag = View.OnTouchListener { _, e ->
            when (e.action) {
                MotionEvent.ACTION_DOWN -> { startX = params.x; startY = params.y; touchX = e.rawX; touchY = e.rawY; true }
                MotionEvent.ACTION_MOVE -> {
                    params.x = startX + (e.rawX - touchX).toInt()
                    params.y = startY + (e.rawY - touchY).toInt()
                    wm.updateViewLayout(panel, params); updatePanelRect(panel); true
                }
                else -> true
            }
        }
        panel.setOnTouchListener(drag)
        handle.setOnTouchListener(drag)
        statusText.setOnTouchListener(drag)

        wm.addView(panel, params)
        root = panel
        panel.addOnLayoutChangeListener { v, _, _, _, _, _, _, _, _ -> updatePanelRect(v) }
    }

    private fun updatePanelRect(v: View) {
        val loc = IntArray(2).also { v.getLocationOnScreen(it) }
        val pad = (8 * resources.displayMetrics.density).toInt()
        panelRect = intArrayOf(loc[0] - pad, loc[1] - pad, loc[0] + v.width + pad, loc[1] + v.height + pad)
    }

    @SuppressLint("SetTextI18n")
    private fun setStatus(state: BotState, extra: String) {
        main.post {
            statusText.text = "الحالة: ${state.label}" + if (extra.isNotEmpty()) " ($extra)" else ""
        }
    }

    // ------------------------------------------------------------------ التحكم في البوت

    private fun startBot() {
        if (engine?.running == true) return
        setStatus(BotState.IDLE, "جارٍ التهيئة…")
        Thread {
            val dev = TouchInjector.detect()
            if (dev == null || dev.maxSlot < 2) {
                setStatus(BotState.ERROR, "لم يُعثر على شاشة لمس متعددة النقاط")
                return@Thread
            }
            val t = TouchInjector(dev).apply {
                compensateRotation = getSharedPreferences(PREFS, MODE_PRIVATE)
                    .getBoolean(KEY_ROTATION, true)
            }
            touch = t
            val e = BotEngine(
                capturer = capturer,
                touch = t,
                onStatus = ::setStatus,
                onFrame = { w, h ->
                    t.screenW = w; t.screenH = h
                    t.rotation = currentRotation()
                },
                nonGamePackages = nonGamePackages(),
                overlayRect = { panelRect },
            )
            e.layout = LayoutStore.load(this)
            engine = e
            main.post { e.start() }
        }.start()
    }

    private fun stopBot() {
        engine?.stop()
        engine = null
    }

    private fun calibrate() {
        if (calibration != null) return
        stopBot()
        root?.visibility = View.GONE
        calibration = CalibrationOverlay(this, wm) {
            calibration = null
            root?.visibility = View.VISIBLE
            setStatus(BotState.IDLE, "تم حفظ المواقع")
        }.also { it.show() }
    }

    /** تطبيقنا + كل تطبيقات الواجهة الرئيسية (Launcher) + واجهة النظام: ليست "اللعبة". */
    private fun nonGamePackages(): Set<String> {
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val launchers = packageManager.queryIntentActivities(home, 0).map { it.activityInfo.packageName }
        return (launchers + listOf(packageName, "com.android.systemui", "android")).toSet()
    }

    @Suppress("DEPRECATION")
    private fun currentRotation(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display?.rotation ?: 0
        else wm.defaultDisplay.rotation

    // ------------------------------------------------------------------ الخدمة الأمامية

    private fun startAsForeground() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, "MOBA Bot", NotificationManager.IMPORTANCE_LOW)
        )
        val stop = android.app.PendingIntent.getService(
            this, 0, Intent(this, OverlayService::class.java).setAction(ACTION_STOP),
            android.app.PendingIntent.FLAG_IMMUTABLE,
        )
        val n: Notification = NotificationCompat.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_bot)
            .setContentTitle("MOBA Bot يعمل")
            .setContentText("النافذة العائمة نشطة")
            .addAction(0, "إغلاق", stop)
            .setOngoing(true)
            .build()
        ServiceCompat.startForeground(
            this, 1, n,
            if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0,
        )
    }

    companion object {
        const val CHANNEL = "bot"
        const val ACTION_STOP = "com.mobabot.STOP"
        const val PREFS = "bot"
        const val KEY_ROTATION = "compensate_rotation"

        fun start(ctx: Context) = ctx.startForegroundService(Intent(ctx, OverlayService::class.java))
        fun stop(ctx: Context) = ctx.stopService(Intent(ctx, OverlayService::class.java))
    }
}
