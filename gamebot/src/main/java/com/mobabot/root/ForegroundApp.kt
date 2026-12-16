package com.mobabot.root

/** يقرأ اسم حزمة التطبيق الظاهر في الواجهة عبر dumpsys (بصلاحية الروت). */
object ForegroundApp {
    private val pkg = Regex("""u\d+\s+([A-Za-z0-9_.]+)/""")

    fun current(): String? {
        val out = RootShell.exec("dumpsys window | grep -E 'mCurrentFocus|mFocusedApp'", 3000) ?: return null
        return parse(out)
    }

    fun parse(out: String): String? {
        // mCurrentFocus أدق؛ إن لم تحمل اسم حزمة (مثل لوحة الإشعارات) نرجع لـ mFocusedApp
        val lines = out.lines()
        val focus = lines.firstOrNull { "mCurrentFocus" in it }?.let { pkg.find(it)?.groupValues?.get(1) }
        return focus ?: lines.firstOrNull { "mFocusedApp" in it }?.let { pkg.find(it)?.groupValues?.get(1) }
    }
}
