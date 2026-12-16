package com.mobabot.bot

import android.content.Context

/** حفظ واسترجاع مواقع الأزرار المضبوطة من المستخدم. */
object LayoutStore {
    private const val PREFS = "layout"

    val keys = listOf("joystick", "attack", "skill1", "skill2", "skill3", "recall")

    fun load(ctx: Context): GameLayout {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val d = GameLayout()
        fun pt(key: String, def: PctPoint) =
            if (p.contains("${key}_x")) PctPoint(p.getFloat("${key}_x", def.x), p.getFloat("${key}_y", def.y)) else def
        return d.copy(
            joystickCenter = pt("joystick", d.joystickCenter),
            attack = pt("attack", d.attack),
            skill1 = pt("skill1", d.skill1),
            skill2 = pt("skill2", d.skill2),
            skill3 = pt("skill3", d.skill3),
            recall = pt("recall", d.recall),
        )
    }

    fun save(ctx: Context, points: Map<String, PctPoint>) {
        val e = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
        points.forEach { (k, v) -> e.putFloat("${k}_x", v.x).putFloat("${k}_y", v.y) }
        e.apply()
    }

    fun reset(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().clear().apply()

    fun points(l: GameLayout) = mapOf(
        "joystick" to l.joystickCenter, "attack" to l.attack, "skill1" to l.skill1,
        "skill2" to l.skill2, "skill3" to l.skill3, "recall" to l.recall,
    )

    fun label(key: String) = when (key) {
        "joystick" -> "عصا"
        "attack" -> "هجوم"
        "skill1" -> "مهارة 1"
        "skill2" -> "مهارة 2"
        "skill3" -> "ألتي 3"
        "recall" -> "عودة"
        else -> key
    }
}
