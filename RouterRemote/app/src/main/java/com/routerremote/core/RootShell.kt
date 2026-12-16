package com.routerremote.core

import java.util.concurrent.TimeUnit

/**
 * Runs commands through Magisk `su`.
 *
 * Hard rule of this app: it never touches the firewall. Any command mentioning iptables/nft (or
 * the HOTSPOT_GUARD / SocialGate chains) is refused here, so neither a bug nor a web request can
 * modify or flush FORWARD, HOTSPOT_GUARD or SocialGate rules.
 */
object RootShell {
    data class Result(val code: Int, val out: String, val err: String) {
        val ok get() = code == 0
    }

    private val FORBIDDEN = Regex("(?i)(iptables|ip6tables|\\bnft\\b|xtables|HOTSPOT_GUARD|socialgate_|\\bFORWARD\\b)")

    fun isForbidden(cmd: String) = FORBIDDEN.containsMatchIn(cmd)

    fun run(cmd: String, timeoutSec: Long = 15): Result {
        require(!isForbidden(cmd)) { "firewall commands are not allowed" }
        return try {
            val p = ProcessBuilder("su", "-c", cmd).start()
            p.outputStream.close()
            val out = StringBuilder(); val err = StringBuilder()
            val t1 = Thread { out.append(p.inputStream.bufferedReader().readText()) }.apply { start() }
            val t2 = Thread { err.append(p.errorStream.bufferedReader().readText()) }.apply { start() }
            if (!p.waitFor(timeoutSec, TimeUnit.SECONDS)) {
                p.destroy()
                return Result(-2, out.toString(), "timeout")
            }
            t1.join(1000); t2.join(1000)
            Result(p.exitValue(), out.toString(), err.toString())
        } catch (t: Throwable) {
            Result(-1, "", t.message ?: t.toString())
        }
    }

    /** Fire-and-forget: survives even if the app dies (used for the airplane-mode cycle). */
    fun detached(script: String): Result {
        val escaped = script.replace("'", "'\\''")
        // setsid detaches from su's session so nothing can take the job down with it.
        return run("S=\$(command -v setsid); \$S nohup sh -c '$escaped' </dev/null >/dev/null 2>&1 &", 10)
    }

    fun available(): Boolean = run("id -u", 20).let { it.ok && it.out.trim() == "0" }
}
