package com.tgstickers.wa.telegram

/**
 * يستخرج اسم الحزمة من أي صيغة شائعة:
 * https://t.me/addstickers/NAME ، t.me/addemoji/NAME ، telegram.me/addstickers/NAME ،
 * tg://addstickers?set=NAME ، أو الاسم مباشرة.
 */
object StickerLink {
    private val NAME = Regex("^[A-Za-z0-9_]{1,64}$")
    private val WEB = Regex("""(?:https?://)?(?:www\.)?(?:t|telegram)\.(?:me|dog)/(?:addstickers|addemoji)/([A-Za-z0-9_]+)""", RegexOption.IGNORE_CASE)
    private val TG = Regex("""tg://(?:addstickers|addemoji)\?set=([A-Za-z0-9_]+)""", RegexOption.IGNORE_CASE)

    fun parseSetName(input: String): String? {
        val text = input.trim()
        WEB.find(text)?.let { return it.groupValues[1] }
        TG.find(text)?.let { return it.groupValues[1] }
        return text.takeIf { NAME.matches(it) }
    }
}
