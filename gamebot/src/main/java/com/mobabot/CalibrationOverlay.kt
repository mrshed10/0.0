package com.mobabot

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.mobabot.bot.LayoutStore
import com.mobabot.bot.PctPoint

/**
 * شاشة ضبط شفافة فوق اللعبة: دوائر قابلة للسحب لكل زر (العصا، الهجوم، المهارات، العودة).
 * ضع كل دائرة فوق الزر الحقيقي ثم اضغط "حفظ". تُحفظ المواقع كنسب مئوية من الشاشة.
 */
class CalibrationOverlay(
    private val ctx: Context,
    private val wm: WindowManager,
    private val onDone: () -> Unit,
) {
    private var root: FrameLayout? = null
    private val markers = LinkedHashMap<String, TextView>()

    @SuppressLint("ClickableViewAccessibility", "SetTextI18n")
    fun show() {
        val d = ctx.resources.displayMetrics.density
        fun dp(v: Int) = (v * d).toInt()
        val (sw, sh) = screenSize()
        val size = dp(54)

        val frame = FrameLayout(ctx).apply { setBackgroundColor(Color.argb(70, 0, 0, 0)) }

        val current = LayoutStore.points(LayoutStore.load(ctx))
        for ((key, p) in current) {
            val m = TextView(ctx).apply {
                text = LayoutStore.label(key)
                setTextColor(Color.WHITE)
                textSize = 11f
                gravity = Gravity.CENTER
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(Color.argb(140, 255, 152, 0))
                    setStroke(dp(2), Color.WHITE)
                }
                x = p.x * sw - size / 2f
                y = p.y * sh - size / 2f
            }
            var ox = 0f; var oy = 0f
            m.setOnTouchListener { v, e ->
                when (e.action) {
                    MotionEvent.ACTION_DOWN -> { ox = v.x - e.rawX; oy = v.y - e.rawY }
                    MotionEvent.ACTION_MOVE -> { v.x = e.rawX + ox; v.y = e.rawY + oy }
                }
                true
            }
            frame.addView(m, FrameLayout.LayoutParams(size, size))
            markers[key] = m
        }

        val bar = LinearLayout(ctx).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(dp(8), dp(6), dp(8), dp(6))
            background = GradientDrawable().apply { cornerRadius = dp(10).toFloat(); setColor(Color.argb(220, 20, 20, 20)) }
        }
        fun btn(t: String, c: Int, f: () -> Unit) = Button(ctx).apply {
            text = t; setTextColor(Color.WHITE); textSize = 12f
            minHeight = 0; minimumHeight = 0
            background = GradientDrawable().apply { cornerRadius = dp(8).toFloat(); setColor(c) }
            setOnClickListener { f() }
        }
        val lp = LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, dp(34)).apply { marginStart = dp(4); marginEnd = dp(4) }
        bar.addView(TextView(ctx).apply { text = "اسحب كل دائرة فوق زرها  "; setTextColor(Color.WHITE); textSize = 12f })
        bar.addView(btn("حفظ", Color.rgb(56, 142, 60)) { save(size) }, lp)
        bar.addView(btn("افتراضي", Color.rgb(97, 97, 97)) { LayoutStore.reset(ctx); dismiss() }, lp)
        bar.addView(btn("إلغاء", Color.rgb(120, 40, 40)) { dismiss() }, lp)
        frame.addView(bar, FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.TOP or Gravity.CENTER_HORIZONTAL,
        ).apply { topMargin = dp(8) })

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            if (Build.VERSION.SDK_INT >= 28) {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
        wm.addView(frame, params)
        root = frame
    }

    private fun save(size: Int) {
        val r = root ?: return
        val (sw, sh) = screenSize()
        // نحوّل من إحداثيات النافذة إلى إحداثيات الشاشة الحقيقية (قد تُزاح النافذة بسبب النتوء)
        val loc = IntArray(2).also { r.getLocationOnScreen(it) }
        val pts = markers.mapValues { (_, v) ->
            PctPoint((loc[0] + v.x + size / 2f) / sw, (loc[1] + v.y + size / 2f) / sh)
        }
        LayoutStore.save(ctx, pts)
        dismiss()
    }

    fun dismiss() {
        root?.let { runCatching { wm.removeView(it) } }
        root = null
        onDone()
    }

    @Suppress("DEPRECATION")
    private fun screenSize(): Pair<Int, Int> =
        if (Build.VERSION.SDK_INT >= 30) wm.currentWindowMetrics.bounds.let { it.width() to it.height() }
        else android.graphics.Point().also { wm.defaultDisplay.getRealSize(it) }.let { it.x to it.y }
}
