package com.mobabot

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.mobabot.root.RootShell

/** شاشة الإعداد: تطلب الروت فوراً ثم إذن الظهور فوق التطبيقات، وتشغّل النافذة العائمة. */
class MainActivity : Activity() {

    private lateinit var rootStatus: TextView
    private lateinit var overlayStatus: TextView
    private var hasRoot = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(buildUi())
        window.decorView.layoutDirection = View.LAYOUT_DIRECTION_RTL

        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)

        requestRoot()
    }

    override fun onResume() {
        super.onResume()
        refreshOverlayStatus()
    }

    @SuppressLint("SetTextI18n")
    private fun requestRoot() {
        rootStatus.text = "صلاحية الروت: جارٍ الطلب…"
        Thread {
            val ok = RootShell.requestRoot()
            runOnUiThread {
                hasRoot = ok
                rootStatus.text = if (ok) "صلاحية الروت: ✔ ممنوحة" else "صلاحية الروت: ✘ مرفوضة أو غير متاحة"
                rootStatus.setTextColor(if (ok) Color.rgb(46, 125, 50) else Color.rgb(198, 40, 40))
                if (ok && !Settings.canDrawOverlays(this)) openOverlaySettings()
            }
        }.start()
    }

    @SuppressLint("SetTextI18n")
    private fun refreshOverlayStatus() {
        val ok = Settings.canDrawOverlays(this)
        overlayStatus.text = if (ok) "الظهور فوق التطبيقات: ✔ ممنوح" else "الظهور فوق التطبيقات: ✘ غير ممنوح"
        overlayStatus.setTextColor(if (ok) Color.rgb(46, 125, 50) else Color.rgb(198, 40, 40))
    }

    private fun openOverlaySettings() {
        startActivity(
            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))
        )
    }

    @SuppressLint("SetTextI18n")
    private fun buildUi(): View {
        val d = resources.displayMetrics.density
        fun dp(v: Int) = (v * d).toInt()
        val col = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20), dp(28), dp(20), dp(20))
            gravity = Gravity.START
        }
        fun text(s: String, size: Float = 15f) = TextView(this).apply {
            text = s; textSize = size; setPadding(0, dp(6), 0, dp(6))
        }
        fun button(s: String, onClick: () -> Unit) = Button(this).apply {
            text = s; setOnClickListener { onClick() }
        }

        col.addView(text("MOBA Bot — مساعد لعب عائم", 22f))
        rootStatus = text("صلاحية الروت: …")
        overlayStatus = text("الظهور فوق التطبيقات: …")
        col.addView(rootStatus)
        col.addView(overlayStatus)
        col.addView(button("إعادة طلب الروت") { requestRoot() })
        col.addView(button("منح إذن الظهور فوق التطبيقات") { openOverlaySettings() })

        val prefs = getSharedPreferences(OverlayService.PREFS, MODE_PRIVATE)
        col.addView(CheckBox(this).apply {
            text = "تعويض دوران الشاشة في إحداثيات اللمس (عطّله إن كانت اللمسات في مكان خاطئ على المحاكي)"
            isChecked = prefs.getBoolean(OverlayService.KEY_ROTATION, true)
            setOnCheckedChangeListener { _, c -> prefs.edit().putBoolean(OverlayService.KEY_ROTATION, c).apply() }
        })

        col.addView(button("تشغيل النافذة العائمة") {
            when {
                !hasRoot -> requestRoot()
                !Settings.canDrawOverlays(this) -> openOverlaySettings()
                else -> { OverlayService.start(this); moveTaskToBack(true) }
            }
        })
        col.addView(button("إغلاق النافذة العائمة") { OverlayService.stop(this) })
        col.addView(text(
            "تنبيه: استخدام البوتات في المباريات الجماعية مخالف لشروط معظم الألعاب وقد يؤدي إلى حظر الحساب، " +
                "ويُفسد اللعب على لاعبين حقيقيين. يُنصح باستخدامه في المباريات ضد الذكاء الاصطناعي أو الغرف المخصصة فقط.",
            12f,
        ).apply { setTextColor(Color.GRAY) })
        return ScrollView(this).apply { addView(col) }
    }
}
