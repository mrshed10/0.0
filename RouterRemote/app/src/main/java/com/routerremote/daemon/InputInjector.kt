package com.routerremote.daemon

import android.annotation.SuppressLint
import android.content.ClipData
import android.os.SystemClock
import android.view.InputDevice
import android.view.InputEvent
import android.view.KeyCharacterMap
import android.view.KeyEvent
import android.view.MotionEvent
import org.json.JSONObject
import java.lang.reflect.Method

/**
 * Direct input injection through InputManager(Global).injectInputEvent — no `input` shell
 * process, so a tap reaches the system in well under 10 ms. Coordinates arrive normalized (0..1)
 * relative to the mirrored screen and are mapped to the current logical display size.
 */
@SuppressLint("PrivateApi", "DiscouragedPrivateApi")
class InputInjector {
    private val manager: Any
    private val inject: Method

    init {
        // Android 14+ moved the implementation to InputManagerGlobal; older releases expose
        // InputManager.getInstance(). Last resort: the IInputManager binder interface itself.
        var found: Pair<Any, Method>? = null
        for (name in listOf("android.hardware.input.InputManagerGlobal", "android.hardware.input.InputManager")) {
            try {
                val cls = Class.forName(name)
                val inst = cls.getDeclaredMethod("getInstance").apply { isAccessible = true }.invoke(null) ?: continue
                found = inst to cls.getMethod("injectInputEvent", InputEvent::class.java, Int::class.javaPrimitiveType)
                Log.i("input: using ${cls.simpleName}.injectInputEvent")
                break
            } catch (t: Throwable) {
                Log.w("input: $name unavailable", t)
            }
        }
        if (found == null) {
            val im = Hidden.iface("input", "android.hardware.input.IInputManager")
                ?: throw IllegalStateException("no input manager")
            found = im to im.javaClass.getMethod("injectInputEvent", InputEvent::class.java, Int::class.javaPrimitiveType)
            Log.i("input: using IInputManager.injectInputEvent")
        }
        manager = found.first
        inject = found.second
    }

    private val kcm: KeyCharacterMap = KeyCharacterMap.load(KeyCharacterMap.VIRTUAL_KEYBOARD)

    // ---- multi-touch pointer state ----
    private class Pointer(val id: Int, var x: Float, var y: Float, var pressure: Float)
    private val pointers = ArrayList<Pointer>()
    private var downTime = 0L

    private fun inject(ev: InputEvent): Boolean = try {
        inject.invoke(manager, ev, MODE_ASYNC) as Boolean
    } catch (t: Throwable) {
        Log.w("injectInputEvent", t); false
    }

    fun handle(j: JSONObject) {
        when (j.optString("t")) {
            "touch" -> touch(j)
            "key" -> key(j)
            "text" -> text(j.optString("s"), false)
            "paste" -> text(j.optString("s"), true)
            "scroll" -> scroll(j)
            "power" -> power(j.optBoolean("on", true))
        }
    }

    private fun mapX(nx: Double, d: DeviceState.Display) = (nx.coerceIn(0.0, 1.0) * (d.width - 1)).toFloat()
    private fun mapY(ny: Double, d: DeviceState.Display) = (ny.coerceIn(0.0, 1.0) * (d.height - 1)).toFloat()

    @Synchronized
    private fun touch(j: JSONObject) {
        val d = DeviceState.display() ?: return
        val id = j.optInt("id", 0)
        val x = mapX(j.optDouble("x", 0.0), d)
        val y = mapY(j.optDouble("y", 0.0), d)
        val p = j.optDouble("p", 1.0).toFloat().coerceIn(0.01f, 1f)
        val now = SystemClock.uptimeMillis()
        when (j.optString("a")) {
            "d" -> {
                pointers.removeAll { it.id == id }
                if (pointers.isEmpty()) downTime = now
                pointers += Pointer(id, x, y, p)
                val idx = pointers.size - 1
                val action = if (pointers.size == 1) MotionEvent.ACTION_DOWN
                else MotionEvent.ACTION_POINTER_DOWN or (idx shl MotionEvent.ACTION_POINTER_INDEX_SHIFT)
                send(action, now)
            }
            "m" -> {
                val ptr = pointers.firstOrNull { it.id == id } ?: return
                ptr.x = x; ptr.y = y; ptr.pressure = p
                send(MotionEvent.ACTION_MOVE, now)
            }
            "u" -> {
                val idx = pointers.indexOfFirst { it.id == id }
                if (idx < 0) return
                pointers[idx].x = x; pointers[idx].y = y
                val action = if (pointers.size == 1) MotionEvent.ACTION_UP
                else MotionEvent.ACTION_POINTER_UP or (idx shl MotionEvent.ACTION_POINTER_INDEX_SHIFT)
                send(action, now)
                pointers.removeAt(idx)
            }
            "c" -> {
                if (pointers.isNotEmpty()) send(MotionEvent.ACTION_CANCEL, now)
                pointers.clear()
            }
        }
    }

    private fun send(action: Int, now: Long) {
        val n = pointers.size
        val props = Array(n) { i ->
            MotionEvent.PointerProperties().apply { id = i; toolType = MotionEvent.TOOL_TYPE_FINGER }
        }
        val coords = Array(n) { i ->
            MotionEvent.PointerCoords().apply {
                x = pointers[i].x; y = pointers[i].y; pressure = pointers[i].pressure; size = 1f
            }
        }
        val ev = MotionEvent.obtain(
            downTime, now, action, n, props, coords, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_TOUCHSCREEN, 0,
        )
        inject(ev)
        ev.recycle()
    }

    private fun scroll(j: JSONObject) {
        val d = DeviceState.display() ?: return
        val now = SystemClock.uptimeMillis()
        val props = arrayOf(MotionEvent.PointerProperties().apply { id = 0; toolType = MotionEvent.TOOL_TYPE_MOUSE })
        val coords = arrayOf(MotionEvent.PointerCoords().apply {
            x = mapX(j.optDouble("x", 0.5), d); y = mapY(j.optDouble("y", 0.5), d)
            setAxisValue(MotionEvent.AXIS_HSCROLL, j.optDouble("h", 0.0).toFloat().coerceIn(-10f, 10f))
            setAxisValue(MotionEvent.AXIS_VSCROLL, j.optDouble("v", 0.0).toFloat().coerceIn(-10f, 10f))
        })
        val ev = MotionEvent.obtain(now, now, MotionEvent.ACTION_SCROLL, 1, props, coords, 0, 0, 1f, 1f, 0, 0, InputDevice.SOURCE_MOUSE, 0)
        inject(ev)
        ev.recycle()
    }

    private val keyDown = HashMap<Int, Long>()

    private fun key(j: JSONObject) {
        val code = j.optInt("k", 0)
        if (code <= 0 || code > KeyEvent.getMaxKeyCode()) return
        val meta = j.optInt("m", 0)
        when (j.optString("a", "p")) {
            "d" -> keyEvent(KeyEvent.ACTION_DOWN, code, meta)
            "u" -> keyEvent(KeyEvent.ACTION_UP, code, meta)
            else -> { keyEvent(KeyEvent.ACTION_DOWN, code, meta); keyEvent(KeyEvent.ACTION_UP, code, meta) }
        }
    }

    fun keyEvent(action: Int, code: Int, meta: Int = 0): Boolean {
        val now = SystemClock.uptimeMillis()
        val down = if (action == KeyEvent.ACTION_DOWN) now.also { keyDown[code] = it } else keyDown.remove(code) ?: now
        val ev = KeyEvent(down, now, action, code, 0, meta, KeyCharacterMap.VIRTUAL_KEYBOARD, 0, 0, InputDevice.SOURCE_KEYBOARD)
        return inject(ev)
    }

    fun press(code: Int) { keyEvent(KeyEvent.ACTION_DOWN, code); keyEvent(KeyEvent.ACTION_UP, code) }

    private fun power(on: Boolean) {
        val interactive = DeviceState.screenOn()
        if (on && !interactive) press(KeyEvent.KEYCODE_WAKEUP)
        else if (!on && interactive) press(KeyEvent.KEYCODE_SLEEP)
    }

    /**
     * ASCII goes through the virtual keyboard key map (works in every field, incl. the lock
     * screen PIN). Anything else (Arabic, emoji…) is placed on the clipboard and pasted.
     */
    private fun text(s: String, forcePaste: Boolean) {
        if (s.isEmpty()) return
        if (!forcePaste) {
            val events = kcm.getEvents(s.toCharArray())
            if (events != null) {
                for (e in events) inject(e)
                return
            }
        }
        if (setClipboard(s)) press(KeyEvent.KEYCODE_PASTE)
        else {
            // Clipboard unavailable: type what the key map can produce, char by char.
            for (ch in s) kcm.getEvents(charArrayOf(ch))?.forEach { inject(it) }
        }
    }

    private var clipboard: Any? = null

    private fun setClipboard(text: String): Boolean {
        try {
            if (clipboard == null) clipboard = Hidden.iface("clipboard", "android.content.IClipboard")
            val cb = clipboard ?: return false
            val clip = ClipData.newPlainText("router-remote", text)
            val pkg = Hidden.myPackages()[0]
            val userId = android.os.Process.myUid() / 100000
            for (m in cb.javaClass.methods) {
                if (m.name != "setPrimaryClip") continue
                val types = m.parameterTypes
                var strings = 0; var ints = 0
                val args = Array<Any?>(types.size) { i ->
                    when (types[i]) {
                        ClipData::class.java -> clip
                        String::class.java -> if (strings++ == 0) pkg else null // package, attributionTag
                        Int::class.javaPrimitiveType -> if (ints++ == 0) userId else 0 // userId, deviceId
                        else -> null
                    }
                }
                try {
                    m.invoke(cb, *args)
                    return true
                } catch (t: Throwable) {
                    Log.w("setPrimaryClip(${types.size} args)", t)
                }
            }
        } catch (t: Throwable) {
            Log.w("clipboard", t)
        }
        return false
    }

    companion object {
        const val MODE_ASYNC = 0
    }
}
