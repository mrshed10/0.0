package com.tgstickers.wa.whatsapp

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

data class PackSticker(val fileName: String, val emojis: List<String>)

data class StickerPack(
    val identifier: String,
    val name: String,
    val publisher: String,
    val trayImageFile: String,
    val animated: Boolean,
    val imageDataVersion: String,
    val stickers: List<PackSticker>,
    val createdAt: Long,
)

/**
 * تخزين الحزم محلياً: filesDir/packs/<identifier>/ للملفات و filesDir/packs/index.json للبيانات.
 * يقرأ منه كل من الواجهة و StickerContentProvider (الذي يستدعيه واتساب).
 */
object StickerPackStore {
    const val TRAY_FILE = "tray.png"
    private const val INDEX = "index.json"
    private val lock = Any()

    fun rootDir(context: Context) = File(context.filesDir, "packs").apply { mkdirs() }

    fun packDir(context: Context, identifier: String) = File(rootDir(context), identifier)

    fun loadAll(context: Context): List<StickerPack> = synchronized(lock) {
        val file = File(rootDir(context), INDEX)
        if (!file.exists()) return emptyList()
        return try {
            val arr = JSONArray(file.readText())
            (0 until arr.length()).map { fromJson(arr.getJSONObject(it)) }
        } catch (e: Exception) {
            emptyList()
        }
    }

    fun find(context: Context, identifier: String): StickerPack? =
        loadAll(context).firstOrNull { it.identifier == identifier }

    fun add(context: Context, packs: List<StickerPack>) = synchronized(lock) {
        save(context, loadAll(context) + packs)
    }

    fun delete(context: Context, identifier: String) = synchronized(lock) {
        save(context, loadAll(context).filterNot { it.identifier == identifier })
        packDir(context, identifier).deleteRecursively()
    }

    private fun save(context: Context, packs: List<StickerPack>) {
        val arr = JSONArray().apply { packs.forEach { put(toJson(it)) } }
        val file = File(rootDir(context), INDEX)
        val tmp = File(file.parentFile, "$INDEX.tmp")
        tmp.writeText(arr.toString())
        tmp.renameTo(file)
    }

    private fun toJson(p: StickerPack) = JSONObject().apply {
        put("identifier", p.identifier)
        put("name", p.name)
        put("publisher", p.publisher)
        put("tray", p.trayImageFile)
        put("animated", p.animated)
        put("version", p.imageDataVersion)
        put("createdAt", p.createdAt)
        put("stickers", JSONArray().apply {
            p.stickers.forEach { s ->
                put(JSONObject().put("file", s.fileName).put("emojis", JSONArray(s.emojis)))
            }
        })
    }

    private fun fromJson(o: JSONObject): StickerPack {
        val arr = o.getJSONArray("stickers")
        return StickerPack(
            identifier = o.getString("identifier"),
            name = o.getString("name"),
            publisher = o.getString("publisher"),
            trayImageFile = o.getString("tray"),
            animated = o.getBoolean("animated"),
            imageDataVersion = o.getString("version"),
            createdAt = o.optLong("createdAt"),
            stickers = (0 until arr.length()).map { i ->
                val s = arr.getJSONObject(i)
                val e = s.getJSONArray("emojis")
                PackSticker(s.getString("file"), (0 until e.length()).map { e.getString(it) })
            },
        )
    }
}
