package com.routerremote.service

import android.view.KeyEvent
import com.routerremote.core.RootShell
import com.routerremote.core.Settings
import org.json.JSONObject

/**
 * Root quick actions for a headless router phone. None of these touch the firewall
 * (RootShell refuses iptables/nft outright).
 */
class RouterActions(
    private val settings: Settings,
    private val daemon: () -> DaemonClient?,
    private val restartDaemon: () -> Unit,
    private val log: (String) -> Unit,
) {
    data class Result(val ok: Boolean, val message: String)

    fun run(name: String): Result {
        log("action: $name")
        return when (name) {
            "wake" -> power(true)
            "sleep" -> power(false)
            "airplane_cycle" -> {
                // Detached so it completes even if this app or the network connection dies mid-way.
                val r = RootShell.detached(
                    "cmd connectivity airplane-mode enable || settings put global airplane_mode_on 1; sleep 10; " +
                        "cmd connectivity airplane-mode disable || settings put global airplane_mode_on 0",
                )
                Result(r.ok, if (r.ok) "وضع الطيران لمدة 10 ثوانٍ… سيعود الاتصال تلقائياً" else "فشل: ${r.err}")
            }
            "data_cycle" -> {
                val r = RootShell.detached("svc data disable; sleep 5; svc data enable")
                Result(r.ok, if (r.ok) "إعادة تشغيل بيانات الجوال (5 ثوانٍ)…" else "فشل: ${r.err}")
            }
            "reboot" -> {
                val r = RootShell.detached("sleep 1; svc power reboot || reboot")
                Result(r.ok, if (r.ok) "جارٍ إعادة التشغيل…" else "فشل: ${r.err}")
            }
            "open_guard" -> openApp(settings.guardPackage, "حارس الشبكة")
            "open_socialgate" -> openApp(settings.socialGatePackage, "SocialGate")
            "restart_capture" -> { restartDaemon(); Result(true, "إعادة تشغيل خدمة الالتقاط…") }
            else -> Result(false, "إجراء غير معروف")
        }
    }

    private fun power(on: Boolean): Result {
        val d = daemon()
        if (d != null && d.connected && d.input(JSONObject().put("t", "power").put("on", on).toString())) {
            return Result(true, if (on) "تم إيقاظ الشاشة" else "تم قفل الشاشة")
        }
        val code = if (on) KeyEvent.KEYCODE_WAKEUP else KeyEvent.KEYCODE_SLEEP
        val r = RootShell.run("input keyevent $code", 10)
        return Result(r.ok, if (r.ok) (if (on) "تم إيقاظ الشاشة" else "تم قفل الشاشة") else "فشل: ${r.err}")
    }

    private fun openApp(pkg: String, label: String): Result {
        if (!pkg.matches(Regex("[A-Za-z0-9_.]+"))) return Result(false, "اسم حزمة غير صالح")
        val cmd = "input keyevent ${KeyEvent.KEYCODE_WAKEUP}; " +
            "c=\$(cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER $pkg | tail -n 1); " +
            "case \"\$c\" in */*) am start -n \"\$c\" ;; *) monkey -p $pkg -c android.intent.category.LAUNCHER 1 ;; esac"
        val r = RootShell.run(cmd, 15)
        val ok = r.ok && !r.out.contains("Error") && !r.err.contains("No activities found")
        return Result(ok, if (ok) "تم فتح $label" else "تعذر فتح $label ($pkg) — هل التطبيق مثبت؟")
    }
}
