package com.tgstickers.wa.telegram

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

/** نوع الملصق في تيليجرام. */
enum class StickerKind { STATIC, ANIMATED_TGS, VIDEO_WEBM }

data class TgSticker(
    val fileId: String,
    val uniqueId: String,
    val emoji: String?,
    val kind: StickerKind,
    val width: Int,
    val height: Int,
    val thumbFileId: String?,
)

data class TgStickerSet(
    val name: String,
    val title: String,
    val stickers: List<TgSticker>,
)

class TelegramException(message: String) : IOException(message)

/**
 * عميل بسيط لـ Telegram Bot API: getStickerSet و getFile وتنزيل الملفات.
 * التوكن لا يُكتب في أي سجل.
 */
class TelegramApi(
    private val token: String,
    private val client: OkHttpClient = defaultClient,
) {
    private val apiBase = "https://api.telegram.org/bot$token/"
    private val fileBase = "https://api.telegram.org/file/bot$token/"

    suspend fun getStickerSet(name: String): TgStickerSet = withContext(Dispatchers.IO) {
        val result = call("getStickerSet", "name" to name).getJSONObject("result")
        val arr = result.getJSONArray("stickers")
        val stickers = (0 until arr.length()).map { i ->
            val s = arr.getJSONObject(i)
            val kind = when {
                s.optBoolean("is_video") -> StickerKind.VIDEO_WEBM
                s.optBoolean("is_animated") -> StickerKind.ANIMATED_TGS
                else -> StickerKind.STATIC
            }
            val thumb = s.optJSONObject("thumbnail") ?: s.optJSONObject("thumb")
            TgSticker(
                fileId = s.getString("file_id"),
                uniqueId = s.getString("file_unique_id"),
                emoji = s.optString("emoji").takeIf { it.isNotBlank() },
                kind = kind,
                width = s.optInt("width", 512),
                height = s.optInt("height", 512),
                thumbFileId = thumb?.optString("file_id")?.takeIf { it.isNotBlank() },
            )
        }
        TgStickerSet(result.getString("name"), result.optString("title", name), stickers)
    }

    /** يحصل على file_path ثم ينزّل محتوى الملف (حد Bot API هو 20MB، والملصقات أصغر بكثير). */
    suspend fun downloadFile(fileId: String): DownloadedFile = withContext(Dispatchers.IO) {
        val path = call("getFile", "file_id" to fileId).getJSONObject("result").getString("file_path")
        val request = Request.Builder().url(fileBase + path).build()
        client.newCall(request).execute().use { resp ->
            if (!resp.isSuccessful) throw TelegramException("فشل تنزيل الملف (${resp.code})")
            DownloadedFile(path, resp.body!!.bytes())
        }
    }

    private fun call(method: String, vararg params: Pair<String, String>): JSONObject {
        val url = (apiBase + method).toHttpUrl().newBuilder().apply {
            params.forEach { (k, v) -> addQueryParameter(k, v) }
        }.build()
        val body = try {
            client.newCall(Request.Builder().url(url).build()).execute().use { it.body?.string().orEmpty() }
        } catch (e: IOException) {
            throw TelegramException("تعذّر الاتصال بتيليجرام: تحقق من الإنترنت")
        }
        val json = try { JSONObject(body) } catch (e: Exception) {
            throw TelegramException("استجابة غير متوقعة من تيليجرام")
        }
        if (!json.optBoolean("ok")) {
            val desc = json.optString("description")
            throw TelegramException(
                when {
                    json.optInt("error_code") in listOf(401, 404) -> "توكن البوت غير صالح"
                    desc.contains("Unauthorized", true) -> "توكن البوت غير صالح"
                    desc.contains("STICKERSET_INVALID", true) -> "حزمة الملصقات غير موجودة، تحقق من الرابط"
                    else -> "خطأ من تيليجرام: $desc"
                }
            )
        }
        return json
    }

    class DownloadedFile(val path: String, val bytes: ByteArray)

    companion object {
        val defaultClient: OkHttpClient by lazy {
            OkHttpClient.Builder()
                .connectTimeout(20, TimeUnit.SECONDS)
                .readTimeout(60, TimeUnit.SECONDS)
                .build()
        }

        private val TOKEN_REGEX = Regex("""^\d{5,}:[A-Za-z0-9_-]{30,}$""")

        fun looksLikeToken(token: String) = TOKEN_REGEX.matches(token.trim())
    }
}
