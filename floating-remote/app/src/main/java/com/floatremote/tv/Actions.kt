package com.floatremote.tv

import android.accessibilityservice.AccessibilityService
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.ResolveInfo
import android.media.AudioManager
import android.media.tv.TvContract
import android.media.tv.TvInputInfo
import android.media.tv.TvInputManager
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.KeyEvent
import android.widget.Toast

object Actions {
    /** قائمة الإجراءات المتاحة لأي زر. */
    val LIST = listOf(
        "APP" to "فتح تطبيق…",
        "MENU" to "إظهار/إخفاء القائمة العائمة",
        "WIFI" to "إعدادات الواي فاي",
        "NETWORK" to "إعدادات الشبكة",
        "SETTINGS" to "الإعدادات العامة",
        "APPS_SET" to "إعدادات التطبيقات",
        "DATE" to "الوقت والتاريخ",
        "DEV" to "خيارات المطوّر",
        "HDMI1" to "التبديل إلى HDMI 1",
        "HDMI2" to "التبديل إلى HDMI 2",
        "LIVETV" to "Live TV",
        "CLEAN" to "تنظيف الذاكرة والكاش",
        "BACK" to "رجوع",
        "HOME" to "الرئيسية",
        "RECENTS" to "التطبيقات الأخيرة",
        "PLAY" to "تشغيل/إيقاف مؤقت",
        "NEXT" to "التالي",
        "PREV" to "السابق",
        "STOP" to "إيقاف التشغيل",
        "REW" to "ترجيع",
        "FF" to "تقديم سريع",
        "ICON" to "إظهار/إخفاء الأيقونة العائمة",
        "PAUSE" to "إيقاف/تشغيل الخدمة مؤقتاً",
        "NONE" to "تعطيل الزر (لا شيء)",
    )

    fun label(m: Mapping) = if (m.action == "APP") "فتح ${m.argLabel.ifEmpty { m.arg }}"
    else LIST.firstOrNull { it.first == m.action }?.second ?: m.action

    private val MEDIA = mapOf(
        "PLAY" to KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, "NEXT" to KeyEvent.KEYCODE_MEDIA_NEXT,
        "PREV" to KeyEvent.KEYCODE_MEDIA_PREVIOUS, "STOP" to KeyEvent.KEYCODE_MEDIA_STOP,
        "REW" to KeyEvent.KEYCODE_MEDIA_REWIND, "FF" to KeyEvent.KEYCODE_MEDIA_FAST_FORWARD,
    )

    fun run(ctx: Context, action: String, arg: String = "") {
        val svc = RemoteService.instance
        when (action) {
            "APP" -> launchApp(ctx, arg)
            "MENU" -> svc?.overlay?.togglePanel() ?: toast(ctx, "فعّل خدمة الإمكانية أولاً")
            "WIFI" -> settings(ctx, Settings.ACTION_WIFI_SETTINGS)
            "NETWORK" -> settings(ctx, Settings.ACTION_WIRELESS_SETTINGS)
            "SETTINGS" -> settings(ctx, Settings.ACTION_SETTINGS)
            "APPS_SET" -> settings(ctx, Settings.ACTION_APPLICATION_SETTINGS)
            "DATE" -> settings(ctx, Settings.ACTION_DATE_SETTINGS)
            "DEV" -> settings(ctx, Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
            "HDMI1" -> TvInputs.hdmi(ctx, 0)
            "HDMI2" -> TvInputs.hdmi(ctx, 1)
            "LIVETV" -> TvInputs.liveTv(ctx)
            "CLEAN" -> Cleaner.clean(ctx)
            "BACK" -> svc?.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
            "HOME" -> svc?.performGlobalAction(AccessibilityService.GLOBAL_ACTION_HOME)
            "RECENTS" -> svc?.performGlobalAction(AccessibilityService.GLOBAL_ACTION_RECENTS)
            "ICON" -> { Prefs.showIcon = !Prefs.showIcon; svc?.overlay?.refresh() }
            "PAUSE" -> {
                Prefs.paused = !Prefs.paused
                svc?.overlay?.closePanel()
                svc?.overlay?.refresh()
                toast(ctx, if (Prefs.paused) "تم إيقاف الخدمة مؤقتاً" else "تم تشغيل الخدمة")
            }
            "NONE" -> Unit
            else -> MEDIA[action]?.let { media(ctx, it) }
        }
    }

    /**
     * عند ضغط زر مخصّص لضغطة مطولة/مزدوجة فقط، تُستهلك الضغطة العادية؛
     * نعيد تنفيذ وظيفتها الأصلية حيث يمكن (رجوع/رئيسية/ميديا).
     */
    fun passthrough(ctx: Context, code: Int) {
        val svc = RemoteService.instance
        when (code) {
            KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_ESCAPE -> svc?.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)
            KeyEvent.KEYCODE_HOME -> svc?.performGlobalAction(AccessibilityService.GLOBAL_ACTION_HOME)
            in 85..90, 126, 127 -> media(ctx, code)
        }
    }

    fun start(ctx: Context, i: Intent): Boolean = try {
        ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); true
    } catch (e: Exception) { false }

    private fun settings(ctx: Context, action: String) {
        if (!start(ctx, Intent(action)) && !start(ctx, Intent(Settings.ACTION_SETTINGS))) toast(ctx, "تعذر فتح الإعدادات")
    }

    fun launchIntent(ctx: Context, pkg: String): Intent? {
        val pm = ctx.packageManager
        return pm.getLeanbackLaunchIntentForPackage(pkg) ?: pm.getLaunchIntentForPackage(pkg)
    }

    fun launchApp(ctx: Context, pkg: String) {
        val i = launchIntent(ctx, pkg)
        if (i == null || !start(ctx, i)) toast(ctx, "التطبيق غير مثبت: $pkg")
    }

    private fun media(ctx: Context, code: Int) {
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
        am.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
    }

    fun toast(ctx: Context, msg: String) =
        Handler(Looper.getMainLooper()).post { Toast.makeText(ctx.applicationContext, msg, Toast.LENGTH_SHORT).show() }
}

/** التطبيقات القابلة للفتح (TV + عادية)، المفضلة أولاً ثم أبجدياً. */
object Apps {
    class App(val pkg: String, val label: String, val ri: ResolveInfo)

    fun load(ctx: Context): List<App> {
        val pm = ctx.packageManager
        val all = LinkedHashMap<String, App>()
        for (cat in arrayOf(Intent.CATEGORY_LEANBACK_LAUNCHER, Intent.CATEGORY_LAUNCHER)) {
            pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(cat), 0).forEach { ri ->
                val p = ri.activityInfo.packageName
                if (p != ctx.packageName && p !in all) all[p] = App(p, ri.loadLabel(pm).toString(), ri)
            }
        }
        val fav = Prefs.favorites
        return fav.mapNotNull { all[it] } + all.values.filter { it.pkg !in fav }.sortedBy { it.label.lowercase() }
    }
}

/** مداخل التلفاز عبر TvInputManager القياسي. */
object TvInputs {
    private fun manager(ctx: Context) = ctx.getSystemService(Context.TV_INPUT_SERVICE) as? TvInputManager

    private fun typeName(t: Int) = when (t) {
        TvInputInfo.TYPE_HDMI -> "HDMI"; TvInputInfo.TYPE_TUNER -> "Tuner"; TvInputInfo.TYPE_COMPONENT -> "Component"
        TvInputInfo.TYPE_COMPOSITE -> "AV"; TvInputInfo.TYPE_VGA -> "VGA"; else -> "Other"
    }

    /** (id, وصف) لكل المداخل الرئيسية. */
    fun list(ctx: Context): List<Pair<String, String>> = runCatching {
        manager(ctx)!!.tvInputList.filter { it.parentId == null }
            .map { it.id to "${it.loadLabel(ctx)} • ${typeName(it.type)}" }
    }.getOrDefault(emptyList())

    private fun portNo(label: String, id: String): Int =
        Regex("(?i)hdmi\\s*(\\d+)").find(label)?.groupValues?.get(1)?.toIntOrNull()
            ?: Regex("(\\d+)$").find(id)?.groupValues?.get(1)?.toIntOrNull() ?: 999

    fun hdmiIds(ctx: Context): List<String> = runCatching {
        manager(ctx)!!.tvInputList.filter { it.type == TvInputInfo.TYPE_HDMI && it.parentId == null }
            .sortedBy { portNo(it.loadLabel(ctx).toString(), it.id) }.map { it.id }
    }.getOrDefault(emptyList())

    fun hdmi(ctx: Context, idx: Int) {
        val id = (if (idx == 0) Prefs.hdmi1 else Prefs.hdmi2).ifEmpty { hdmiIds(ctx).getOrNull(idx) ?: "" }
        if (id.isEmpty()) Actions.toast(ctx, "لم يُعثر على HDMI ${idx + 1} — حدده من إعدادات التطبيق")
        else open(ctx, id)
    }

    fun open(ctx: Context, id: String) {
        val i = Intent(Intent.ACTION_VIEW, TvContract.buildChannelUriForPassthroughInput(id))
        if (!Actions.start(ctx, i)) Actions.toast(ctx, "تعذر التبديل إلى المدخل")
    }

    private val KNOWN_LIVE = listOf("com.android.tv", "com.google.android.tv", "com.cvte.tv.livetv", "com.cvte.tv.player")

    fun liveTv(ctx: Context) {
        Prefs.liveTvPkg.takeIf { it.isNotEmpty() }?.let { Actions.launchApp(ctx, it); return }
        KNOWN_LIVE.firstOrNull { Actions.launchIntent(ctx, it) != null }?.let { Actions.launchApp(ctx, it); return }
        if (!Actions.start(ctx, Intent(Intent.ACTION_VIEW, TvContract.Channels.CONTENT_URI)))
            Actions.toast(ctx, "اختر تطبيق Live TV من إعدادات التطبيق")
    }
}

/**
 * تنظيف بدون روت: إنهاء عمليات الخلفية للتطبيقات غير التابعة للنظام + كاش هذا التطبيق.
 * (مسح كاش كل التطبيقات يتطلب ADB: adb shell pm trim-caches 999G)
 * لا يلمس أبداً حزم com.cvte.* ومنها الواجهة الأصلية.
 */
object Cleaner {
    fun clean(ctx: Context) {
        val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val before = availMb(am)
        Apps.load(ctx).forEach {
            if (!it.pkg.startsWith("com.cvte.")) runCatching { am.killBackgroundProcesses(it.pkg) }
        }
        ctx.cacheDir.deleteRecursively()
        Handler(Looper.getMainLooper()).postDelayed({
            val after = availMb(am)
            Actions.toast(ctx, "تم التنظيف • الذاكرة المتاحة ${after}MB (+${(after - before).coerceAtLeast(0)}MB)")
        }, 900)
    }

    private fun availMb(am: ActivityManager) =
        ActivityManager.MemoryInfo().also { am.getMemoryInfo(it) }.availMem / (1024 * 1024)
}
