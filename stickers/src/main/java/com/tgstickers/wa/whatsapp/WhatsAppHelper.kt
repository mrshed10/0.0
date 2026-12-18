package com.tgstickers.wa.whatsapp

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import com.tgstickers.wa.BuildConfig

enum class WhatsAppApp(val packageName: String, val label: String) {
    CONSUMER("com.whatsapp", "واتساب"),
    BUSINESS("com.whatsapp.w4b", "واتساب بزنس"),
}

/** إضافة الحزم إلى واتساب عبر ENABLE_STICKER_PACK والتحقق من حالتها. */
object WhatsAppHelper {
    private const val ACTION_ENABLE_STICKER_PACK = "com.whatsapp.intent.action.ENABLE_STICKER_PACK"
    private const val EXTRA_STICKER_PACK_ID = "sticker_pack_id"
    private const val EXTRA_STICKER_PACK_AUTHORITY = "sticker_pack_authority"
    private const val EXTRA_STICKER_PACK_NAME = "sticker_pack_name"
    const val EXTRA_VALIDATION_ERROR = "validation_error"

    fun isInstalled(context: Context, app: WhatsAppApp): Boolean = try {
        context.packageManager.getApplicationInfo(app.packageName, 0).enabled
    } catch (e: PackageManager.NameNotFoundException) {
        false
    }

    fun installedApps(context: Context) = WhatsAppApp.entries.filter { isInstalled(context, it) }

    fun createAddIntent(pack: StickerPack, app: WhatsAppApp?): Intent =
        Intent(ACTION_ENABLE_STICKER_PACK).apply {
            putExtra(EXTRA_STICKER_PACK_ID, pack.identifier)
            putExtra(EXTRA_STICKER_PACK_AUTHORITY, BuildConfig.CONTENT_PROVIDER_AUTHORITY)
            putExtra(EXTRA_STICKER_PACK_NAME, pack.name)
            if (app != null) setPackage(app.packageName)
        }

    /** يستعلم من مزوّد واتساب الرسمي إن كانت الحزمة مضافة مسبقاً. */
    fun isPackAdded(context: Context, app: WhatsAppApp, identifier: String): Boolean {
        val providerAuthority = app.packageName + ".provider.sticker_whitelist_check"
        if (context.packageManager.resolveContentProvider(providerAuthority, PackageManager.GET_META_DATA) == null) {
            return false
        }
        val uri = Uri.Builder().scheme(ContentResolver.SCHEME_CONTENT).authority(providerAuthority)
            .appendPath("is_whitelisted")
            .appendQueryParameter("authority", BuildConfig.CONTENT_PROVIDER_AUTHORITY)
            .appendQueryParameter("identifier", identifier)
            .build()
        return try {
            context.contentResolver.query(uri, null, null, null, null)?.use { c ->
                c.moveToFirst() && c.getInt(c.getColumnIndexOrThrow("result")) == 1
            } ?: false
        } catch (e: Exception) {
            false
        }
    }
}
