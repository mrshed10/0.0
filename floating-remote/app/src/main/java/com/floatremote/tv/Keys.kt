package com.floatremote.tv

import android.view.KeyEvent

object Keys {
    /** الطاقة: محمي دائماً ولا يمكن تخصيصه مهما كانت الإعدادات. */
    private val POWER = setOf(
        KeyEvent.KEYCODE_POWER, KeyEvent.KEYCODE_SLEEP, KeyEvent.KEYCODE_WAKEUP, 276 /* SOFT_SLEEP */,
    )

    /** أزرار الأساس: محمية افتراضياً (الأسهم، OK/Enter، الصوت، الكتم). */
    val BASE = setOf(
        KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_DPAD_LEFT,
        KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER,
        KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_VOLUME_UP, KeyEvent.KEYCODE_VOLUME_DOWN,
        KeyEvent.KEYCODE_VOLUME_MUTE, KeyEvent.KEYCODE_MUTE,
    )

    private val VOLUME = setOf(
        KeyEvent.KEYCODE_VOLUME_UP, KeyEvent.KEYCODE_VOLUME_DOWN, KeyEvent.KEYCODE_VOLUME_MUTE, KeyEvent.KEYCODE_MUTE,
    )

    fun id(e: KeyEvent) = id(e.keyCode, e.scanCode)
    fun id(code: Int, scan: Int) = if (code != KeyEvent.KEYCODE_UNKNOWN) "k$code" else "s$scan"

    fun isPower(code: Int) = code in POWER
    fun isBase(code: Int) = code in BASE
    fun isVolume(code: Int) = code in VOLUME
    fun isProtected(code: Int) = isPower(code) || (isBase(code) && !Prefs.allowBaseKeys)

    private val NAMES = mapOf(
        183 to "الأحمر", 184 to "الأخضر", 185 to "الأصفر", 186 to "الأزرق",
        165 to "INFO", 175 to "SUBTITLE/CC", 233 to "TEXT", 255 to "ASPECT", 172 to "GUIDE",
        82 to "MENU", 4 to "رجوع", 3 to "الرئيسية", 178 to "SOURCE", 170 to "TV", 111 to "Esc",
        66 to "Enter", 23 to "OK", 19 to "أعلى", 20 to "أسفل", 21 to "يسار", 22 to "يمين",
        24 to "رفع الصوت", 25 to "خفض الصوت", 164 to "كتم الصوت", 85 to "تشغيل/إيقاف",
    )

    fun name(code: Int, scan: Int): String = when {
        code == KeyEvent.KEYCODE_UNKNOWN -> "زر خاص (scan $scan)"
        NAMES.containsKey(code) -> NAMES.getValue(code)
        else -> KeyEvent.keyCodeToString(code).removePrefix("KEYCODE_")
    }
}
