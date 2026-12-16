package com.routerremote.daemon

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Daemon logging: stdout is read by the app; the active session also receives D_LOG packets. */
object Log {
    @Volatile var sink: ((String) -> Unit)? = null
    private val fmt = SimpleDateFormat("HH:mm:ss", Locale.US)

    fun i(msg: String) = emit("I", msg)
    fun w(msg: String, t: Throwable? = null) = emit("W", msg + (t?.let { ": " + describe(it) } ?: ""))
    fun e(msg: String, t: Throwable? = null) = emit("E", msg + (t?.let { ": " + describe(it) } ?: ""))

    fun describe(t: Throwable): String {
        var c: Throwable = t
        while (c is java.lang.reflect.InvocationTargetException && c.cause != null) c = c.cause!!
        return "${c.javaClass.simpleName}: ${c.message}"
    }

    @Synchronized
    private fun emit(level: String, msg: String) {
        val line = "${fmt.format(Date())} $level $msg"
        println(line)
        System.out.flush()
        try { sink?.invoke(line) } catch (_: Throwable) {}
    }
}
