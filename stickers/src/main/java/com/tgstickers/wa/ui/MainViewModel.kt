package com.tgstickers.wa.ui

import android.app.Activity
import android.app.Application
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.tgstickers.wa.convert.StickerConverter
import com.tgstickers.wa.convert.WhatsAppSpec
import com.tgstickers.wa.convert.WhatsAppSpec.MAX_STICKERS_PER_PACK
import com.tgstickers.wa.convert.WhatsAppSpec.MIN_STICKERS_PER_PACK
import com.tgstickers.wa.telegram.StickerKind
import com.tgstickers.wa.telegram.StickerLink
import com.tgstickers.wa.telegram.TelegramApi
import com.tgstickers.wa.telegram.TgSticker
import com.tgstickers.wa.telegram.TgStickerSet
import com.tgstickers.wa.whatsapp.BuildResult
import com.tgstickers.wa.whatsapp.CustomCollectionStore
import com.tgstickers.wa.whatsapp.CustomSticker
import com.tgstickers.wa.whatsapp.NewCustomSticker
import com.tgstickers.wa.whatsapp.PackBuilder
import com.tgstickers.wa.whatsapp.StagedSticker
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

/** طلب فتح واتساب لإضافة حزمة (تستهلكه الواجهة). */
data class LaunchRequest(val pack: StickerPack, val app: WhatsAppApp, val nonce: Long = System.nanoTime())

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
    val custom: List<CustomSticker> = emptyList(),
    val message: String? = null,
    val alert: String? = null,
    val chooseAppFor: List<StickerPack>? = null,
    val launch: LaunchRequest? = null,
) {
    val busy get() = progress != null
    val importedPacks get() = packs.filterNot { it.pack.custom }
    val customPacks get() = packs.filter { it.pack.custom }
    val customStatic get() = custom.count { !it.animated }
    val customAnimated get() = custom.count { it.animated }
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

    /** معاينات ملصقات تيليجرام حسب file_unique_id. */
    val thumbnails = mutableStateMapOf<String, ImageBitmap>()
    private var thumbsJob: Job? = null

    private val addQueue = ArrayDeque<StickerPack>()
    private var addApp: WhatsAppApp? = null

    init {
        refreshPacks()
        reloadCustom()
    }

    // ---------------- الإعدادات ----------------

    fun onTokenChange(v: String) = _state.update { it.copy(token = v.trim(), tokenSaved = false) }
    fun onPublisherChange(v: String) = _state.update { it.copy(publisher = v.take(WhatsAppSpec.MAX_TEXT_LENGTH)) }
    fun onLinkChange(v: String) = _state.update { it.copy(link = v) }
    fun consumeMessage() = _state.update { it.copy(message = null) }
    fun dismissAlert() = _state.update { it.copy(alert = null) }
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

    // ---------------- جلب الحزمة والتحديد ----------------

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
                // الملصقات غير محددة افتراضياً
                _state.update { it.copy(set = set, selected = emptySet()) }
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

    fun selectAll() = _state.update { it.copy(selected = it.set?.stickers.orEmpty().map { s -> s.uniqueId }.toSet()) }
    fun clearSelection() = _state.update { it.copy(selected = emptySet()) }

    private fun selectedStickers(): List<TgSticker> {
        val s = _state.value
        return s.set?.stickers.orEmpty().filter { it.uniqueId in s.selected }
    }

    // ---------------- تنزيل وتحويل ----------------

    private class Converted(val sticker: TgSticker, val staged: StagedSticker)

    /** ينزّل الملصقات ويحوّلها إلى ملفات مؤقتة في [dir]؛ يعيد الناجح وعدد الفاشل. */
    private suspend fun downloadAndConvert(stickers: List<TgSticker>, dir: File): Pair<List<Converted>, Int> {
        val api = TelegramApi(_state.value.token)
        val result = ArrayList<Converted>()
        var failed = 0
        stickers.forEachIndexed { i, st ->
            val kindLabel = when (st.kind) {
                StickerKind.STATIC -> "ثابت"
                StickerKind.ANIMATED_TGS -> "متحرك"
                StickerKind.VIDEO_WEBM -> "فيديو"
            }
            setProgress(i / stickers.size.toFloat(), "تنزيل وتحويل الملصق ${i + 1} من ${stickers.size} ($kindLabel)")
            try {
                val bytes = api.downloadFile(st.fileId).bytes
                val staged = withContext(Dispatchers.Default) {
                    val c = when (st.kind) {
                        StickerKind.STATIC -> converter.convertStatic(bytes)
                        StickerKind.ANIMATED_TGS -> converter.convertTgs(bytes)
                        StickerKind.VIDEO_WEBM -> converter.convertWebm(bytes)
                    }
                    val tray = StickerConverter.encodeTray(c.tray)
                    c.tray.recycle()
                    val f = File(dir, "$i.webp").apply { writeBytes(c.webp) }
                    StagedSticker(f, st.emoji, c.animated, tray)
                }
                result += Converted(st, staged)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                failed++
            }
        }
        setProgress(1f, "اكتمل التحويل")
        return result to failed
    }

    private fun stagingDir() = File(ctx.cacheDir, "staging_${System.nanoTime()}").apply { mkdirs() }

    /** يتحقق من شرط واتساب (3 على الأقل من النوع نفسه) قبل البدء؛ يعيد رسالة التنبيه أو null. */
    private fun minimumAlert(staticCount: Int, animatedCount: Int): String? {
        val total = staticCount + animatedCount
        return when {
            total < MIN_STICKERS_PER_PACK ->
                "واتساب يشترط 3 ملصقات على الأقل في الحزمة.\nاخترت $total فقط — اختر ${MIN_STICKERS_PER_PACK - total} أخرى، أو احفظها في \"حزمتي المخصصة\" لتجميعها لاحقاً."
            staticCount in 1 until MIN_STICKERS_PER_PACK || animatedCount in 1 until MIN_STICKERS_PER_PACK ->
                "واتساب لا يسمح بخلط الملصقات الثابتة والمتحركة في حزمة واحدة، ويشترط 3 على الأقل من كل نوع.\n" +
                    "اختيارك: $staticCount ثابت و$animatedCount متحرك. أكمل كل نوع إلى 3 أو ألغِ تحديد النوع الأقل."
            else -> null
        }
    }

    // ---------------- إرسال المحدد إلى واتساب ----------------

    fun sendSelectedToWhatsApp() {
        val s = _state.value
        val set = s.set ?: return
        if (s.busy) return
        val chosen = selectedStickers()
        val animatedCount = chosen.count { it.kind != StickerKind.STATIC }
        minimumAlert(chosen.size - animatedCount, animatedCount)?.let { msg -> _state.update { it.copy(alert = msg) }; return }
        if (!ensureWhatsAppInstalled()) return
        val publisher = s.publisher.ifBlank { DEFAULT_PUBLISHER }
        val stamp = System.currentTimeMillis()

        viewModelScope.launch {
            val staging = stagingDir()
            try {
                val (converted, failed) = downloadAndConvert(chosen, staging)
                setProgress(-1f, "تجهيز الحزمة لواتساب…")
                val result = withContext(Dispatchers.IO) {
                    PackBuilder.build(ctx, converted.map { it.staged }, set.title, publisher, "1", custom = false) { animated, i ->
                        "${set.name}_${if (animated) "a" else "s"}${i + 1}_$stamp"
                    }
                }
                if (result.packs.isEmpty()) {
                    toast("فشل تحويل $failed ملصق فأصبح العدد أقل من 3؛ لم تُنشأ الحزمة")
                    return@launch
                }
                StickerPackStore.add(ctx, result.packs)
                refreshPacks()
                _state.update { it.copy(selected = emptySet()) }
                summarize(result, failed, chosen.size)?.let(::toast)
                requestAdd(result.packs)
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                toast(e.message ?: "حدث خطأ أثناء التحويل")
            } finally {
                staging.deleteRecursively()
                clearProgress()
            }
        }
    }

    private fun summarize(result: BuildResult, failed: Int, requested: Int): String? {
        val notes = ArrayList<String>()
        if (failed > 0) notes += "فشل تحويل $failed من $requested"
        if (result.packs.size > 1) notes += "قُسّمت إلى ${result.packs.size} حزم (الحد $MAX_STICKERS_PER_PACK لكل حزمة وفصل الثابت عن المتحرك)"
        if (result.skippedStatic > 0) notes += "تُرك ${result.skippedStatic} ثابت لأنها أقل من 3"
        if (result.skippedAnimated > 0) notes += "تُرك ${result.skippedAnimated} متحرك لأنها أقل من 3"
        return notes.takeIf { it.isNotEmpty() }?.joinToString(" • ")
    }

    // ---------------- حزمتي المخصصة ----------------

    fun saveSelectedToCustom() {
        val s = _state.value
        val set = s.set ?: return
        if (s.busy) return
        val chosen = selectedStickers()
        if (chosen.isEmpty()) { toast("اختر ملصقاً واحداً على الأقل"); return }
        val existing = s.custom.map { it.uniqueId }.toSet()
        val fresh = chosen.filterNot { it.uniqueId in existing }
        if (fresh.isEmpty()) { toast("الملصقات المختارة موجودة مسبقاً في حزمتك المخصصة"); return }

        viewModelScope.launch {
            val staging = stagingDir()
            try {
                val (converted, failed) = downloadAndConvert(fresh, staging)
                val added = withContext(Dispatchers.IO) {
                    CustomCollectionStore.add(ctx, converted.map {
                        NewCustomSticker(
                            webp = it.staged.file, trayPng = it.staged.trayPng, emoji = it.sticker.emoji,
                            animated = it.staged.animated, uniqueId = it.sticker.uniqueId,
                            sourceSet = set.name, sourceTitle = set.title,
                        )
                    })
                }
                reloadCustom()
                _state.update { it.copy(selected = emptySet()) }
                toast(buildString {
                    append("تم حفظ $added ملصق في حزمتي المخصصة")
                    val dup = chosen.size - fresh.size
                    if (dup > 0) append(" • $dup موجود مسبقاً")
                    if (failed > 0) append(" • فشل تحويل $failed")
                })
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                toast(e.message ?: "تعذّر الحفظ")
            } finally {
                staging.deleteRecursively()
                clearProgress()
            }
        }
    }

    fun removeCustom(sticker: CustomSticker) {
        viewModelScope.launch(Dispatchers.IO) {
            CustomCollectionStore.remove(ctx, sticker.id)
            reloadCustom()
        }
    }

    private fun reloadCustom() {
        viewModelScope.launch(Dispatchers.IO) {
            val c = CustomCollectionStore.load(ctx)
            _state.update { it.copy(custom = c.stickers) }
        }
    }

    fun addCustomToWhatsApp() {
        val s = _state.value
        if (s.busy) return
        if (s.customStatic < MIN_STICKERS_PER_PACK && s.customAnimated < MIN_STICKERS_PER_PACK) {
            _state.update { it.copy(alert = "واتساب يشترط 3 ملصقات على الأقل من النوع نفسه (ثابتة أو متحركة).") }
            return
        }
        if (!ensureWhatsAppInstalled()) return
        val publisher = s.publisher.ifBlank { DEFAULT_PUBLISHER }
        viewModelScope.launch {
            setProgress(-1f, "تجهيز حزمتي المخصصة…")
            try {
                val result = withContext(Dispatchers.IO) {
                    val collection = CustomCollectionStore.load(ctx)
                    val staged = collection.stickers.map {
                        StagedSticker(
                            CustomCollectionStore.file(ctx, it), it.emoji, it.animated,
                            CustomCollectionStore.trayFile(ctx, it).readBytes(),
                        )
                    }
                    // معرّف ثابت + image_data_version = رقم التعديل، ليحدّث واتساب الحزمة نفسها
                    PackBuilder.build(ctx, staged, CUSTOM_TITLE, publisher, collection.revision.toString(), custom = true) { animated, i ->
                        "custom_${if (animated) "animated" else "static"}_${i + 1}"
                    }.also { StickerPackStore.replaceCustom(ctx, it.packs) }
                }
                refreshPacks()
                summarize(result, 0, 0)?.let(::toast)
                requestAdd(result.packs)
            } catch (e: Exception) {
                toast(e.message ?: "تعذّر تجهيز الحزمة")
            } finally {
                clearProgress()
            }
        }
    }

    // ---------------- واتساب ----------------

    private fun ensureWhatsAppInstalled(): Boolean {
        if (WhatsAppHelper.installedApps(ctx).isNotEmpty()) return true
        _state.update { it.copy(alert = "لم يُعثر على واتساب أو واتساب بزنس على هذا الجهاز.") }
        return false
    }

    /** يضيف الحزم واحدة تلو الأخرى؛ يسأل عن التطبيق إن كان واتساب وواتساب بزنس مثبتين معاً. */
    fun requestAdd(packs: List<StickerPack>, app: WhatsAppApp? = null) {
        if (packs.isEmpty()) return
        val installed = WhatsAppHelper.installedApps(ctx)
        when {
            app != null -> startQueue(packs, app)
            installed.isEmpty() -> ensureWhatsAppInstalled()
            installed.size == 1 -> startQueue(packs, installed.first())
            else -> _state.update { it.copy(chooseAppFor = packs) }
        }
    }

    fun chooseApp(app: WhatsAppApp?) {
        val packs = _state.value.chooseAppFor
        _state.update { it.copy(chooseAppFor = null) }
        if (app != null && packs != null) startQueue(packs, app)
    }

    private fun startQueue(packs: List<StickerPack>, app: WhatsAppApp) {
        addQueue.clear(); addQueue.addAll(packs); addApp = app
        launchNext()
    }

    private fun launchNext() {
        val app = addApp ?: return
        val next = addQueue.removeFirstOrNull() ?: return
        _state.update { it.copy(launch = LaunchRequest(next, app)) }
    }

    fun consumeLaunch() = _state.update { it.copy(launch = null) }

    fun onLaunchFailed(app: WhatsAppApp) {
        addQueue.clear()
        toast("${app.label} غير مثبت أو لا يدعم إضافة الملصقات")
    }

    fun onWhatsAppResult(resultCode: Int, data: Intent?) {
        val error = data?.getStringExtra(WhatsAppHelper.EXTRA_VALIDATION_ERROR)
        when {
            resultCode == Activity.RESULT_OK -> toast("تمت إضافة الحزمة إلى واتساب ✓")
            error != null -> toast("رفض واتساب الحزمة: $error")
        }
        if (addQueue.isNotEmpty()) launchNext() else refreshPacks()
    }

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

    fun toast(msg: String) = _state.update { it.copy(message = msg) }

    private fun setProgress(f: Float, text: String) = _state.update { it.copy(progress = ProgressState(f, text)) }
    private fun clearProgress() = _state.update { it.copy(progress = null) }

    companion object {
        private const val KEY_TOKEN = "bot_token"
        private const val KEY_PUBLISHER = "publisher"
        private const val DEFAULT_PUBLISHER = "Telegram Stickers"
        const val CUSTOM_TITLE = "حزمتي المخصصة"
    }
}
