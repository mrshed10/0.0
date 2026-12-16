package com.routerremote.daemon

import android.annotation.SuppressLint

/** Logical size/rotation of the default display and the screen power state (hidden APIs). */
@SuppressLint("PrivateApi", "DiscouragedPrivateApi")
object DeviceState {
    data class Display(val width: Int, val height: Int, val rotation: Int, val layerStack: Int)

    private var dmg: Any? = null
    private var getInfo: java.lang.reflect.Method? = null
    private var power: Any? = null
    private var isInteractive: java.lang.reflect.Method? = null
    private var isInteractiveForDisplay = false

    @Synchronized
    fun display(displayId: Int = 0): Display? {
        try {
            if (dmg == null) {
                val cls = Class.forName("android.hardware.display.DisplayManagerGlobal")
                dmg = cls.getMethod("getInstance").invoke(null)
                getInfo = cls.getMethod("getDisplayInfo", Int::class.javaPrimitiveType)
            }
            val info = getInfo!!.invoke(dmg, displayId) ?: return null
            return toDisplay(info)
        } catch (t: Throwable) {
            Log.w("DisplayManagerGlobal.getDisplayInfo failed, trying IDisplayManager", t)
        }
        return try {
            val dm = Hidden.iface("display", "android.hardware.display.IDisplayManager") ?: return null
            val info = dm.javaClass.getMethod("getDisplayInfo", Int::class.javaPrimitiveType).invoke(dm, displayId) ?: return null
            toDisplay(info)
        } catch (t: Throwable) {
            Log.e("getDisplayInfo", t); null
        }
    }

    private fun toDisplay(info: Any): Display {
        val c = info.javaClass
        val w = c.getField("logicalWidth").getInt(info)
        val h = c.getField("logicalHeight").getInt(info)
        val rot = c.getField("rotation").getInt(info)
        val ls = try { c.getField("layerStack").getInt(info) } catch (_: Throwable) { 0 }
        return Display(w, h, rot, ls)
    }

    @Synchronized
    fun screenOn(): Boolean {
        try {
            if (power == null) {
                power = Hidden.iface("power", "android.os.IPowerManager")
                val pc = power!!.javaClass
                // Android 14+: isDisplayInteractive(displayId) (as scrcpy uses); older: isInteractive().
                val perDisplay = if (android.os.Build.VERSION.SDK_INT >= 34) {
                    try { pc.getMethod("isDisplayInteractive", Int::class.javaPrimitiveType) } catch (_: NoSuchMethodException) { null }
                } else null
                isInteractiveForDisplay = perDisplay != null
                isInteractive = perDisplay ?: pc.getMethod("isInteractive")
            }
            return if (isInteractiveForDisplay) isInteractive!!.invoke(power, 0) as Boolean
            else isInteractive!!.invoke(power) as Boolean
        } catch (t: Throwable) {
            return true
        }
    }
}
