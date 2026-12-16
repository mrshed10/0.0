package com.routerremote.daemon

import android.annotation.SuppressLint
import android.graphics.Rect
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.os.IBinder
import android.view.Surface

/**
 * Mirrors the physical display into an encoder input Surface without MediaProjection.
 *
 * Strategy order:
 *  1. DisplayManager.createVirtualDisplay(name, w, h, displayIdToMirror, surface) — static hidden
 *     API added in Android 14 (used by scrcpy on Android 14–16).
 *  2. SurfaceControl.createDisplay + setDisplaySurface/Projection/LayerStack — the classic path
 *     (Android ≤ 13, and still present on many 14+ builds). With uid 0/1000 it is created as a
 *     "secure" display so FLAG_SECURE windows are captured too.
 * When both fail, the caller falls back to the system `screenrecord` binary.
 */
@SuppressLint("PrivateApi", "DiscouragedPrivateApi")
class ScreenCapture(private val preferSecure: Boolean) {
    var method: String = "none"; private set
    private var virtualDisplay: VirtualDisplay? = null
    private var scDisplay: IBinder? = null

    fun start(surface: Surface, display: DeviceState.Display, videoW: Int, videoH: Int, displayId: Int = 0) {
        val errors = ArrayList<String>()
        val order = if (preferSecure) listOf(::trySurfaceControl, ::tryDisplayManager) else listOf(::tryDisplayManager, ::trySurfaceControl)
        for (s in order) {
            try {
                s(surface, display, videoW, videoH, displayId)
                Log.i("capture started with $method (${videoW}x$videoH from ${display.width}x${display.height})")
                return
            } catch (t: Throwable) {
                errors += Log.describe(t)
                Log.w("capture strategy failed", t)
                stop()
            }
        }
        throw IllegalStateException("all capture strategies failed: $errors")
    }

    private fun tryDisplayManager(surface: Surface, d: DeviceState.Display, w: Int, h: Int, displayId: Int) {
        val m = DisplayManager::class.java.getMethod(
            "createVirtualDisplay", String::class.java, Int::class.javaPrimitiveType,
            Int::class.javaPrimitiveType, Int::class.javaPrimitiveType, Surface::class.java,
        )
        virtualDisplay = m.invoke(null, "router-remote", w, h, displayId, surface) as VirtualDisplay
        method = "DisplayManager(mirror)"
    }

    private fun trySurfaceControl(surface: Surface, d: DeviceState.Display, w: Int, h: Int, displayId: Int) {
        val sc = Class.forName("android.view.SurfaceControl")
        val secure = preferSecure
        val token = sc.getMethod("createDisplay", String::class.java, Boolean::class.javaPrimitiveType)
            .invoke(null, "router-remote", secure) as IBinder
        scDisplay = token
        sc.getMethod("openTransaction").invoke(null)
        try {
            sc.getMethod("setDisplaySurface", IBinder::class.java, Surface::class.java).invoke(null, token, surface)
            sc.getMethod(
                "setDisplayProjection", IBinder::class.java, Int::class.javaPrimitiveType, Rect::class.java, Rect::class.java,
            ).invoke(null, token, 0, Rect(0, 0, d.width, d.height), Rect(0, 0, w, h))
            sc.getMethod("setDisplayLayerStack", IBinder::class.java, Int::class.javaPrimitiveType).invoke(null, token, d.layerStack)
        } finally {
            sc.getMethod("closeTransaction").invoke(null)
        }
        method = if (secure) "SurfaceControl(secure)" else "SurfaceControl"
    }

    fun stop() {
        try { virtualDisplay?.release() } catch (_: Throwable) {}
        virtualDisplay = null
        scDisplay?.let {
            try {
                Class.forName("android.view.SurfaceControl").getMethod("destroyDisplay", IBinder::class.java).invoke(null, it)
            } catch (_: Throwable) {}
        }
        scDisplay = null
    }
}
