package com.tgstickers.wa.whatsapp

import android.content.ContentProvider
import android.content.ContentValues
import android.content.UriMatcher
import android.content.res.AssetFileDescriptor
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.ParcelFileDescriptor
import com.tgstickers.wa.BuildConfig
import java.io.File

/**
 * مزوّد المحتوى المطلوب من واجهة ملصقات واتساب الرسمية
 * (نفس العقد المستخدم في WhatsApp/stickers sample):
 *   content://<authority>/metadata                 كل الحزم
 *   content://<authority>/metadata/<id>            حزمة واحدة
 *   content://<authority>/stickers/<id>            ملصقات الحزمة
 *   content://<authority>/stickers_asset/<id>/<f>  ملف الملصق أو أيقونة الحزمة
 */
class StickerContentProvider : ContentProvider() {

    private val authority = BuildConfig.CONTENT_PROVIDER_AUTHORITY
    private val matcher = UriMatcher(UriMatcher.NO_MATCH).apply {
        addURI(authority, METADATA, METADATA_CODE)
        addURI(authority, "$METADATA/*", METADATA_SINGLE_CODE)
        addURI(authority, "$STICKERS/*", STICKERS_CODE)
        addURI(authority, "$STICKERS_ASSET/*/*", STICKERS_ASSET_CODE)
    }

    override fun onCreate(): Boolean = true

    override fun query(
        uri: Uri, projection: Array<out String>?, selection: String?,
        selectionArgs: Array<out String>?, sortOrder: String?,
    ): Cursor {
        val ctx = requireNotNull(context)
        val cursor = when (matcher.match(uri)) {
            METADATA_CODE -> metadataCursor(StickerPackStore.loadAll(ctx))
            METADATA_SINGLE_CODE -> metadataCursor(listOfNotNull(StickerPackStore.find(ctx, uri.lastPathSegment.orEmpty())))
            STICKERS_CODE -> stickersCursor(StickerPackStore.find(ctx, uri.lastPathSegment.orEmpty()))
            else -> throw IllegalArgumentException("Unknown URI: $uri")
        }
        cursor.setNotificationUri(ctx.contentResolver, uri)
        return cursor
    }

    private fun metadataCursor(packs: List<StickerPack>): MatrixCursor {
        val cursor = MatrixCursor(
            arrayOf(
                STICKER_PACK_IDENTIFIER_IN_QUERY, STICKER_PACK_NAME_IN_QUERY, STICKER_PACK_PUBLISHER_IN_QUERY,
                STICKER_PACK_ICON_IN_QUERY, ANDROID_APP_DOWNLOAD_LINK_IN_QUERY, IOS_APP_DOWNLOAD_LINK_IN_QUERY,
                PUBLISHER_EMAIL, PUBLISHER_WEBSITE, PRIVACY_POLICY_WEBSITE, LICENSE_AGREEMENT_WEBSITE,
                IMAGE_DATA_VERSION, AVOID_CACHE, ANIMATED_STICKER_PACK,
            )
        )
        for (p in packs) {
            cursor.newRow()
                .add(p.identifier).add(p.name).add(p.publisher).add(p.trayImageFile)
                .add("").add("").add("").add("").add("").add("")
                .add(p.imageDataVersion).add(0).add(if (p.animated) 1 else 0)
        }
        return cursor
    }

    private fun stickersCursor(pack: StickerPack?): MatrixCursor {
        val cursor = MatrixCursor(
            arrayOf(STICKER_FILE_NAME_IN_QUERY, STICKER_FILE_EMOJI_IN_QUERY, STICKER_FILE_ACCESSIBILITY_TEXT_IN_QUERY)
        )
        pack?.stickers?.forEach { s ->
            cursor.addRow(arrayOf<Any>(s.fileName, s.emojis.joinToString(","), ""))
        }
        return cursor
    }

    override fun openAssetFile(uri: Uri, mode: String): AssetFileDescriptor? {
        if (matcher.match(uri) != STICKERS_ASSET_CODE) return null
        val segments = uri.pathSegments
        if (segments.size != 3) return null
        val ctx = requireNotNull(context)
        val identifier = segments[1]
        val fileName = segments[2]
        val pack = StickerPackStore.find(ctx, identifier) ?: return null
        // لا نقدّم إلا الملفات المسجّلة في الحزمة (يمنع تجاوز المسارات)
        val allowed = fileName == pack.trayImageFile || pack.stickers.any { it.fileName == fileName }
        if (!allowed) return null
        val file = File(StickerPackStore.packDir(ctx, identifier), fileName)
        if (!file.exists()) return null
        val pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        return AssetFileDescriptor(pfd, 0, AssetFileDescriptor.UNKNOWN_LENGTH)
    }

    override fun getType(uri: Uri): String? = when (matcher.match(uri)) {
        METADATA_CODE -> "vnd.android.cursor.dir/vnd.$authority.$METADATA"
        METADATA_SINGLE_CODE -> "vnd.android.cursor.item/vnd.$authority.$METADATA"
        STICKERS_CODE -> "vnd.android.cursor.dir/vnd.$authority.$STICKERS"
        STICKERS_ASSET_CODE -> if (uri.lastPathSegment.orEmpty().endsWith(".png")) "image/png" else "image/webp"
        else -> throw IllegalArgumentException("Unknown URI: $uri")
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = throw UnsupportedOperationException()
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int =
        throw UnsupportedOperationException()

    companion object {
        const val STICKER_PACK_IDENTIFIER_IN_QUERY = "sticker_pack_identifier"
        const val STICKER_PACK_NAME_IN_QUERY = "sticker_pack_name"
        const val STICKER_PACK_PUBLISHER_IN_QUERY = "sticker_pack_publisher"
        const val STICKER_PACK_ICON_IN_QUERY = "sticker_pack_icon"
        const val ANDROID_APP_DOWNLOAD_LINK_IN_QUERY = "android_play_store_link"
        const val IOS_APP_DOWNLOAD_LINK_IN_QUERY = "ios_app_download_link"
        const val PUBLISHER_EMAIL = "sticker_pack_publisher_email"
        const val PUBLISHER_WEBSITE = "sticker_pack_publisher_website"
        const val PRIVACY_POLICY_WEBSITE = "sticker_pack_privacy_policy_website"
        const val LICENSE_AGREEMENT_WEBSITE = "sticker_pack_license_agreement_website"
        const val IMAGE_DATA_VERSION = "image_data_version"
        const val AVOID_CACHE = "whatsapp_will_not_cache_stickers"
        const val ANIMATED_STICKER_PACK = "animated_sticker_pack"

        const val STICKER_FILE_NAME_IN_QUERY = "sticker_file_name"
        const val STICKER_FILE_EMOJI_IN_QUERY = "sticker_emoji"
        const val STICKER_FILE_ACCESSIBILITY_TEXT_IN_QUERY = "sticker_accessibility_text"

        const val METADATA = "metadata"
        const val STICKERS = "stickers"
        const val STICKERS_ASSET = "stickers_asset"

        private const val METADATA_CODE = 1
        private const val METADATA_SINGLE_CODE = 2
        private const val STICKERS_CODE = 3
        private const val STICKERS_ASSET_CODE = 4
    }
}
