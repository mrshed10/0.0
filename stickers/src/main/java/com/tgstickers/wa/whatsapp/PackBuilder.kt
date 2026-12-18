package com.tgstickers.wa.whatsapp

import android.content.Context
import com.tgstickers.wa.convert.WhatsAppSpec
import java.io.File

/** ملصق محوَّل جاهز على القرص مع أيقونته (PNG 96×96). */
class StagedSticker(val file: File, val emoji: String?, val animated: Boolean, val trayPng: ByteArray)

class BuildResult(val packs: List<StickerPack>, val skippedStatic: Int, val skippedAnimated: Int)

/**
 * يبني حزم واتساب من ملصقات محوَّلة: يفصل الثابت عن المتحرك (واتساب لا يسمح بخلطهما)،
 * ويقسّم كل نوع إلى حزم من 3 إلى 30 ملصقاً، ويتجاهل أي نوع أقل من 3.
 */
object PackBuilder {
    private const val FALLBACK_EMOJI = "😀"

    fun build(
        context: Context,
        items: List<StagedSticker>,
        title: String,
        publisher: String,
        imageDataVersion: String,
        custom: Boolean,
        identifierFor: (animated: Boolean, index: Int) -> String,
    ): BuildResult {
        val packs = ArrayList<StickerPack>()
        val now = System.currentTimeMillis()
        val groups = listOf(false, true).map { a -> a to items.filter { it.animated == a } }.filter { it.second.isNotEmpty() }
        val buildable = groups.filter { it.second.size >= WhatsAppSpec.MIN_STICKERS_PER_PACK }
        for ((animated, group) in buildable) {
            val chunks = PackSplitter.split(group)
            chunks.forEachIndexed { index, chunk ->
                val identifier = sanitizeIdentifier(identifierFor(animated, index))
                val dir = StickerPackStore.packDir(context, identifier).apply { deleteRecursively(); mkdirs() }
                val stickers = chunk.mapIndexed { j, item ->
                    val fileName = "%02d.webp".format(j + 1)
                    item.file.copyTo(File(dir, fileName), overwrite = true)
                    PackSticker(fileName, listOf(item.emoji?.takeIf { it.isNotBlank() } ?: FALLBACK_EMOJI))
                }
                File(dir, StickerPackStore.TRAY_FILE).writeBytes(chunk.first().trayPng)
                val typeSuffix = when {
                    animated && (custom || buildable.size > 1) -> " • متحركة"
                    !animated && !custom && buildable.size > 1 -> " • ثابتة"
                    else -> ""
                }
                val partSuffix = if (chunks.size > 1) " (${index + 1}/${chunks.size})" else ""
                val name = title + typeSuffix + partSuffix
                packs += StickerPack(
                    identifier = identifier,
                    name = name.take(WhatsAppSpec.MAX_TEXT_LENGTH),
                    publisher = publisher.take(WhatsAppSpec.MAX_TEXT_LENGTH),
                    trayImageFile = StickerPackStore.TRAY_FILE,
                    animated = animated,
                    imageDataVersion = imageDataVersion,
                    stickers = stickers,
                    createdAt = now,
                    custom = custom,
                )
            }
        }
        fun skipped(a: Boolean) = groups.firstOrNull { it.first == a }?.second?.size
            ?.takeIf { it < WhatsAppSpec.MIN_STICKERS_PER_PACK } ?: 0
        return BuildResult(packs, skipped(false), skipped(true))
    }

    /** واتساب يقبل في المعرّف: حروفاً لاتينية وأرقاماً و _ - . والمسافة، وبحد 128 حرفاً. */
    fun sanitizeIdentifier(raw: String) = raw.replace(Regex("[^A-Za-z0-9_.\\- ]"), "_").take(WhatsAppSpec.MAX_TEXT_LENGTH)
}
