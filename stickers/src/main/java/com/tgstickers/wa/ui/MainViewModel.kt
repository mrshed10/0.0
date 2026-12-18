package com.tgstickers.wa.ui

import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.tgstickers.wa.convert.StickerConverter
import com.tgstickers.wa.convert.WhatsAppSpec
import com.tgstickers.wa.telegram.StickerKind
import com.tgstickers.wa.telegram.StickerLink
import com.tgstickers.wa.telegram.TelegramApi
import com.tgstickers.wa.telegram.TgSticker
import com.tgstickers.wa.telegram.TgStickerSet
import com.tgstickers.wa.whatsapp.PackSplitter
import com.tgstickers.wa.whatsapp.PackSticker
import com.tgstickers.wa.whatsapp.StickerPack
import com.tgstickers.wa.whatsapp.StickerPackStore
import com.tgstickers.wa.whatsapp.WhatsAppApp
import com.tgstickers.wa.whatsapp.WhatsAppHelper
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import java.io.File

/** شريط التقدم: fraction < 0 يعني تقدّماً غير محدد. */
data class ProgressState(val fraction: Float, val text: String)

data class PackUi(val pack: StickerPack, val addedTo: Set<WhatsAppApp>)

data class UiState(
    val token: String = "",
    val tokenSaved: Boolean = false,
    val publisher: String = "",
    val link: String = "",
    val set: TgStickerSet? = null,
    val selected: Set<String> = emptySet(),
    val progress: ProgressState? = null,
    val packs: List<PackUi> = emptyList(),
    val installedApps: List<WhatsAppApp> = emptyList(),
    val message: String? = null,
) {
    val busy get() = progress != null
}

class MainViewModel(app: Application) : AndroidViewModel(app) {
    private val ctx: Context get() = getApplication()
    private val prefs = app.getSharedPreferences("settings", Context.MODE_PRIVATE)
    private val converter = StickerConverter(app.cacheDir)

    private val _state = MutableStateFlow(
        UiState(
            token = prefs.getString(KEY_TOKEN, "").orEmpty(),
            tokenSaved = !prefs.getString(KEY_TOKEN, "").isNullOrBlank(),
            publisher = prefs.getString(KEY_PUBLISHER, DEFAULT_PUBLISHER).orEmpty(),
        )
    )
    val state: StateFlow<UiState> = _state

    /** معاينات الملصقات حسب file_unique_id. */
    val thumbnails = mutableStateMapOf<String, ImageBitmap>()
    private var thumbsJob: Job? = null

    init {
        refreshPacks()
    }

    // ---------------- الإعدادات ----------------

    fun onTokenChange(v: String) = _state.update { it.copy(token = v.trim(), tokenSaved = false) }
    fun onPublisherChange(v: String) = _state.update { it.copy(publisher = v.take(WhatsAppSpec.MAX_TEXT_LENGTH)) }
    fun onLinkChange(v: String) = _state.update { it.copy(link = v) }
    fun consumeMessage() = _state.update { it.copy(message = null) }
    fun editToken() = _state.update { it.copy(tokenSaved = false) }

    fun saveSettings(): Boolean {
        val s = _state.value
        if (!TelegramApi.looksLikeToken(s.token)) {
            toast("صيغة التوكن غير صحيحة. مثال: 123456789:ABCdef...")
            return false
        }
        prefs.edit()
            .putString(KEY_TOKEN, s.token)
            .putString(KEY_PUBLISHER, s.publisher.ifBlank { DEFAULT_PUBLISHER })
            .apply()
        _state.update { it.copy(tokenSaved = true) }
        return true
    }

    fun onSharedText(text: String?) {
        if (text.isNullOrBlank()) return
        if (StickerLink.parseSetName(text) != null) _state.update { it.copy(link = text.trim()) }
    }

    // ---------------- جلب الحزمة ----------------

    fun fetchSet() {
        val s = _state.value
        if (s.busy) return
        if (!s.tokenSaved && !saveSettings()) return
        val name = StickerLink.parseSetName(s.link) ?: run {
            toast("رابط غير صالح. الصيغة: t.me/addstickers/اسم_الحزمة"); return
        }
        thumbsJob?.cancel()
        thumbnails.clear()
        viewModelScope.launch {
            setProgress(-1f, "جاري جلب الحزمة…")
            try {
                val set = TelegramApi(s.token).getStickerSet(name)
                _state.update { it.copy(set = set, selected = set.stickers.map { st -> st.uniqueId }.toSet()) }
                loadThumbnails(set, s.token)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                toast(e.message ?: "حدث خطأ")
            } finally {
                clearProgress()
            }
        }
    }

    private fun loadThumbnails(set: TgStickerSet, token: String) {
        val api = TelegramApi(token)
        val limiter = Semaphore(6)
        thumbsJob = viewModelScope.launch {
            set.stickers.forEach { st ->
                launch {
                    val fileId = st.thumbFileId ?: st.fileId.takeIf { st.kind == StickerKind.STATIC } ?: return@launch
                    limiter.withPermit {
                        runCatching {
                            val bytes = api.downloadFile(fileId).bytes
                            withContext(Dispatchers.Default) {
                                val opts = BitmapFactory.Options().apply { inSampleSize = if (bytes.size > 40_000) 4 else 1 }
                                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts)?.asImageBitmap()
                            }
                        }.getOrNull()?.let { thumbnails[st.uniqueId] = it }
                    }
                }
            }
        }
    }

    fun toggle(sticker: TgSticker) = _state.update {
        val sel = if (sticker.uniqueId in it.selected) it.selected - sticker.uniqueId else it.selected + sticker.uniqueId
        it.copy(selected = sel)
    }

    fun toggleAll() = _state.update {
        val all = it.set?.stickers.orEmpty().map { s -> s.uniqueId }.toSet()
        it.copy(selected = if (it.selected.size == all.size) emptySet() else all)
    }

    // ---------------- التحويل وإنشاء الحزم ----------------

    private class Staged(val file: File, val emoji: String?, val animated: Boolean, val tray: Bitmap)

    fun convertSelected() {
        val s = _state.value
        val set = s.set ?: return
        if (s.busy) return
        val chosen = set.stickers.filter { it.uniqueId in s.selected }
        if (chosen.isEmpty()) { toast("اختر ملصقاً واحداً على الأقل"); return }
        val api = TelegramApi(s.token)
        val publisher = s.publisher.ifBlank { DEFAULT_PUBLISHER }

        viewModelScope.launch {
            val staging = File(ctx.cacheDir, "staging").apply { deleteRecursively(); mkdirs() }
            val staged = ArrayList<Staged>()
            var failed = 0
            try {
                chosen.forEachIndexed { i, st ->
                    val kindLabel = when (st.kind) {
                        StickerKind.STATIC -> "ثابت"
                        StickerKind.ANIMATED_TGS -> "متحرك"
                        StickerKind.VIDEO_WEBM -> "فيديو"
                    }
                    setProgress(i / chosen.size.toFloat(), "تنزيل وتحويل الملصق ${i + 1} من ${chosen.size} ($kindLabel)")
                    try {
                        val bytes = api.downloadFile(st.fileId).bytes
                        val converted = withContext(Dispatchers.Default) {
                            when (st.kind) {
                                StickerKind.STATIC -> converter.convertStatic(bytes)
                                StickerKind.ANIMATED_TGS -> converter.convertTgs(bytes)
                                StickerKind.VIDEO_WEBM -> converter.convertWebm(bytes)
                            }
                        }
                        val f = File(staging, "$i.webp").apply { writeBytes(converted.webp) }
                        staged += Staged(f, st.emoji, converted.animated, converted.tray)
                    } catch (e: CancellationException) {
                        throw e
                    } catch (e: Exception) {
                        failed++
                    }
                }
                if (staged.isEmpty()) { toast("تعذّر تحويل الملصقات المختارة"); return@launch }

                setProgress(1f, "إنشاء الحزم وأيقوناتها…")
                val packs = withContext(Dispatchers.IO) { buildPacks(set, staged, publisher) }
                StickerPackStore.add(ctx, packs)
                refreshPacks()
                val padded = staged.groupBy { it.animated }.values.any { it.size < WhatsAppSpec.MIN_STICKERS_PER_PACK }
                toast(buildString {
                    append("تم إنشاء ${packs.size} حزمة (${staged.size} ملصق)")
                    if (failed > 0) append("، وفشل تحويل $failed")
                    if (padded) append(". كُرّرت بعض الملصقات لبلوغ الحد الأدنى (3)")
                })
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                toast(e.message ?: "حدث خطأ أثناء التحويل")
            } finally {
                staged.forEach { it.tray.recycle() }
                staging.deleteRecursively()
                clearProgress()
            }
        }
    }

    /** واتساب لا يسمح بخلط الثابت والمتحرك في حزمة واحدة، ثم كل نوع يُقسَّم إلى حزم 3–30. */
    private fun buildPacks(set: TgStickerSet, staged: List<Staged>, publisher: String): List<StickerPack> {
        val result = ArrayList<StickerPack>()
        val stamp = System.currentTimeMillis()
        val groups = listOf(false, true).map { a -> a to staged.filter { it.animated == a } }.filter { it.second.isNotEmpty() }
        val multiType = groups.size > 1
        for ((animated, items) in groups) {
            val chunks = PackSplitter.split(items)
            chunks.forEachIndexed { index, chunk ->
                val identifier = sanitizeIdentifier("${set.name}_${if (animated) "a" else "s"}${index + 1}_$stamp")
                val dir = StickerPackStore.packDir(ctx, identifier).apply { mkdirs() }
                val stickers = chunk.mapIndexed { j, item ->
                    val fileName = "%02d.webp".format(j + 1)
                    item.file.copyTo(File(dir, fileName), overwrite = true)
                    PackSticker(fileName, emojisFor(item.emoji))
                }
                File(dir, StickerPackStore.TRAY_FILE).writeBytes(StickerConverter.encodeTray(chunk.first().tray))
                val name = buildString {
                    append(set.title)
                    if (multiType) append(if (animated) " • متحركة" else " • ثابتة")
                    if (chunks.size > 1) append(" (${index + 1}/${chunks.size})")
                }
                result += StickerPack(
                    identifier = identifier,
                    name = name.take(WhatsAppSpec.MAX_TEXT_LENGTH),
                    publisher = publisher.take(WhatsAppSpec.MAX_TEXT_LENGTH),
                    trayImageFile = StickerPackStore.TRAY_FILE,
                    animated = animated,
                    imageDataVersion = "1",
                    stickers = stickers,
                    createdAt = stamp,
                )
            }
        }
        return result
    }

    // ---------------- واتساب ----------------

    fun refreshPacks() {
        viewModelScope.launch(Dispatchers.IO) {
            val installed = WhatsAppHelper.installedApps(ctx)
            val packs = StickerPackStore.loadAll(ctx).sortedByDescending { it.createdAt }.map { p ->
                PackUi(p, installed.filter { app -> WhatsAppHelper.isPackAdded(ctx, app, p.identifier) }.toSet())
            }
            _state.update { it.copy(packs = packs, installedApps = installed) }
        }
    }

    fun deletePack(pack: StickerPack) {
        viewModelScope.launch(Dispatchers.IO) {
            StickerPackStore.delete(ctx, pack.identifier)
            refreshPacks()
        }
    }

    fun onWhatsAppResult(resultCode: Int, data: Intent?) {
        when {
            resultCode == Activity.RESULT_OK -> toast("تمت إضافة الحزمة إلى واتساب ✓")
            data?.getStringExtra(WhatsAppHelper.EXTRA_VALIDATION_ERROR) != null ->
                toast("رفض واتساب الحزمة: " + data.getStringExtra(WhatsAppHelper.EXTRA_VALIDATION_ERROR))
        }
        refreshPacks()
    }

    fun toast(msg: String) = _state.update { it.copy(message = msg) }

    private fun setProgress(f: Float, text: String) = _state.update { it.copy(progress = ProgressState(f, text)) }
    private fun clearProgress() = _state.update { it.copy(progress = null) }

    companion object {
        private const val KEY_TOKEN = "bot_token"
        private const val KEY_PUBLISHER = "publisher"
        private const val DEFAULT_PUBLISHER = "Telegram Stickers"
        private const val FALLBACK_EMOJI = "😀"

        /** واتساب يقبل في المعرّف: حروفاً لاتينية وأرقاماً و _ - . والمسافة، وبحد 128 حرفاً. */
        fun sanitizeIdentifier(raw: String) = raw.replace(Regex("[^A-Za-z0-9_.\\- ]"), "_").take(WhatsAppSpec.MAX_TEXT_LENGTH)

        fun emojisFor(emoji: String?) = listOf(emoji?.takeIf { it.isNotBlank() } ?: FALLBACK_EMOJI)
    }
}
