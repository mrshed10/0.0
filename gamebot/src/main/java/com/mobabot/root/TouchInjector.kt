package com.mobabot.root

import android.view.Surface

/**
 * حقن لمس متعدد حقيقي (Multi-touch Protocol B) مباشرة في /dev/input/eventX عبر sendevent.
 *
 * كل إصبع افتراضي يملك "خانة" (slot) مستقلة في نواة النظام، لذلك يمكن إبقاء عصا التحكم مضغوطة
 * في خانة، والضغط على المهارات والهجوم في خانات أخرى في نفس اللحظة.
 * نستخدم الخانات العليا (آخر 3 خانات) لتقليل التعارض مع أصابع المستخدم الحقيقية (0، 1، ...).
 *
 * كل "إطار" لمس (عدة sendevent + SYN_REPORT) يُرسل في سطر واحد إلى جلسة su دائمة.
 */
class TouchInjector(private val device: TouchDevice) {

    private var shell: RootShell? = null
    private var trackingId = 40000
    private val active = HashMap<Int, Int>() // slot -> trackingId

    /** دوران الشاشة الحالي (Surface.ROTATION_*) لتحويل الإحداثيات من الشاشة إلى إحداثيات الحساس. */
    @Volatile var rotation: Int = Surface.ROTATION_0
    /** عطّله إذا كان المحاكي يرسل اللمس بإحداثيات الشاشة المدوّرة أصلاً. */
    @Volatile var compensateRotation: Boolean = true
    /** أبعاد الشاشة المنطقية الحالية (بعد الدوران) بالبكسل. */
    @Volatile var screenW: Int = 1
    @Volatile var screenH: Int = 1

    val slotJoystick get() = device.maxSlot - 2
    val slotTapA get() = device.maxSlot - 1
    val slotTapB get() = device.maxSlot

    @Synchronized
    fun start() {
        if (shell?.isAlive() == true) return
        shell = RootShell.open().also { it.write("exec >/dev/null 2>&1") }
    }

    @Synchronized
    fun stop() {
        releaseAll()
        shell?.close()
        shell = null
    }

    @Synchronized
    fun down(slot: Int, x: Float, y: Float) {
        if (slot in active) { move(slot, x, y); return }
        val (dx, dy) = map(x, y)
        val id = trackingId++.also { if (trackingId > 65000) trackingId = 40000 }
        val wasEmpty = active.isEmpty()
        active[slot] = id
        val sb = StringBuilder()
        ev(sb, EV_ABS, ABS_MT_SLOT, slot)
        ev(sb, EV_ABS, ABS_MT_TRACKING_ID, id)
        if (device.hasTouchMajor) ev(sb, EV_ABS, ABS_MT_TOUCH_MAJOR, 6)
        if (device.hasPressure) ev(sb, EV_ABS, ABS_MT_PRESSURE, 60)
        ev(sb, EV_ABS, ABS_MT_POSITION_X, dx)
        ev(sb, EV_ABS, ABS_MT_POSITION_Y, dy)
        if (wasEmpty) ev(sb, EV_KEY, BTN_TOUCH, 1)
        syn(sb)
        send(sb)
    }

    @Synchronized
    fun move(slot: Int, x: Float, y: Float) {
        if (slot !in active) { down(slot, x, y); return }
        val (dx, dy) = map(x, y)
        val sb = StringBuilder()
        ev(sb, EV_ABS, ABS_MT_SLOT, slot)
        ev(sb, EV_ABS, ABS_MT_POSITION_X, dx)
        ev(sb, EV_ABS, ABS_MT_POSITION_Y, dy)
        syn(sb)
        send(sb)
    }

    @Synchronized
    fun up(slot: Int) {
        if (active.remove(slot) == null) return
        val sb = StringBuilder()
        ev(sb, EV_ABS, ABS_MT_SLOT, slot)
        ev(sb, EV_ABS, ABS_MT_TRACKING_ID, -1)
        if (active.isEmpty()) ev(sb, EV_KEY, BTN_TOUCH, 0)
        syn(sb)
        send(sb)
    }

    @Synchronized
    fun releaseAll() {
        active.keys.toList().forEach { up(it) }
    }

    /** تحويل من إحداثيات الشاشة (بكسل، بعد الدوران) إلى نطاق قيم حساس اللمس. */
    private fun map(x: Float, y: Float): Pair<Int, Int> {
        val w = screenW.toFloat(); val h = screenH.toFloat()
        val xs = x.coerceIn(0f, w - 1); val ys = y.coerceIn(0f, h - 1)
        // nx, ny كنسبة من الاتجاه الطبيعي (Natural orientation) للحساس
        val (nx, ny) = if (!compensateRotation) xs / w to ys / h else when (rotation) {
            Surface.ROTATION_90 -> (1f - ys / h) to (xs / w)
            Surface.ROTATION_180 -> (1f - xs / w) to (1f - ys / h)
            Surface.ROTATION_270 -> (ys / h) to (1f - xs / w)
            else -> xs / w to ys / h
        }
        val dx = device.minX + (nx * (device.maxX - device.minX)).toInt()
        val dy = device.minY + (ny * (device.maxY - device.minY)).toInt()
        return dx to dy
    }

    private fun ev(sb: StringBuilder, type: Int, code: Int, value: Int) {
        sb.append("sendevent ").append(device.path).append(' ')
            .append(type).append(' ').append(code).append(' ').append(value).append(';')
    }

    private fun syn(sb: StringBuilder) = ev(sb, EV_SYN, SYN_REPORT, 0)

    private fun send(sb: StringBuilder) {
        runCatching { shell?.write(sb.toString()) }
    }

    /** وصف جهاز اللمس كما تُرجعه `getevent -p`. */
    data class TouchDevice(
        val path: String,
        val minX: Int, val maxX: Int,
        val minY: Int, val maxY: Int,
        val maxSlot: Int,
        val hasPressure: Boolean,
        val hasTouchMajor: Boolean,
    )

    companion object {
        const val EV_SYN = 0
        const val EV_KEY = 1
        const val EV_ABS = 3
        const val SYN_REPORT = 0
        const val BTN_TOUCH = 0x14a
        const val ABS_MT_SLOT = 0x2f
        const val ABS_MT_TOUCH_MAJOR = 0x30
        const val ABS_MT_POSITION_X = 0x35
        const val ABS_MT_POSITION_Y = 0x36
        const val ABS_MT_TRACKING_ID = 0x39
        const val ABS_MT_PRESSURE = 0x3a

        /** يبحث عن شاشة اللمس متعددة النقاط بين أجهزة الإدخال. */
        fun detect(): TouchDevice? {
            val out = RootShell.exec("getevent -p") ?: return null
            return parseGetevent(out)
        }

        private val absLine = Regex("""\b([0-9a-f]{4})\s*:\s*value\s+-?\d+,\s*min\s+(-?\d+),\s*max\s+(-?\d+)""")

        fun parseGetevent(out: String): TouchDevice? {
            val candidates = mutableListOf<TouchDevice>()
            var path: String? = null
            val abs = HashMap<Int, Pair<Int, Int>>()
            fun flush() {
                val p = path ?: return
                val x = abs[ABS_MT_POSITION_X]; val y = abs[ABS_MT_POSITION_Y]
                if (x != null && y != null) {
                    candidates += TouchDevice(
                        path = p, minX = x.first, maxX = x.second, minY = y.first, maxY = y.second,
                        maxSlot = abs[ABS_MT_SLOT]?.second ?: 0,
                        hasPressure = ABS_MT_PRESSURE in abs,
                        hasTouchMajor = ABS_MT_TOUCH_MAJOR in abs,
                    )
                }
            }
            for (line in out.lineSequence()) {
                if (line.startsWith("add device")) {
                    flush(); abs.clear()
                    path = line.substringAfter(": ").trim()
                    continue
                }
                absLine.find(line)?.let { m ->
                    abs[m.groupValues[1].toInt(16)] = m.groupValues[2].toInt() to m.groupValues[3].toInt()
                }
            }
            flush()
            // نفضّل الجهاز الذي يدعم الخانات (Protocol B) مع 3 خانات على الأقل
            return candidates.filter { it.maxSlot >= 2 }.maxByOrNull { it.maxSlot }
                ?: candidates.firstOrNull()
        }
    }
}
