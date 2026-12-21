package com.murshedalsalehi.arabic_pdf_editor

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * Receives PDF and Office (docx/xlsx/pptx) files opened from other apps
 * ("Open with" / "Share to") and copies them into the app cache so the Dart
 * side gets a plain file path with the right extension.
 */
class IncomingFileHandler(private val context: Context, private val channel: MethodChannel) :
    MethodChannel.MethodCallHandler {

    private var pendingUri: Uri? = null
    private val executor = Executors.newSingleThreadExecutor()

    fun handleIntent(intent: Intent?, notify: Boolean) {
        val uri = extractUri(intent) ?: return
        if (notify) {
            executor.execute {
                val path = copyToCache(uri)
                if (path != null) {
                    android.os.Handler(context.mainLooper).post { channel.invokeMethod("onFile", path) }
                }
            }
        } else {
            pendingUri = uri
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getInitialFile" -> {
                val uri = pendingUri
                pendingUri = null
                if (uri == null) {
                    result.success(null)
                    return
                }
                executor.execute {
                    val path = copyToCache(uri)
                    android.os.Handler(context.mainLooper).post { result.success(path) }
                }
            }
            else -> result.notImplemented()
        }
    }

    @Suppress("DEPRECATION")
    private fun extractUri(intent: Intent?): Uri? {
        intent ?: return null
        return when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> intent.getParcelableExtra(Intent.EXTRA_STREAM)
            else -> null
        }
    }

    private fun displayName(uri: Uri): String {
        var name: String? = null
        try {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) name = c.getString(0)
            }
        } catch (_: Exception) {
        }
        if (name.isNullOrBlank()) name = uri.lastPathSegment?.substringAfterLast('/')
        return (name ?: "document").replace(Regex("[\\\\/:*?\"<>|]"), "_")
    }

    /** The extension the file really needs: from its name, else its MIME type, else its first bytes. */
    private fun extensionFor(uri: Uri, name: String, file: File): String {
        val fromName = name.substringAfterLast('.', "").lowercase()
        if (fromName in known) return fromName
        val mime = try { context.contentResolver.getType(uri) } catch (_: Exception) { null }
        mimeToExt[mime]?.let { return it }
        val head = ByteArray(4)
        val n = try { file.inputStream().use { it.read(head) } } catch (_: Exception) { 0 }
        if (n >= 4 && head[0] == '%'.code.toByte() && head[1] == 'P'.code.toByte()) return "pdf"
        // A zip without a usable name or type: Office files are zips, so let the
        // Office importer decide (it rejects anything that is not docx/xlsx/pptx).
        if (n >= 2 && head[0] == 'P'.code.toByte() && head[1] == 'K'.code.toByte()) return "docx"
        return "pdf"
    }

    private fun copyToCache(uri: Uri): String? = try {
        val dir = File(context.cacheDir, "incoming").apply { mkdirs() }
        val name = displayName(uri)
        val tmp = File(dir, "incoming.part")
        context.contentResolver.openInputStream(uri)?.use { input ->
            tmp.outputStream().use { input.copyTo(it) }
        }
        val ext = extensionFor(uri, name, tmp)
        val base = if (name.substringAfterLast('.', "").lowercase() == ext) name else "$name.$ext"
        val out = File(dir, base)
        out.delete()
        if (!tmp.renameTo(out)) throw IllegalStateException("rename failed")
        out.absolutePath
    } catch (_: Exception) {
        File(context.cacheDir, "incoming/incoming.part").delete()
        null
    }

    private companion object {
        val known = setOf("pdf", "docx", "xlsx", "pptx")
        val mimeToExt = mapOf(
            "application/pdf" to "pdf",
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document" to "docx",
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" to "xlsx",
            "application/vnd.openxmlformats-officedocument.presentationml.presentation" to "pptx",
        )
    }
}
