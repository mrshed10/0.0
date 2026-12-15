package com.hotspotguard.root

import kotlinx.coroutines.Dispatchers
import com.hotspotguard.core.L
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.BufferedReader
import java.io.InputStreamReader
import java.io.OutputStreamWriter
import java.util.UUID

data class ShellResult(val code: Int, val out: String) {
    val ok get() = code == 0
    val lines get() = out.lines().filter { it.isNotBlank() }
}

/**
 * One long-lived `su` process. Commands are written to its stdin and delimited by a random end
 * marker that carries the exit status, so many small root commands cost one process total.
 * Calls are serialized by a mutex; a hung command kills and transparently respawns the shell.
 */
object RootShell {
    private const val TAG = "RootShell"
    private val mutex = Mutex()
    private var process: Process? = null
    private var writer: OutputStreamWriter? = null
    private var reader: BufferedReader? = null

    @Volatile
    var available: Boolean? = null
        private set

    private fun spawn() {
        val p = ProcessBuilder("su").redirectErrorStream(true).start()
        process = p
        writer = OutputStreamWriter(p.outputStream, Charsets.UTF_8)
        reader = BufferedReader(InputStreamReader(p.inputStream, Charsets.UTF_8))
        // Predictable environment for parsing.
        writer!!.write("export LC_ALL=C PATH=/system/bin:/system/xbin:/vendor/bin:/apex/com.android.runtime/bin:\$PATH\n")
        writer!!.flush()
    }

    private fun kill() {
        runCatching { writer?.close() }
        runCatching { process?.destroy() }
        process = null; writer = null; reader = null
    }

    /** Runs [script] (may be multi-line) as root; stderr is merged into the output. */
    suspend fun run(script: String, timeoutMs: Long = 20_000): ShellResult = mutex.withLock {
        withContext(Dispatchers.IO) {
            coroutineScope {
                // readLine() is blocking and not cancellable: a watchdog kills the shell instead,
                // which unblocks the read; the next call respawns a fresh shell.
                var timedOut = false
                val watchdog = launch(Dispatchers.Default) {
                    delay(timeoutMs)
                    timedOut = true
                    runCatching { process?.destroy() }
                }
                val result = runLocked(script)
                watchdog.cancel()
                if (timedOut) {
                    L.w(TAG, "root command timed out; shell respawns on next call")
                    kill()
                    available = null
                    ShellResult(124, "timeout")
                } else result
            }
        }
    }

    private fun runLocked(script: String): ShellResult {
        try {
            if (process?.isAlive != true) spawn()
            val marker = "__HG_END_${UUID.randomUUID().toString().replace("-", "")}__"
            val w = writer!!
            w.write("{\n$script\n} </dev/null 2>&1\necho \"$marker\$?\"\n")
            w.flush()
            val sb = StringBuilder()
            val r = reader!!
            while (true) {
                val line = r.readLine() ?: run {
                    kill()
                    available = false
                    return ShellResult(127, sb.toString().ifEmpty { "su unavailable" })
                }
                val idx = line.indexOf(marker)
                if (idx >= 0) {
                    if (idx > 0) sb.append(line, 0, idx).append('\n')
                    val code = line.substring(idx + marker.length).trim().toIntOrNull() ?: 1
                    return ShellResult(code, sb.toString().trimEnd())
                }
                sb.append(line).append('\n')
            }
        } catch (e: Exception) {
            L.w(TAG, "root command failed", e)
            kill()
            available = false
            return ShellResult(126, e.message ?: "error")
        }
    }

    /** True when `su` grants uid 0. Triggers the Magisk prompt on first use. */
    suspend fun checkRoot(): Boolean {
        val r = run("id -u", timeoutMs = 30_000)
        val ok = r.ok && r.out.lines().any { it.trim() == "0" }
        available = ok
        return ok
    }

    fun quote(s: String): String = "'" + s.replace("'", "'\\''") + "'"
}
