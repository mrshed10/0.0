package com.routerremote.daemon

import android.annotation.SuppressLint
import android.os.Build
import android.os.IBinder
import android.os.Looper
import org.lsposed.hiddenapibypass.HiddenApiBypass

/**
 * Reflection helpers for hidden framework services. app_process does not enforce hidden-API
 * policy, but HiddenApiBypass is applied anyway so the same code also works if a future
 * Android release starts enforcing it for non-zygote processes.
 */
@SuppressLint("PrivateApi", "DiscouragedPrivateApi")
object Hidden {
    fun prepare() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                HiddenApiBypass.addHiddenApiExemptions("")
                Log.i("HiddenApiBypass: exemptions applied")
            } catch (t: Throwable) {
                Log.w("HiddenApiBypass unavailable (not needed under app_process)", t)
            }
        }
        // Some framework code paths expect a main Looper and a current ActivityThread.
        try {
            @Suppress("DEPRECATION")
            if (Looper.getMainLooper() == null) Looper.prepareMainLooper()
        } catch (t: Throwable) {
            Log.w("prepareMainLooper", t)
        }
        try {
            val at = Class.forName("android.app.ActivityThread")
            val ctor = at.getDeclaredConstructor().apply { isAccessible = true }
            val thread = ctor.newInstance()
            at.getDeclaredField("sCurrentActivityThread").apply { isAccessible = true }.set(null, thread)
            at.getDeclaredField("mSystemThread").apply { isAccessible = true }.setBoolean(thread, true)
        } catch (t: Throwable) {
            Log.w("ActivityThread workaround skipped", t)
        }
    }

    fun service(name: String): IBinder? = try {
        Class.forName("android.os.ServiceManager").getMethod("getService", String::class.java)
            .invoke(null, name) as IBinder?
    } catch (t: Throwable) {
        Log.w("ServiceManager.getService($name)", t); null
    }

    /** IFoo.Stub.asInterface(ServiceManager.getService(name)). */
    fun iface(name: String, stubInterface: String): Any? {
        val binder = service(name) ?: return null
        return try {
            Class.forName("$stubInterface\$Stub").getMethod("asInterface", IBinder::class.java).invoke(null, binder)
        } catch (t: Throwable) {
            Log.w("asInterface($stubInterface)", t); null
        }
    }

    fun myPackages(): Array<String> {
        val uid = android.os.Process.myUid()
        try {
            val pm = iface("package", "android.content.pm.IPackageManager")
            @Suppress("UNCHECKED_CAST")
            val pk = pm?.javaClass?.getMethod("getPackagesForUid", Int::class.javaPrimitiveType)?.invoke(pm, uid) as Array<String>?
            if (!pk.isNullOrEmpty()) return pk
        } catch (_: Throwable) {}
        return when (uid) {
            1000 -> arrayOf("android")
            else -> arrayOf("com.android.shell")
        }
    }
}
