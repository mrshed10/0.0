package com.mobabot.bot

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
import kotlin.math.hypot

enum class BotState(val label: String) {
    IDLE("متوقف"),
    WAITING("بانتظار ظهور البطل"),
    FIGHTING("يقاتل"),
    CHASING("يلاحق الهدف"),
    RETREATING("يهرب"),
    RECALLING("يعود للقاعدة"),
    ADVANCING("يتقدم"),
    WATCHING("يراقب المحيط"),
    BUYING("يشتري"),
    ERROR("خطأ"),
}

/**
 * عقل البوت: حلقة كل ~300 ملي ثانية تلتقط الشاشة، تحللها، ثم تقرر حسب الأولوية:
 *   1) البقاء (الهروب + العودة للقاعدة)  2) القتال  3) التقدم في المسار
 * والشراء التلقائي يعمل بالتوازي في كل دورة.
 */
class BotEngine(
    private val capturer: ScreenCapturer,
    private val touch: TouchInjector,
    private val onStatus: (BotState, String) -> Unit,
    private val onFrame: (Int, Int) -> Unit = { _, _ -> },
) {
    var layout = GameLayout()
        set(value) { field = value; analyzer.layout = value }
    private val analyzer = ScreenAnalyzer(layout)

    private var scope: CoroutineScope? = null
    private var attackJob: Job? = null
    private var comboJob: Job? = null
    private var lastComboAt = 0L
    private var lastBuyAt = 0L
    private var cautiousCycleStart = 0L
    private var joystickHeld = false
    private var w = 1
    private var h = 1

    val running get() = scope != null

    companion object {
        const val TICK_MS = 300L
        const val RETREAT_HP = 0.35f
        const val ADVANCE_HP = 0.70f
        const val RETREAT_MS = 3500L
        const val RECALL_WAIT_MS = 8000L
    }

    fun start() {
        if (scope != null) return
        val s = CoroutineScope(SupervisorJob() + Dispatchers.Default)
        scope = s
        s.launch {
            try {
                capturer.start()
                touch.start()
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
        status(BotState.IDLE)
    }

    private suspend fun CoroutineScope.loop() {
        var lastHp = 1f
        while (isActive) {
            val t0 = System.currentTimeMillis()
            val frame = capturer.capture()
            w = frame.width; h = frame.height
            onFrame(w, h) // يحدّث أبعاد اللمس والدوران (90° و 270° لهما نفس الأبعاد)
            val a = analyzer.analyze(frame)
            val hp = a.hp ?: lastHp.takeIf { a.enemy != null }
            if (a.hp != null) lastHp = a.hp

            // الشراء التلقائي — نقرة سريعة بالتوازي (خانة لمس مستقلة)
            a.buyIcon?.let { (bx, by) ->
                if (t0 - lastBuyAt > 1500) {
                    lastBuyAt = t0
                    launch { tap(touch.slotTapB, bx, by) }
                    status(BotState.BUYING)
                }
            }

            when {
                // 1) أولوية البقاء
                hp != null && (hp < RETREAT_HP || a.lowHpVignette) -> retreatAndRecall(hp)

                // 2) القتال
                a.enemy != null -> fight(a.enemy)

                // بدون شريط صحة ظاهر (ميت / متجر / شاشة تحميل)
                hp == null -> { stopCombat(); releaseJoystick(); status(BotState.WAITING) }

                // 3) التقدم في المسار
                hp > ADVANCE_HP -> advance(a.ally, t0)

                // صحة متوسطة بلا أعداء: نبقى خلف الجنود إن وُجدوا وإلا ننتظر
                else -> {
                    stopCombat()
                    if (a.ally != null) advance(a.ally, t0) else { releaseJoystick(); status(BotState.WATCHING, pct(hp)) }
                }
            }

            val elapsed = System.currentTimeMillis() - t0
            delay((TICK_MS - elapsed).coerceAtLeast(20) + Humanizer.gapMs() / 3)
        }
    }

    // ---------------------------------------------------------------- البقاء

    private suspend fun CoroutineScope.retreatAndRecall(hp: Float) {
        stopCombat()
        status(BotState.RETREATING, pct(hp))
        // نحو الزاوية السفلية اليسرى (اتجاه القاعدة)
        holdJoystick(-0.72f, 0.70f)
        val end = System.currentTimeMillis() + RETREAT_MS
        while (isActive && System.currentTimeMillis() < end) {
            delay(250)
            holdJoystick(-0.72f + rnd(0.08f), 0.70f + rnd(0.08f)) // تذبذب بسيط في الاتجاه
        }
        releaseJoystick()
        Humanizer.pause()
        val (rx, ry) = layout.recall.px(w, h)
        tap(touch.slotTapA, rx, ry)
        status(BotState.RECALLING)
        delay(RECALL_WAIT_MS)
    }

    // ---------------------------------------------------------------- القتال

    private fun CoroutineScope.fight(t: Target) {
        val (cx, cy) = w / 2f to h / 2f
        ensureAttackSpam()
        if (t.distance > layout.attackRange) {
            status(BotState.CHASING)
            val dx = t.x - cx; val dy = t.y - cy
            val len = hypot(dx, dy).coerceAtLeast(1f)
            holdJoystick(dx / len, dy / len)
        } else {
            status(BotState.FIGHTING)
            releaseJoystick()
            val now = System.currentTimeMillis()
            if (comboJob?.isActive != true && now - lastComboAt > 1200) {
                lastComboAt = now
                comboJob = launch {
                    // المهارة 3 ثم 2 ثم 1 بتتابع سريع
                    for (p in listOf(layout.skill3, layout.skill2, layout.skill1)) {
                        val (x, y) = p.px(w, h)
                        tap(touch.slotTapA, x, y)
                        Humanizer.pause()
                    }
                }
            }
        }
    }

    /** نقر مستمر على الهجوم الأساسي في خانة لمس مستقلة — يعمل بالتوازي مع العصا والمهارات. */
    private fun CoroutineScope.ensureAttackSpam() {
        if (attackJob?.isActive == true) return
        attackJob = launch {
            while (isActive) {
                val (x, y) = layout.attack.px(w, h)
                tap(touch.slotTapB, x, y)
                delay(Humanizer.gapMs() + 40)
            }
        }
    }

    private fun stopCombat() {
        attackJob?.cancel(); attackJob = null
        comboJob?.cancel(); comboJob = null
        touch.up(touch.slotTapA); touch.up(touch.slotTapB)
    }

    // ---------------------------------------------------------------- التقدم

    private fun advance(ally: Target?, now: Long) {
        stopCombat()
        if (ally != null) {
            cautiousCycleStart = 0
            // نقف خلف الجنود قليلاً (باتجاه القاعدة: أسفل اليسار) حتى لا نسبقهم إلى البرج
            val bx = ally.x - 0.05f * w
            val by = ally.y + 0.05f * w
            val dx = bx - w / 2f; val dy = by - h / 2f
            val len = hypot(dx, dy)
            if (len / w < 0.05f) { releaseJoystick(); status(BotState.WATCHING, "خلف الجنود") }
            else { holdJoystick(dx / len, dy / len); status(BotState.ADVANCING, "مع الجنود") }
        } else {
            // تقدم حذر: ثانيتان حركة نحو أعلى اليمين ثم ثانيتان توقف ومراقبة
            if (cautiousCycleStart == 0L) cautiousCycleStart = now
            val phase = (now - cautiousCycleStart) % 4000
            if (phase < 2000) { holdJoystick(0.72f, -0.70f); status(BotState.ADVANCING, "بحذر") }
            else { releaseJoystick(); status(BotState.WATCHING) }
        }
    }

    // ---------------------------------------------------------------- اللمس

    /** يضغط عصا التحكم (أو يحركها إن كانت مضغوطة) باتجاه متجه وحدة (dx, dy). */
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
        touch.down(slot, Humanizer.jitter(x), Humanizer.jitter(y))
        delay(Humanizer.holdMs())
        touch.up(slot)
    }

    private fun rnd(a: Float) = (Math.random().toFloat() * 2 - 1) * a
    private fun pct(hp: Float) = "${(hp * 100).toInt()}%"

    private fun status(s: BotState, extra: String = "") = onStatus(s, extra)
}
