package com.hotspotguard.core

import android.util.Log

/**
 * Logging that can never throw. Core classes (firewall, root shell, sniffer) also run in JVM
 * integration tests where android.util.Log may be a stub or unlinked native code.
 */
object L {
    fun i(tag: String, msg: String) { runCatching { Log.i(tag, msg) } }
    fun w(tag: String, msg: String, t: Throwable? = null) { runCatching { Log.w(tag, msg, t) } }
    fun e(tag: String, msg: String, t: Throwable? = null) { runCatching { Log.e(tag, msg, t) } }
}
