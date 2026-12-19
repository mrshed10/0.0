package com.floatremote.tv

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.TextView

/** شاشة الإعدادات: مبنية برمجياً بعناصر أندرويد الأصلية (بدون AndroidX) لأقل حجم ورام. */
class SettingsActivity : Activity() {
    private lateinit var box: LinearLayout
    private val h = Handler(Looper.getMainLooper())
    private var learnDialog: AlertDialog? = null
    private val learnTimeout = Runnable {
        stopLearn()
        alert("لم يصل أي زر", "إن ضغطت زراً ولم يُلتقط، فهو غالباً محجوز على مستوى النظام (CVTE) قبل طبقة إمكانية الوصول، ولا يمكن تخصيصه بدون روت.")
    }

    private fun px(dp: Int) = (dp * resources.displayMetrics.density).toInt()

    override fun onCreate(b: Bundle?) {
        super.onCreate(b)
        Prefs.init(this)
        box = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            setPadding(px(48), px(24), px(48), px(32))
        }
        setContentView(ScrollView(this).apply {
            layoutDirection = View.LAYOUT_DIRECTION_RTL
            addView(box)
        })
    }

    override fun onResume() {
        super.onResume()
        render()
    }

    override fun onPause() {
        stopLearn()
        super.onPause()
    }

    private fun changed() = RemoteService.instance?.onPrefsChanged()

    // ---------------------------------------------------------------- بناء الواجهة

    private fun render() {
        val focusIdx = box.indexOfChild(box.focusedChild)
        box.removeAllViews()

        title("مخصص الريموت العائم", 26f)
        val acc = RemoteService.instance != null
        val ov = Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(this)
        text("خدمة إمكانية الوصول: " + if (acc) "مفعّلة ✓" else "غير مفعّلة ✗")
        if (!acc) button("فتح إعدادات إمكانية الوصول") { open(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)) }
        text("الظهور فوق التطبيقات: " + if (ov) "ممنوح ✓" else "غير ممنوح (اختياري ما دامت الخدمة مفعّلة)")
        if (!ov && Build.VERSION.SDK_INT >= 23) button("منح صلاحية الظهور فوق التطبيقات") {
            open(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
        }
        if (!acc || !ov) text(
            "التفعيل عبر ADB (من الكمبيوتر):\n" +
                "adb shell appops set $packageName SYSTEM_ALERT_WINDOW allow\n" +
                "adb shell settings put secure enabled_accessibility_services $packageName/.RemoteService\n" +
                "adb shell settings put secure accessibility_enabled 1\n" +
                "(السكربت tools/install.sh يضيف الخدمة دون حذف الخدمات المفعّلة مسبقاً)",
            small = true,
        )

        section("عام")
        toggle("إيقاف الخدمة مؤقتاً", Prefs.paused) { Prefs.paused = it; changed() }
        toggle("إظهار الأيقونة العائمة", Prefs.showIcon) { Prefs.showIcon = it; changed() }
        stepper("الشفافية التلقائية بعد", { "${Prefs.fadeSec} ث" }) { Prefs.fadeSec = (Prefs.fadeSec + it).coerceIn(1, 60) }
        stepper("درجة الظهور بعد الخفوت", { "${Prefs.fadeAlpha}%" }) { Prefs.fadeAlpha = (Prefs.fadeAlpha + it * 5).coerceIn(0, 100) }
        stepper("حجم الأيقونة", { "${Prefs.iconDp}dp" }) { Prefs.iconDp = (Prefs.iconDp + it * 4).coerceIn(28, 96); changed() }
        toggle("إخفاء نصف الأيقونة عند حافة الشاشة بعد الخفوت", Prefs.dockOnFade) { Prefs.dockOnFade = it; changed() }
        button("فتح القائمة العائمة الآن") {
            RemoteService.instance?.overlay?.openPanel() ?: alert("الخدمة غير مفعّلة", "فعّل خدمة إمكانية الوصول أولاً.")
        }

        section("تخصيص أزرار الريموت")
        text("اضغط «تعلّم زر جديد» ثم اضغط أي زر في الريموت أو الكيبورد أو الـ Air Mouse، واختر نوع الضغطة والإجراء.", small = true)
        button("+ تعلّم زر جديد") { startLearn() }
        Prefs.mappings().sortedBy { it.keyId + it.mode }.forEach { m ->
            button("${m.label}  •  ${Prefs.MODE_NAMES[m.mode]}  ←  ${Actions.label(m)}") { mappingMenu(m) }
        }
        toggle("السماح بتخصيص الأزرار الأساسية (الأسهم / OK / الصوت) — غير منصوح", Prefs.allowBaseKeys) {
            if (it) confirm("تحذير", "تخصيص الأسهم أو OK أو الصوت قد يجعل التحكم بالشاشة صعباً. زر الطاقة يبقى محمياً دائماً. متابعة؟") {
                Prefs.allowBaseKeys = true
            } else Prefs.allowBaseKeys = false
            render()
        }

        section("المداخل و Live TV")
        button("تطبيق Live TV: " + Prefs.liveTvPkg.ifEmpty { "تلقائي" }) { pickLiveTv() }
        button("مدخل HDMI 1: " + Prefs.hdmi1.ifEmpty { "تلقائي" }) { pickInput(1) }
        button("مدخل HDMI 2: " + Prefs.hdmi2.ifEmpty { "تلقائي" }) { pickInput(2) }

        section("المفضلة في القائمة العائمة")
        val favs = Prefs.favorites
        if (favs.isEmpty()) text("لا توجد مفضلة. داخل القائمة العائمة اضغط مطولاً على OK (أو زر MENU) فوق أي تطبيق لتثبيته.", small = true)
        favs.forEachIndexed { i, pkg -> favRow(i, pkg, favs) }

        section("سجل الأزرار (تشخيص الخطوة 1)")
        val lines = synchronized(RemoteService.log) { RemoteService.log.toList() }
        text(if (lines.isEmpty()) "لا يوجد بعد — اضغط أزرار الريموت ثم «تحديث». الزر الذي لا يظهر هنا مع أن الخدمة مفعّلة هو زر محجوز من النظام."
        else lines.joinToString("\n"), small = true)
        button("تحديث السجل") { render() }

        section("استعادة")
        button("استعادة الإعدادات الافتراضية") {
            confirm("استعادة الافتراضي", "سيتم حذف كل الأزرار المخصصة والمفضلة والإعدادات.") { Prefs.resetDefaults(); changed(); render() }
        }
        text("الأمان: التطبيق لا يعطّل ولا يجمّد أبداً الواجهة الأصلية com.cvte.tv.launcher.saturn، ولا يلمس حزم com.cvte.* عند التنظيف، وزر الطاقة غير قابل للتخصيص.", small = true)

        val target = box.getChildAt(focusIdx.coerceIn(0, box.childCount - 1))
        if (focusIdx >= 0 && target != null) target.requestFocus()
    }

    private fun title(s: String, size: Float) = box.addView(TextView(this).apply {
        text = s; textSize = size; setTextColor(0xFFFFFFFF.toInt()); setPadding(0, px(8), 0, px(12))
    })

    private fun section(s: String) = box.addView(TextView(this).apply {
        text = s; textSize = 19f; setTextColor(0xFF4FC3F7.toInt()); setPadding(0, px(22), 0, px(6))
    })

    private fun text(s: String, small: Boolean = false) = box.addView(TextView(this).apply {
        text = s; textSize = if (small) 13f else 16f
        setTextColor(if (small) 0xB3FFFFFF.toInt() else 0xFFFFFFFF.toInt())
        setPadding(0, px(4), 0, px(4))
        textDirection = View.TEXT_DIRECTION_ANY_RTL
    })

    private fun itemLp() = LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
        .apply { topMargin = px(4); bottomMargin = px(4) }

    private fun <T : TextView> styled(v: T, s: String): T = v.apply {
        text = s; textSize = 16f; setTextColor(0xFFFFFFFF.toInt())
        setBackgroundResource(R.drawable.bg_item)
        setPadding(px(16), px(12), px(16), px(12))
        isFocusable = true; isClickable = true
        gravity = Gravity.CENTER_VERTICAL or Gravity.START
    }

    private fun button(s: String, onClick: () -> Unit) =
        box.addView(styled(TextView(this), s).apply { setOnClickListener { onClick() } }, itemLp())

    private fun toggle(s: String, value: Boolean, onChange: (Boolean) -> Unit) =
        box.addView(styled(Switch(this), s).apply {
            isChecked = value
            setOnCheckedChangeListener { _, v -> onChange(v) }
        }, itemLp())

    private fun smallBtn(s: String, onClick: () -> Unit) = styled(TextView(this), s).apply {
        gravity = Gravity.CENTER
        minWidth = px(64)
        setOnClickListener { onClick() }
    }

    /** صف بقيمة وزرين − و + (لا يعيد بناء الشاشة كي لا يضيع التركيز). */
    private fun stepper(label: String, value: () -> String, change: (Int) -> Unit) {
        val v = TextView(this).apply { textSize = 16f; setTextColor(0xFFFFFFFF.toInt()); text = value(); setPadding(px(12), 0, px(12), 0) }
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            addView(TextView(context).apply { text = label; textSize = 16f; setTextColor(0xFFFFFFFF.toInt()) },
                LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            addView(smallBtn("−") { change(-1); v.text = value() })
            addView(v)
            addView(smallBtn("+") { change(1); v.text = value() })
        }
        box.addView(row, itemLp())
    }

    private fun favRow(i: Int, pkg: String, favs: List<String>) {
        val label = runCatching { packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString() }.getOrDefault(pkg)
        fun move(to: Int) {
            val f = favs.toMutableList(); f.removeAt(i); f.add(to.coerceIn(0, f.size), pkg); Prefs.favorites = f; render()
        }
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            addView(TextView(context).apply { text = "${i + 1}. $label"; textSize = 16f; setTextColor(0xFFFFFFFF.toInt()) },
                LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            addView(smallBtn("▲") { move(i - 1) })
            addView(smallBtn("▼") { move(i + 1) })
            addView(smallBtn("✕") { Prefs.toggleFavorite(pkg); render() })
        }
        box.addView(row, itemLp())
    }

    // ---------------------------------------------------------------- تعلّم الزر

    private fun startLearn() {
        stopLearn()
        val svcOn = RemoteService.instance != null
        learnDialog = AlertDialog.Builder(this)
            .setTitle("تعلّم زر")
            .setMessage("اضغط الآن الزر المطلوب في الريموت أو الكيبورد…\n(تُلغى تلقائياً بعد 10 ثوانٍ)" +
                if (svcOn) "" else "\n\nتنبيه: الخدمة غير مفعّلة، لذا لن تُلتقط إلا الأزرار التي تصل للتطبيقات.")
            .setOnKeyListener { _, code, e ->
                // احتياطي عند عدم تفعيل الخدمة: الالتقاط من نافذة الحوار نفسها
                if (RemoteService.instance == null && e.action == KeyEvent.ACTION_DOWN && e.repeatCount == 0) onLearned(code, e.scanCode)
                true
            }
            .setOnCancelListener { stopLearn() }
            .show()
        RemoteService.learn = { e -> onLearned(e.keyCode, e.scanCode) }
        h.postDelayed(learnTimeout, 10_000)
    }

    private fun stopLearn() {
        RemoteService.learn = null
        h.removeCallbacks(learnTimeout)
        learnDialog?.setOnCancelListener(null)
        learnDialog?.dismiss()
        learnDialog = null
    }

    private fun onLearned(code: Int, scan: Int) {
        stopLearn()
        if (code == KeyEvent.KEYCODE_UNKNOWN && scan == 0) { alert("زر غير معروف", "لم يُرسل الزر أي رمز."); return }
        val name = Keys.name(code, scan)
        val info = "$name\nkeyCode=$code  scanCode=$scan"
        when {
            Keys.isPower(code) -> alert("زر محمي", "$info\n\nزر الطاقة محمي دائماً ولا يمكن تخصيصه.")
            Keys.isBase(code) && !Prefs.allowBaseKeys -> alert("زر أساسي محمي", "$info\n\nالأسهم و OK والصوت محمية افتراضياً. يمكنك السماح بتخصيصها من الخيار المخصص لذلك (غير منصوح).")
            else -> AlertDialog.Builder(this).setTitle("تم التقاط: $name  ($code / $scan)")
                .setItems(Prefs.MODE_NAMES) { _, mode -> chooseAction(Keys.id(code, scan), name, mode) }
                .show()
        }
    }

    private fun chooseAction(keyId: String, name: String, mode: Int) {
        AlertDialog.Builder(this).setTitle("$name • ${Prefs.MODE_NAMES[mode]}")
            .setItems(Actions.LIST.map { it.second }.toTypedArray()) { _, i ->
                val action = Actions.LIST[i].first
                if (action == "APP") pickApp { pkg, label -> save(Mapping(keyId, name, mode, "APP", pkg, label)) }
                else save(Mapping(keyId, name, mode, action))
            }.show()
    }

    private fun save(m: Mapping) {
        Prefs.putMapping(m)
        changed()
        render()
    }

    private fun mappingMenu(m: Mapping) {
        AlertDialog.Builder(this).setTitle("${m.label} • ${Prefs.MODE_NAMES[m.mode]}")
            .setItems(arrayOf("تغيير الإجراء", "تغيير نوع الضغطة", "اختبار الإجراء الآن", "حذف")) { _, i ->
                when (i) {
                    0 -> chooseAction(m.keyId, m.label, m.mode)
                    1 -> AlertDialog.Builder(this).setItems(Prefs.MODE_NAMES) { _, mode ->
                        Prefs.removeMapping(m); save(m.copy(mode = mode))
                    }.show()
                    2 -> Actions.run(this, m.action, m.arg)
                    3 -> { Prefs.removeMapping(m); changed(); render() }
                }
            }.show()
    }

    // ---------------------------------------------------------------- منتقيات

    private fun pickApp(onPick: (String, String) -> Unit) {
        val apps = Apps.load(this)
        AlertDialog.Builder(this).setTitle("اختر تطبيقاً")
            .setItems(apps.map { it.label }.toTypedArray()) { _, i -> onPick(apps[i].pkg, apps[i].label) }
            .show()
    }

    private fun pickLiveTv() {
        val apps = Apps.load(this)
        AlertDialog.Builder(this).setTitle("تطبيق Live TV")
            .setItems((listOf("تلقائي") + apps.map { it.label }).toTypedArray()) { _, i ->
                Prefs.liveTvPkg = if (i == 0) "" else apps[i - 1].pkg
                render()
            }.show()
    }

    private fun pickInput(n: Int) {
        val inputs = TvInputs.list(this)
        if (inputs.isEmpty()) { alert("لا توجد مداخل", "لم يُرجِع النظام أي مدخل عبر TvInputManager."); return }
        AlertDialog.Builder(this).setTitle("مدخل HDMI $n")
            .setItems((listOf("تلقائي") + inputs.map { "${it.second}\n${it.first}" }).toTypedArray()) { _, i ->
                val id = if (i == 0) "" else inputs[i - 1].first
                if (n == 1) Prefs.hdmi1 = id else Prefs.hdmi2 = id
                render()
            }.show()
    }

    private fun open(i: Intent) {
        if (!Actions.start(this, i)) alert("غير متاح", "هذه الشاشة غير متاحة على جهازك. استخدم أوامر ADB الموضحة أعلاه.")
    }

    private fun alert(t: String, m: String) {
        AlertDialog.Builder(this).setTitle(t).setMessage(m).setPositiveButton("حسناً", null).show()
    }

    private fun confirm(t: String, m: String, yes: () -> Unit) {
        AlertDialog.Builder(this).setTitle(t).setMessage(m)
            .setPositiveButton("نعم") { _, _ -> yes(); render() }
            .setNegativeButton("إلغاء") { _, _ -> render() }
            .show()
    }
}
