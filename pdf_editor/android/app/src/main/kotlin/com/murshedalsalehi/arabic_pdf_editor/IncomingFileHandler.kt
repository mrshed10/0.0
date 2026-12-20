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
 * Receives PDFs opened from other apps ("Open with" / "Share to") and copies
 * them into the app cache so the Dart side gets a plain file path.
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
        var n = (name ?: "document.pdf").replace(Regex("[\\\\/:*?\"<>|]"), "_")
        if (!n.lowercase().endsWith(".pdf")) n += ".pdf"
        return n
    }

    private fun copyToCache(uri: Uri): String? = try {
        val dir = File(context.cacheDir, "incoming").apply { mkdirs() }
        val out = File(dir, displayName(uri))
        context.contentResolver.openInputStream(uri)?.use { input ->
            out.outputStream().use { input.copyTo(it) }
        }
        out.absolutePath
    } catch (_: Exception) {
        null
    }
}
