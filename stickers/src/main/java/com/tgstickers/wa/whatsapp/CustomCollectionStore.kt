package com.tgstickers.wa.whatsapp

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.UUID

/** ملصق مفرد محفوظ في "حزمتي المخصصة" (محوَّل مسبقاً لشروط واتساب). */
data class CustomSticker(
    val id: String,
    val emoji: String?,
    val animated: Boolean,
    val uniqueId: String,
    val sourceSet: String,
    val sourceTitle: String,
    val addedAt: Long,
) {
    val fileName get() = "$id.webp"
    val trayName get() = "${id}_tray.png"
}

class CustomCollection(val revision: Int, val stickers: List<CustomSticker>)

/** عنصر جديد يُضاف إلى المجموعة: ملف WebP محوَّل وأيقونته. */
class NewCustomSticker(
    val webp: File, val trayPng: ByteArray, val emoji: String?, val animated: Boolean,
    val uniqueId: String, val sourceSet: String, val sourceTitle: String,
)

/**
 * تخزين "حزمتي المخصصة": filesDir/custom/ (ملفات WebP + أيقونات) و index.json.
 * رقم revision يزيد مع كل تعديل، ويُستخدم image_data_version ليحدّث واتساب الحزمة.
 */
object CustomCollectionStore {
    private const val INDEX = "index.json"
    private val lock = Any()

    fun dir(context: Context) = File(context.filesDir, "custom").apply { mkdirs() }
    fun file(context: Context, s: CustomSticker) = File(dir(context), s.fileName)
    fun trayFile(context: Context, s: CustomSticker) = File(dir(context), s.trayName)

    fun load(context: Context): CustomCollection = synchronized(lock) {
        val f = File(dir(context), INDEX)
        if (!f.exists()) return CustomCollection(0, emptyList())
        return try {
            val o = JSONObject(f.readText())
            val arr = o.getJSONArray("stickers")
            CustomCollection(o.optInt("revision"), (0 until arr.length()).map { i ->
                val s = arr.getJSONObject(i)
                CustomSticker(
                    id = s.getString("id"),
                    emoji = s.optString("emoji").takeIf { it.isNotBlank() },
                    animated = s.getBoolean("animated"),
                    uniqueId = s.getString("uniqueId"),
                    sourceSet = s.optString("sourceSet"),
                    sourceTitle = s.optString("sourceTitle"),
                    addedAt = s.optLong("addedAt"),
                )
            })
        } catch (e: Exception) {
            CustomCollection(0, emptyList())
        }
    }

    /** يضيف الملصقات غير الموجودة مسبقاً (حسب file_unique_id) ويعيد عدد ما أُضيف. */
    fun add(context: Context, items: List<NewCustomSticker>): Int = synchronized(lock) {
        val current = load(context)
        val existing = current.stickers.map { it.uniqueId }.toMutableSet()
        val added = ArrayList<CustomSticker>()
        val now = System.currentTimeMillis()
        for (item in items) {
            if (!existing.add(item.uniqueId)) continue
            val s = CustomSticker(
                id = UUID.randomUUID().toString().replace("-", ""),
                emoji = item.emoji, animated = item.animated, uniqueId = item.uniqueId,
                sourceSet = item.sourceSet, sourceTitle = item.sourceTitle, addedAt = now,
            )
            item.webp.copyTo(file(context, s), overwrite = true)
            trayFile(context, s).writeBytes(item.trayPng)
            added += s
        }
        if (added.isNotEmpty()) save(context, CustomCollection(current.revision + 1, current.stickers + added))
        return added.size
    }

    fun remove(context: Context, id: String) = synchronized(lock) {
        val current = load(context)
        val target = current.stickers.firstOrNull { it.id == id } ?: return
        file(context, target).delete()
        trayFile(context, target).delete()
        save(context, CustomCollection(current.revision + 1, current.stickers - target))
    }

    private fun save(context: Context, c: CustomCollection) {
        val arr = JSONArray()
        c.stickers.forEach { s ->
            arr.put(JSONObject().apply {
                put("id", s.id); put("emoji", s.emoji ?: ""); put("animated", s.animated)
                put("uniqueId", s.uniqueId); put("sourceSet", s.sourceSet)
                put("sourceTitle", s.sourceTitle); put("addedAt", s.addedAt)
            })
        }
        val f = File(dir(context), INDEX)
        val tmp = File(f.parentFile, "$INDEX.tmp")
        tmp.writeText(JSONObject().put("revision", c.revision).put("stickers", arr).toString())
        tmp.renameTo(f)
    }
}
