package com.tgstickers.wa.convert

/** شروط واتساب الرسمية للملصقات (WhatsApp Stickers Android sample). */
object WhatsAppSpec {
    const val STICKER_SIZE = 512
    const val STATIC_MAX_BYTES = 100 * 1024
    const val ANIMATED_MAX_BYTES = 500 * 1024
    const val TRAY_SIZE = 96
    const val TRAY_MAX_BYTES = 50 * 1024
    const val MIN_STICKERS_PER_PACK = 3
    const val MAX_STICKERS_PER_PACK = 30
    const val MAX_ANIMATION_MS = 10_000
    const val MIN_FRAME_MS = 8
    const val MAX_EMOJIS = 3
    const val MAX_TEXT_LENGTH = 128
}
