package com.mobabot.root

import java.io.BufferedReader
import java.io.InputStream
import java.io.InputStreamReader
import java.io.OutputStream
import java.util.concurrent.TimeUnit

/**
 * غلاف بسيط حول عملية `su` دائمة.
 * فتح عملية su جديدة لكل أمر مكلف (عشرات الملي ثواني)، لذلك نُبقي جلسة واحدة مفتوحة
 * ونكتب لها الأوامر عبر stdin.
 */
class RootShell private constructor(private val process: Process) {

    val stdin: OutputStream = process.outputStream
    val stdout: InputStream = process.inputStream

    /** يكتب أمراً واحداً (أو عدة أوامر مفصولة بـ ;) دون انتظار نتيجة. */
    @Synchronized
    fun write(command: String) {
        stdin.write((command + "\n").toByteArray())
        stdin.flush()
    }

    fun isAlive(): Boolean = process.isAlive

    fun close() {
        runCatching { write("exit") }
        runCatching { process.waitFor(300, TimeUnit.MILLISECONDS) }
        process.destroy()
    }

    companion object {
        /** يفتح جلسة su دائمة. يرمي استثناءً إن لم يكن الروت متاحاً. */
        fun open(): RootShell {
            val p = ProcessBuilder("su").redirectErrorStream(false).start()
            // تصريف stderr في خيط منفصل حتى لا يمتلئ الأنبوب وتتجمد العملية.
            drain(p.errorStream)
            return RootShell(p)
        }

        /** يشغّل أمراً لمرة واحدة ويعيد مخرجاته النصية (أو null عند الفشل). */
        fun exec(command: String, timeoutMs: Long = 5000): String? = try {
            val p = ProcessBuilder("su", "-c", command).redirectErrorStream(true).start()
            val out = BufferedReader(InputStreamReader(p.inputStream)).readText()
            if (!p.waitFor(timeoutMs, TimeUnit.MILLISECONDS)) { p.destroy(); null }
            else if (p.exitValue() == 0) out else null
        } catch (e: Exception) {
            null
        }

        /** يطلب صلاحية الروت (يُظهر نافذة Magisk/KernelSU) ويتحقق أن uid=0. */
        fun requestRoot(): Boolean = exec("id")?.contains("uid=0") == true

        private fun drain(stream: InputStream) {
            Thread({
                val buf = ByteArray(1024)
                runCatching { while (stream.read(buf) >= 0) Unit }
            }, "su-drain").apply { isDaemon = true }.start()
        }
    }
}
