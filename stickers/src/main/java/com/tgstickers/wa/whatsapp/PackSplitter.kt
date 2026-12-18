package com.tgstickers.wa.whatsapp

import com.tgstickers.wa.convert.WhatsAppSpec.MAX_STICKERS_PER_PACK
import com.tgstickers.wa.convert.WhatsAppSpec.MIN_STICKERS_PER_PACK

/**
 * يقسّم الملصقات إلى حزم كل منها بين 3 و30 ملصقاً، بأحجام متقاربة
 * (مثلاً 31 ← 16 + 15 بدلاً من 30 + 1).
 * إذا كان العدد أقل من 3 تُكرَّر الملصقات لبلوغ الحد الأدنى الذي يشترطه واتساب.
 */
object PackSplitter {
    fun <T> split(items: List<T>, min: Int = MIN_STICKERS_PER_PACK, max: Int = MAX_STICKERS_PER_PACK): List<List<T>> {
        if (items.isEmpty()) return emptyList()
        if (items.size < min) return listOf(List(min) { items[it % items.size] })
        val packCount = (items.size + max - 1) / max
        val base = items.size / packCount
        val extra = items.size % packCount
        val result = ArrayList<List<T>>(packCount)
        var start = 0
        for (i in 0 until packCount) {
            val size = base + if (i < extra) 1 else 0
            result += items.subList(start, start + size)
            start += size
        }
        return result
    }
}
