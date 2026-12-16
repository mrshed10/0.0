package com.mobabot.bot

/**
 * إطار شاشة خام بصيغة RGBA (أو BGRA) بدون نسخ: يُقرأ مباشرة من مخزن screencap.
 */
class Frame(
    val width: Int,
    val height: Int,
    val data: ByteArray,
    val offset: Int = 0,
    val bgra: Boolean = false,
) {
    private val rOff = if (bgra) 2 else 0
    private val bOff = if (bgra) 0 else 2

    fun r(x: Int, y: Int) = data[offset + (y * width + x) * 4 + rOff].toInt() and 0xff
    fun g(x: Int, y: Int) = data[offset + (y * width + x) * 4 + 1].toInt() and 0xff
    fun b(x: Int, y: Int) = data[offset + (y * width + x) * 4 + bOff].toInt() and 0xff
}
