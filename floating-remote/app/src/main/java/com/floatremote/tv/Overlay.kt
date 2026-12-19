package com.floatremote.tv

import android.content.Intent
import android.graphics.PixelFormat
import android.graphics.drawable.Drawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.util.DisplayMetrics
import android.view.FocusFinder
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.AdapterView
import android.widget.BaseAdapter
import android.widget.GridView
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.hypot

/**
 * الأيقونة العائمة + القائمة السريعة. تُرسم كنافذة TYPE_ACCESSIBILITY_OVERLAY من داخل الخدمة،
 * ومع الرجوع إلى TYPE_APPLICATION_OVERLAY (SYSTEM_ALERT_WINDOW) إن لزم.
 * تُحرَّر كل عناصر القائمة من الذاكرة عند إغلاقها.
 */
class Overlay(private val svc: RemoteService) {
    private val wm = svc.getSystemService(WindowManager::class.java)
    private val h = Handler(Looper.getMainLooper())
    private val density = svc.resources.displayMetrics.density
    private fun px(dp: Int) = (dp * density).toInt()

    private var icon: View? = null
    private var iconLp: WindowManager.LayoutParams? = null
    private var docked = false
    private var undockX = 0

    private var panel: ViewGroup? = null
    private var grid: GridView? = null
    val panelOpen get() = panel != null

    private val fadeIcon = Runnable { fadeIconNow() }
    private val fadePanel = Runnable {
        panel?.animate()?.alpha(Prefs.fadeAlpha.coerceAtLeast(15) / 100f)?.setDuration(400)
    }

    private fun screen(): DisplayMetrics = DisplayMetrics().also {
        @Suppress("DEPRECATION") wm.defaultDisplay.getRealMetrics(it)
    }

    private fun params(w: Int, h: Int, flags: Int) = WindowManager.LayoutParams(
        w, h, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, flags, PixelFormat.TRANSLUCENT,
    )

    private fun add(v: View, lp: WindowManager.LayoutParams): Boolean = try {
        wm.addView(v, lp); true
    } catch (e: Exception) {
        if (Build.VERSION.SDK_INT >= 26 && Settings.canDrawOverlays(svc)) try {
            lp.type = WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            wm.addView(v, lp); true
        } catch (e2: Exception) { false } else false
    }

    private fun remove(v: View?) {
        if (v != null) runCatching { wm.removeViewImmediate(v) }
    }

    fun refresh() {
        if (Prefs.showIcon && !Prefs.paused) showIcon() else hideIcon()
    }

    fun destroy() {
        h.removeCallbacksAndMessages(null)
        closePanel()
        hideIcon()
    }

    // ------------------------------------------------------------------ الأيقونة

    private fun hideIcon() {
        h.removeCallbacks(fadeIcon)
        remove(icon)
        icon = null
        iconLp = null
        docked = false
    }

    private fun showIcon() {
        hideIcon()
        val size = px(Prefs.iconDp)
        val sc = screen()
        val v = ImageView(svc).apply {
            setImageResource(R.drawable.ic_float)
            setBackgroundResource(R.drawable.bg_icon)
            val p = size / 4
            setPadding(p, p, p, p)
            contentDescription = "القائمة العائمة"
        }
        val lp = params(
            size, size,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
        ).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = if (Prefs.iconX >= 0) Prefs.iconX.coerceIn(0, sc.widthPixels - size) else px(24)
            y = if (Prefs.iconY >= 0) Prefs.iconY.coerceIn(0, sc.heightPixels - size) else px(80)
        }
        attachIconInput(v, lp)
        if (add(v, lp)) {
            icon = v
            iconLp = lp
            wakeIcon()
        }
    }

    private fun attachIconInput(v: View, lp: WindowManager.LayoutParams) {
        val slop = ViewConfiguration.get(svc).scaledTouchSlop
        var sx = 0f; var sy = 0f; var ox = 0; var oy = 0; var dragging = false
        // لمس، ماوس، Air Mouse: نقرة = فتح القائمة، سحب = تحريك الأيقونة
        v.setOnTouchListener { _, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    undock(); wakeIcon()
                    sx = e.rawX; sy = e.rawY; ox = lp.x; oy = lp.y; dragging = false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = e.rawX - sx; val dy = e.rawY - sy
                    if (!dragging && hypot(dx, dy) > slop) dragging = true
                    if (dragging) { moveIcon(ox + dx.toInt(), oy + dy.toInt()); wakeIcon() }
                }
                MotionEvent.ACTION_UP -> {
                    if (dragging) savePos() else togglePanel()
                    wakeIcon()
                }
            }
            true
        }
        // المرور بالمؤشر يُظهرها، وعجلة التمرير تحرّكها (عمودياً، و Shift/أفقي أفقياً)
        v.setOnGenericMotionListener { _, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_HOVER_ENTER, MotionEvent.ACTION_HOVER_MOVE -> { undock(); wakeIcon(); true }
                MotionEvent.ACTION_SCROLL -> {
                    val vs = e.getAxisValue(MotionEvent.AXIS_VSCROLL)
                    val hs = e.getAxisValue(MotionEvent.AXIS_HSCROLL)
                    moveIcon(lp.x + (hs * px(40)).toInt(), lp.y - (vs * px(40)).toInt())
                    savePos(); wakeIcon(); true
                }
                else -> false
            }
        }
    }

    private fun moveIcon(x: Int, y: Int) {
        val v = icon ?: return
        val lp = iconLp ?: return
        val sc = screen()
        lp.x = x.coerceIn(0, sc.widthPixels - lp.width)
        lp.y = y.coerceIn(0, sc.heightPixels - lp.height)
        runCatching { wm.updateViewLayout(v, lp) }
    }

    private fun savePos() {
        iconLp?.let { Prefs.iconX = it.x; Prefs.iconY = it.y }
    }

    fun wakeIcon() {
        val v = icon ?: return
        v.animate().cancel()
        v.alpha = 1f
        h.removeCallbacks(fadeIcon)
        h.postDelayed(fadeIcon, Prefs.fadeSec * 1000L)
    }

    private fun fadeIconNow() {
        val v = icon ?: return
        v.animate().alpha(Prefs.fadeAlpha / 100f).setDuration(500)
        if (Prefs.dockOnFade) dock()
    }

    /** إخفاء جزئي: نصف الأيقونة خارج حافة الشاشة الأقرب. */
    private fun dock() {
        val v = icon ?: return
        val lp = iconLp ?: return
        if (docked) return
        val w = screen().widthPixels
        undockX = lp.x
        lp.x = if (lp.x + lp.width / 2 < w / 2) -lp.width / 2 else w - lp.width / 2
        docked = true
        runCatching { wm.updateViewLayout(v, lp) }
    }

    private fun undock() {
        val v = icon ?: return
        val lp = iconLp ?: return
        if (!docked) return
        docked = false
        lp.x = undockX
        runCatching { wm.updateViewLayout(v, lp) }
    }

    // ------------------------------------------------------------------ القائمة

    fun togglePanel() = if (panelOpen) closePanel() else openPanel()

    fun closePanel() {
        h.removeCallbacks(fadePanel)
        remove(panel)
        panel = null
        grid = null
        wakeIcon()
    }

    private fun wakePanel() {
        val p = panel ?: return
        p.animate().cancel()
        p.alpha = 1f
        h.removeCallbacks(fadePanel)
        h.postDelayed(fadePanel, Prefs.fadeSec * 1000L)
        wakeIcon()
    }

    fun openPanel() {
        if (panelOpen) return
        undock()
        val sc = screen()
        val root = object : LinearLayout(svc) {
            override fun dispatchKeyEvent(event: KeyEvent): Boolean {
                wakePanel()
                if (event.keyCode == KeyEvent.KEYCODE_BACK || event.keyCode == KeyEvent.KEYCODE_ESCAPE) {
                    if (event.action == KeyEvent.ACTION_UP) closePanel()
                    return true
                }
                return super.dispatchKeyEvent(event)
            }

            override fun dispatchTouchEvent(ev: MotionEvent): Boolean {
                wakePanel()
                if (ev.actionMasked == MotionEvent.ACTION_OUTSIDE) { closePanel(); return true }
                return super.dispatchTouchEvent(ev)
            }

            override fun dispatchGenericMotionEvent(ev: MotionEvent): Boolean {
                wakePanel()
                return super.dispatchGenericMotionEvent(ev)
            }
        }
        root.orientation = LinearLayout.VERTICAL
        root.layoutDirection = View.LAYOUT_DIRECTION_RTL
        root.setBackgroundResource(R.drawable.bg_panel)
        root.setPadding(px(20), px(14), px(20), px(10))

        root.addView(TextView(svc).apply {
            text = "مخصص الريموت العائم   •   OK للفتح • ضغطة مطولة أو MENU للتثبيت في المفضلة • رجوع/Esc للإغلاق"
            setTextColor(0xCCFFFFFF.toInt())
            textSize = 13f
            setPadding(0, 0, 0, px(8))
        })

        // صف الاختصارات
        val row = LinearLayout(svc).apply { orientation = LinearLayout.HORIZONTAL; layoutDirection = View.LAYOUT_DIRECTION_RTL }
        val shortcuts = listOf(
            "الواي فاي" to "WIFI", "الشبكة" to "NETWORK", "الإعدادات" to "SETTINGS",
            "HDMI 1" to "HDMI1", "HDMI 2" to "HDMI2", "Live TV" to "LIVETV", "تنظيف الذاكرة" to "CLEAN",
            (if (Prefs.paused) "تشغيل الخدمة" else "إيقاف مؤقت") to "PAUSE", "إعدادات المخصص" to "SELF",
        )
        shortcuts.forEach { (label, action) ->
            row.addView(chip(label) {
                closePanel()
                if (action == "SELF") Actions.start(svc, Intent(svc, SettingsActivity::class.java))
                else Actions.run(svc, action)
            })
        }
        root.addView(HorizontalScrollView(svc).apply {
            isHorizontalScrollBarEnabled = false
            addView(row)
        })

        // شبكة كل التطبيقات
        val adapter = AppAdapter(Apps.load(svc))
        val g = GridView(svc).apply {
            numColumns = GridView.AUTO_FIT
            columnWidth = px(118)
            stretchMode = GridView.STRETCH_COLUMN_WIDTH
            verticalSpacing = px(6)
            horizontalSpacing = px(6)
            setSelector(R.drawable.bg_item)
            isDrawSelectorOnTop = false
            this.adapter = adapter
            onItemClickListener = AdapterView.OnItemClickListener { _, _, pos, _ ->
                val pkg = adapter.items[pos].pkg
                closePanel()
                Actions.launchApp(svc, pkg)
            }
            onItemLongClickListener = AdapterView.OnItemLongClickListener { _, _, pos, _ ->
                toggleFav(adapter, pos); true
            }
            setOnKeyListener { _, code, ev ->
                if (code == KeyEvent.KEYCODE_MENU && ev.action == KeyEvent.ACTION_UP && selectedItemPosition >= 0) {
                    toggleFav(adapter, selectedItemPosition); true
                } else code == KeyEvent.KEYCODE_MENU
            }
        }
        root.addView(g, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f).apply { topMargin = px(10) })

        val lp = params(
            ViewGroup.LayoutParams.MATCH_PARENT, (sc.heightPixels * 0.62f).toInt(),
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH or
                WindowManager.LayoutParams.FLAG_DIM_BEHIND,
        ).apply {
            gravity = Gravity.BOTTOM
            dimAmount = 0.25f
        }
        if (!add(root, lp)) {
            Actions.toast(svc, "تعذر عرض القائمة العائمة — امنح صلاحية الظهور فوق التطبيقات")
            return
        }
        panel = root
        grid = g
        g.post { g.requestFocusFromTouch(); g.setSelection(0) }
        wakePanel()
    }

    private fun toggleFav(adapter: AppAdapter, pos: Int) {
        val app = adapter.items.getOrNull(pos) ?: return
        val added = Prefs.toggleFavorite(app.pkg)
        Actions.toast(svc, if (added) "تم تثبيت ${app.label} في المفضلة" else "أزيل ${app.label} من المفضلة")
        adapter.items = Apps.load(svc)
        adapter.notifyDataSetChanged()
        grid?.setSelection(adapter.items.indexOfFirst { it.pkg == app.pkg }.coerceAtLeast(0))
    }

    /**
     * الخدمة تستقبل الأزرار قبل أي نافذة، لذلك نمررها للقائمة يدوياً — يضمن عمل الريموت
     * والكيبورد حتى لو لم تحصل نافذة الطبقة على تركيز الإدخال في نظام CVTE.
     */
    fun panelKey(e: KeyEvent): Boolean {
        val root = panel ?: return false
        wakePanel()
        if (root.dispatchKeyEvent(e)) return true
        if (e.action == KeyEvent.ACTION_DOWN) {
            val dir = when (e.keyCode) {
                KeyEvent.KEYCODE_DPAD_UP -> View.FOCUS_UP
                KeyEvent.KEYCODE_DPAD_DOWN -> View.FOCUS_DOWN
                KeyEvent.KEYCODE_DPAD_LEFT -> View.FOCUS_LEFT
                KeyEvent.KEYCODE_DPAD_RIGHT -> View.FOCUS_RIGHT
                KeyEvent.KEYCODE_TAB -> if (e.isShiftPressed) View.FOCUS_BACKWARD else View.FOCUS_FORWARD
                else -> 0
            }
            if (dir != 0) {
                val cur = root.findFocus()
                val next = FocusFinder.getInstance().findNextFocus(root, cur, dir)
                if (next != null) next.requestFocusFromTouch() else if (cur == null) grid?.requestFocusFromTouch()
            }
        }
        return true
    }

    private fun chip(label: String, onClick: () -> Unit) = TextView(svc).apply {
        text = label
        setTextColor(0xFFFFFFFF.toInt())
        textSize = 15f
        setBackgroundResource(R.drawable.bg_item)
        setPadding(px(16), px(9), px(16), px(9))
        isFocusable = true
        isClickable = true
        setOnClickListener { onClick() }
        layoutParams = LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT)
            .apply { marginEnd = px(8) }
    }

    private inner class AppAdapter(var items: List<Apps.App>) : BaseAdapter() {
        private val icons = HashMap<String, Drawable?>()
        override fun getCount() = items.size
        override fun getItem(p: Int) = items[p]
        override fun getItemId(p: Int) = p.toLong()

        override fun getView(p: Int, convert: View?, parent: ViewGroup): View {
            val cell = (convert as? LinearLayout) ?: LinearLayout(svc).apply {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER_HORIZONTAL
                setPadding(px(6), px(8), px(6), px(6))
                addView(ImageView(svc), LinearLayout.LayoutParams(px(52), px(52)))
                addView(TextView(svc).apply {
                    setTextColor(0xFFFFFFFF.toInt())
                    textSize = 13f
                    gravity = Gravity.CENTER
                    maxLines = 2
                    ellipsize = TextUtils.TruncateAt.END
                })
            }
            val app = items[p]
            val fav = app.pkg in Prefs.favorites
            (cell.getChildAt(0) as ImageView).setImageDrawable(
                icons.getOrPut(app.pkg) { runCatching { app.ri.loadIcon(svc.packageManager) }.getOrNull() },
            )
            (cell.getChildAt(1) as TextView).text = if (fav) "★ ${app.label}" else app.label
            return cell
        }
    }
}
