package com.floatremote.tv

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Intent
import android.content.res.Configuration
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * الخدمة الوحيدة في التطبيق: تلتقط الأزرار قبل وصولها للتطبيقات (flagRequestFilterKeyEvents)
 * وتستضيف الواجهة العائمة. تبدأ تلقائياً مع إقلاع الشاشة لأنها خدمة إمكانية وصول مفعّلة.
 */
class RemoteService : AccessibilityService() {

    companion object {
        const val TAG = "FRemote"
        private const val LONG_MS = 600L
        private const val DOUBLE_MS = 350L

        @Volatile var instance: RemoteService? = null
            private set

        /** عند ضبطه: يُلتقط الزر التالي لشاشة "تعلّم الزر" بدلاً من تنفيذه. */
        @Volatile var learn: ((KeyEvent) -> Unit)? = null

        /** آخر الأزرار التي وصلت للخدمة (للتشخيص — الخطوة 1). */
        val log = ArrayDeque<String>()
    }

    var overlay: Overlay? = null
        private set

    private val h = Handler(Looper.getMainLooper())
    private val swallowUp = HashSet<String>()
    private val time = SimpleDateFormat("HH:mm:ss", Locale.US)

    private var longId: String? = null
    private var longFired = false
    private var pendingId: String? = null
    private var pendingCode = 0

    private val longR = Runnable {
        val m = longId?.let { Prefs.find(it, Prefs.LONG) } ?: return@Runnable
        longFired = true
        exec(m)
    }
    private val singleR = Runnable {
        val id = pendingId ?: return@Runnable
        pendingId = null
        single(id, pendingCode)
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        Prefs.init(this)
        instance = this
        serviceInfo = serviceInfo.apply { flags = flags or AccessibilityServiceInfo.FLAG_REQUEST_FILTER_KEY_EVENTS }
        overlay = Overlay(this).also { it.refresh() }
        Log.i(TAG, "service connected")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit
    override fun onInterrupt() = Unit

    override fun onUnbind(intent: Intent?): Boolean {
        shutdown()
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        shutdown()
        super.onDestroy()
    }

    private fun shutdown() {
        h.removeCallbacksAndMessages(null)
        overlay?.destroy()
        overlay = null
        instance = null
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        overlay?.refresh()
    }

    fun onPrefsChanged() = overlay?.refresh()

    private fun record(e: KeyEvent) {
        val name = Keys.name(e.keyCode, e.scanCode)
        val line = "${time.format(Date())}  $name  keyCode=${e.keyCode} scanCode=${e.scanCode}  [${e.device?.name ?: "?"}]"
        synchronized(log) {
            log.addFirst(line)
            while (log.size > 30) log.removeLast()
        }
        // يقرأه سكربت tools/scan_keys.sh لمعرفة الأزرار التي تصل للخدمة
        Log.i(TAG, "KEY code=${e.keyCode} scan=${e.scanCode} name=${KeyEvent.keyCodeToString(e.keyCode)}")
    }

    override fun onKeyEvent(e: KeyEvent): Boolean {
        val id = Keys.id(e)
        val down = e.action == KeyEvent.ACTION_DOWN
        if (down && e.repeatCount == 0) record(e)

        if (!down && swallowUp.remove(id)) return true
        if (Keys.isPower(e.keyCode)) return false // الطاقة لا تُمس أبداً

        // وضع "تعلّم الزر"
        learn?.let { cb ->
            if (down && e.repeatCount == 0) {
                learn = null
                swallowUp.add(id)
                val copy = KeyEvent(e)
                h.post { cb(copy) }
            }
            return true
        }

        // القائمة العائمة مفتوحة: كل التنقل (أسهم/OK/رجوع/Esc/Tab) يذهب إليها، والصوت يمر للنظام
        val ov = overlay
        if (ov != null && ov.panelOpen) {
            if (Prefs.find(id, Prefs.SINGLE)?.action == "MENU") {
                if (!down) ov.closePanel()
                return true
            }
            if (Keys.isVolume(e.keyCode)) return false
            return ov.panelKey(e)
        }

        if (Prefs.paused && Prefs.mappings().none { it.keyId == id && it.action == "PAUSE" }) return false
        if (Keys.isProtected(e.keyCode)) return false
        if (!Prefs.hasAny(id)) return false
        return handlePress(e, id)
    }

    /** يميّز بين الضغطة الواحدة والمزدوجة والمطولة. */
    private fun handlePress(e: KeyEvent, id: String): Boolean {
        if (e.action == KeyEvent.ACTION_DOWN) {
            if (e.repeatCount == 0) {
                h.removeCallbacks(longR)
                longFired = false
                longId = id
                if (Prefs.find(id, Prefs.LONG) != null) h.postDelayed(longR, LONG_MS)
            }
            return true
        }
        if (e.action != KeyEvent.ACTION_UP) return true

        h.removeCallbacks(longR)
        if (longFired && longId == id) {
            longFired = false
            return true
        }
        val dbl = Prefs.find(id, Prefs.DOUBLE)
        if (dbl == null) {
            single(id, e.keyCode)
        } else if (pendingId == id) {
            h.removeCallbacks(singleR)
            pendingId = null
            exec(dbl)
        } else {
            if (pendingId != null) { h.removeCallbacks(singleR); singleR.run() }
            pendingId = id
            pendingCode = e.keyCode
            h.postDelayed(singleR, DOUBLE_MS)
        }
        return true
    }

    private fun single(id: String, code: Int) {
        val m = Prefs.find(id, Prefs.SINGLE)
        if (m != null) exec(m) else Actions.passthrough(this, code)
    }

    private fun exec(m: Mapping) {
        Log.i(TAG, "run ${m.action} for ${m.keyId}/${m.mode}")
        Actions.run(this, m.action, m.arg)
    }
}
