package com.mobabot.bot

import com.mobabot.root.ForegroundApp
import com.mobabot.root.ScreenCapturer
import com.mobabot.root.TouchInjector
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.hypot

enum class BotState(val label: String) {
    IDLE("متوقف"),
    PAUSED("مُعلّق — خارج اللعبة"),
    WAITING("بانتظار ظهور البطل"),
    FIGHTING("يقاتل"),
    CHASING("يلاحق الهدف"),
    RETREATING("يهرب"),
    TOWER("يتراجع من البرج"),
    RECALLING("يعود للقاعدة"),
    ADVANCING("يتقدم"),
    UNSTUCK("يلتف حول جدار"),
    WATCHING("يراقب المحيط"),
    BUYING("يشتري"),
    ERROR("خطأ"),
}

/**
 * عقل البوت (مخصص لمقاتل قريب مثل Zilong): حلقة كل ~300 ملي ثانية، بالأولويات:
 *   0) خارج اللعبة → تعليق كامل لللمس (ويستأنف تلقائياً عند العودة)
 *   1) الهروب عند صحة < 40%      2) التراجع من نطاق البرج بدون جنود حلفاء
 *   3) القتال (كومبو Zilong)        4) التقدم في المسار خلف الجنود
 * مع نظام منع التعثر بالجدران أثناء كل حركة.
 */
class BotEngine(
    private val capturer: ScreenCapturer,
    private val touch: TouchInjector,
    private val onStatus: (BotState, String) -> Unit,
    private val onFrame: (Int, Int) -> Unit = { _, _ -> },
    /** حزم لا تُعتبر "اللعبة" (تطبيقنا، الواجهة الرئيسية، واجهة النظام). */
    private val nonGamePackages: Set<String> = emptySet(),
    /** مستطيل النافذة العائمة بالبكسل [l,t,r,b] لاستثنائه من التحليل واللمس. */
    private val overlayRect: () -> IntArray? = { null },
) {
    var layout = GameLayout()
        set(value) { field = value; analyzer.layout = value }
    private val analyzer = ScreenAnalyzer(layout)
    private val stuck = StuckDetector()

    private var scope: CoroutineScope? = null
    private var attackJob: Job? = null
    private var comboJob: Job? = null
    private var lastComboAt = 0L
    private var lastBuyAt = 0L
    private var cautiousCycleStart = 0L
    private var joystickHeld = false
    private var detourUntil = 0L
    private var detourSign = 1
    private var w = 1
    private var h = 1

    @Volatile private var gamePackage: String? = null
    @Volatile private var inGame = true
    private var lastState: BotState? = null

    val running get() = scope != null

    companion object {
        const val TICK_MS = 300L
        const val RETREAT_HP = 0.40f
        const val ESCAPE_MS = 4000L
        const val RECALL_WAIT_MS = 8000L
        const val TOWER_BACKOFF_MS = 3000L
        const val DETOUR_MS = 2000L
        const val COMBO_EVERY_MS = 2000L
        // اتجاه القاعدة (أسفل اليسار) واتجاه المسار (45° أعلى اليمين)
        const val BASE_DX = -0.7071f; const val BASE_DY = 0.7071f
        const val LANE_DX = 0.7071f; const val LANE_DY = -0.7071f
    }

    fun start() {
        if (scope != null) return
        val s = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        scope = s
        s.launch { watchForeground() }
        s.launch {
            try {
                withContext(Dispatchers.IO) { capturer.start(); touch.start() }
                loop()
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                status(BotState.ERROR, e.message ?: e.javaClass.simpleName)
            } finally {
                touch.releaseAll()
            }
        }
    }

    fun stop() {
        scope?.cancel()
        scope = null
        attackJob = null; comboJob = null; joystickHeld = false
        Thread { touch.releaseAll() }.start()
        lastState = null
        status(BotState.IDLE)
    }

    // ---------------------------------------------------------------- مراقبة التطبيق الظاهر

    /** عند الخروج من اللعبة يتوقف كل اللمس فوراً (حتى لا يضغط البوت على الشاشة الرئيسية أو يغلق نفسه). */
    private suspend fun CoroutineScope.watchForeground() {
        while (isActive) {
            val pkg = withContext(Dispatchers.IO) { ForegroundApp.current() }
            if (pkg != null) {
                if (gamePackage == null && pkg !in nonGamePackages) gamePackage = pkg
                val now = pkg == gamePackage
                if (inGame && !now) { stopCombat(); releaseJoystick(); touch.releaseAll() }
                inGame = now
            }
            delay(1000)
        }
    }

    // ---------------------------------------------------------------- الحلقة الرئيسية

    private suspend fun CoroutineScope.loop() {
        var errors = 0
        while (isActive) {
            val t0 = System.currentTimeMillis()
            if (!inGame) {
                status(BotState.PAUSED)
                stuck.reset()
                delay(500)
                continue
            }
            val a = try {
                analyzeFrame().also { errors = 0 }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                // جلسة su انقطعت (مثلاً بعد الخروج من اللعبة أو تبديل الشاشة) → نعيد فتحها بدل التوقف
                if (++errors > 5) throw e
                withContext(Dispatchers.IO) { capturer.stop(); runCatching { capturer.start() } }
                delay(500)
                continue
            }
            decide(a, t0)
            val elapsed = System.currentTimeMillis() - t0
            delay((TICK_MS - elapsed).coerceAtLeast(20) + Humanizer.gapMs() / 3)
        }
    }

    private suspend fun analyzeFrame(): Analysis {
        val frame = withContext(Dispatchers.IO) { capturer.capture() }
        w = frame.width; h = frame.height
        onFrame(w, h)
        analyzer.exclusions = listOfNotNull(overlayRect())
        return analyzer.analyze(frame)
    }

    private suspend fun CoroutineScope.decide(a: Analysis, now: Long) {
        val hp = a.hp
        if (stuck.update(now, a.thumb, joystickHeld)) startDetour(now)

        when {
            // 1) الهروب الفوري
            hp != null && (hp < RETREAT_HP || a.lowHpVignette) -> escape(hp)

            // 2) نطاق برج العدو بدون جنود حلفاء → تراجع ولا تدخل تحت البرج
            a.towerDanger && a.allyCount == 0 -> {
                stopCombat()
                moveFor(TOWER_BACKOFF_MS, BASE_DX, BASE_DY, BotState.TOWER)
                releaseJoystick()
            }

            // 3) القتال (الوحوش العملاقة مستبعدة مسبقاً)
            a.enemy != null && hp != null -> fight(a.enemy, now)

            hp == null -> { stopCombat(); releaseJoystick(); status(BotState.WAITING) }

            // 4) التقدم في المسار
            else -> {
                if (a.buyIcon != null && now - lastBuyAt > 1500) {
                    lastBuyAt = now
                    val (bx, by) = a.buyIcon
                    launch { tap(touch.slotTapA, bx, by) }
                    status(BotState.BUYING)
                }
                advance(a.ally, now)
            }
        }
    }

    // ---------------------------------------------------------------- الهروب

    private suspend fun CoroutineScope.escape(hp: Float) {
        stopCombat()
        status(BotState.RETREATING, pct(hp))
        // الألتي يزيد سرعة الجري
        val (ux, uy) = layout.skill3.px(w, h)
        tap(touch.slotTapA, ux, uy)
        Humanizer.pause()
        moveFor(ESCAPE_MS, BASE_DX, BASE_DY, BotState.RETREATING)
        releaseJoystick()
        if (!inGame) return
        Humanizer.pause()
        val (rx, ry) = layout.recall.px(w, h)
        tap(touch.slotTapA, rx, ry)
        status(BotState.RECALLING)
        val end = System.currentTimeMillis() + RECALL_WAIT_MS
        while (isActive && inGame && System.currentTimeMillis() < end) delay(250)
    }

    /** حركة متواصلة باتجاه ثابت لمدة محددة، مع التقاط الشاشة لمنع التعثر بالجدران. */
    private suspend fun CoroutineScope.moveFor(ms: Long, dx: Float, dy: Float, state: BotState) {
        val end = System.currentTimeMillis() + ms
        while (isActive && inGame && System.currentTimeMillis() < end) {
            val now = System.currentTimeMillis()
            runCatching { analyzeFrame() }.getOrNull()?.let {
                if (stuck.update(now, it.thumb, joystickHeld)) startDetour(now)
            }
            steer(dx + rnd(0.06f), dy + rnd(0.06f), now)
            status(if (now < detourUntil) BotState.UNSTUCK else state)
            delay(TICK_MS)
        }
    }

    // ---------------------------------------------------------------- القتال (Zilong)

    private fun CoroutineScope.fight(t: Target, now: Long) {
        val (cx, cy) = w / 2f to h / 2f
        if (t.distance > layout.closeRange) {
            // لا مهارات في الفراغ: نقترب أولاً
            comboJob?.cancel()
            attackJob?.cancel()
            status(BotState.CHASING, if (t.isHero) "بطل" else "جندي")
            val dx = t.x - cx; val dy = t.y - cy
            val len = hypot(dx, dy).coerceAtLeast(1f)
            steer(dx / len, dy / len, now)
            return
        }
        status(BotState.FIGHTING, if (t.isHero) "بطل" else "جندي")
        releaseJoystick()
        ensureAttackSpam()
        if (comboJob?.isActive != true && now - lastComboAt > COMBO_EVERY_MS) {
            lastComboAt = now
            val hero = t.isHero
            comboJob = launch {
                // المهارة 2: اندفاع نحو العدو
                val (s2x, s2y) = layout.skill2.px(w, h)
                tap(touch.slotTapA, s2x, s2y)
                delay(300)
                // المهارة 1: قلب العدو للخلف
                val (s1x, s1y) = layout.skill1.px(w, h)
                tap(touch.slotTapA, s1x, s1y)
                // الألتي فقط على الأبطال الحقيقيين
                if (hero) {
                    Humanizer.pause()
                    val (s3x, s3y) = layout.skill3.px(w, h)
                    tap(touch.slotTapA, s3x, s3y)
                }
            }
        }
    }

    /** نقر سريع مستمر على الهجوم الأساسي في خانة لمس مستقلة. */
    private fun CoroutineScope.ensureAttackSpam() {
        if (attackJob?.isActive == true) return
        attackJob = launch {
            while (isActive) {
                val (x, y) = layout.attack.px(w, h)
                tap(touch.slotTapB, x, y)
                delay(Humanizer.gapMs())
            }
        }
    }

    private fun stopCombat() {
        attackJob?.cancel(); attackJob = null
        comboJob?.cancel(); comboJob = null
        touch.up(touch.slotTapA); touch.up(touch.slotTapB)
    }

    // ---------------------------------------------------------------- التقدم في المسار

    private fun advance(ally: Target?, now: Long) {
        stopCombat()
        if (ally != null) {
            cautiousCycleStart = 0
            // نقف خلف الجنود (باتجاه القاعدة) على محور المسار 45°
            val bx = ally.x + BASE_DX * 0.07f * w
            val by = ally.y + BASE_DY * 0.07f * w
            val dx = bx - w / 2f; val dy = by - h / 2f
            val len = hypot(dx, dy)
            if (len / w < 0.05f) { releaseJoystick(); status(BotState.WATCHING, "خلف الجنود") }
            else { steer(dx / len, dy / len, now); status(BotState.ADVANCING, "خلف الجنود") }
        } else {
            // بدون جنود: ثانيتان تقدّم بزاوية 45° نحو أعلى اليمين ثم ثانيتان مراقبة
            if (cautiousCycleStart == 0L) cautiousCycleStart = now
            val phase = (now - cautiousCycleStart) % 4000
            if (phase < 2000 || now < detourUntil) {
                steer(LANE_DX, LANE_DY, now)
                status(if (now < detourUntil) BotState.UNSTUCK else BotState.ADVANCING, "بحذر")
            } else { releaseJoystick(); status(BotState.WATCHING) }
        }
    }

    // ---------------------------------------------------------------- منع التعثر

    private fun startDetour(now: Long) {
        detourUntil = now + DETOUR_MS
        detourSign = -detourSign // نبدّل بين اليمين واليسار في كل مرة
        stuck.reset()
    }

    /** يحرّك العصا باتجاه (dx, dy)، مُداراً 90° أثناء الالتفاف حول جدار. */
    private fun steer(dx: Float, dy: Float, now: Long) {
        if (now < detourUntil) {
            // تدوير 90°: (dx, dy) → (-dy, dx) أو (dy, -dx)
            holdJoystick(-dy * detourSign, dx * detourSign)
        } else {
            holdJoystick(dx, dy)
        }
    }

    // ---------------------------------------------------------------- اللمس

    private fun holdJoystick(dx: Float, dy: Float) {
        val (cx, cy) = layout.joystickCenter.px(w, h)
        val r = layout.joystickRadius * w
        if (!joystickHeld) {
            touch.down(touch.slotJoystick, Humanizer.jitter(cx), Humanizer.jitter(cy))
            joystickHeld = true
        }
        val len = hypot(dx, dy).coerceAtLeast(0.001f)
        touch.move(touch.slotJoystick, cx + dx / len * r + rnd(4f), cy + dy / len * r + rnd(4f))
    }

    private fun releaseJoystick() {
        if (!joystickHeld) return
        touch.up(touch.slotJoystick)
        joystickHeld = false
    }

    private suspend fun tap(slot: Int, x: Float, y: Float) {
        if (!inGame) return
        val jx = Humanizer.jitter(x); val jy = Humanizer.jitter(y)
        // لا نلمس النافذة العائمة أبداً (حتى لا يضغط البوت زر الإيقاف بنفسه)
        overlayRect()?.let { o -> if (jx >= o[0] && jx < o[2] && jy >= o[1] && jy < o[3]) return }
        touch.down(slot, jx, jy)
        delay(Humanizer.holdMs())
        touch.up(slot)
    }

    private fun rnd(a: Float) = (Math.random().toFloat() * 2 - 1) * a
    private fun pct(hp: Float) = "${(hp * 100).toInt()}%"

    private fun status(s: BotState, extra: String = "") {
        lastState = s
        onStatus(s, extra)
    }
}
