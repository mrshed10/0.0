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
 *
 * The activity is exported, so any app can send it an explicit intent with
 * any URI, whatever the manifest's filters say. Only content:// URIs of
 * other apps are read: a file:// URI or one of this app's own providers
 * could otherwise make it open (and then let the user share) its own
 * private files. Copies stop at [MAX_BYTES].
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

    /** Null when [uri] may be read, else the reason it is refused. */
    private fun refusal(uri: Uri): String? {
        if (uri.scheme?.lowercase() != "content") return REJECT_BLOCKED
        val authority = uri.authority?.lowercase() ?: return REJECT_BLOCKED
        val own = context.packageName.lowercase()
        if (authority == own || authority.startsWith("$own.")) return REJECT_BLOCKED
        return null
    }

    private fun declaredSize(uri: Uri): Long? = try {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { c ->
            if (c.moveToFirst() && !c.isNull(0)) c.getLong(0) else null
        }
    } catch (_: Exception) {
        null
    }

    /** Path of the copy, or `rejected:<reason>` (see [REJECT_BLOCKED], [REJECT_TOO_LARGE]), or null on failure. */
    private fun copyToCache(uri: Uri): String? {
        refusal(uri)?.let { return "rejected:$it" }
        if ((declaredSize(uri) ?: 0L) > MAX_BYTES) return "rejected:$REJECT_TOO_LARGE"
        try {
            val dir = File(context.cacheDir, "incoming").apply { mkdirs() }
            val name = displayName(uri)
            val tmp = File(dir, "incoming.part")
            var tooLarge = false
            context.contentResolver.openInputStream(uri)?.use { input ->
                tmp.outputStream().use { out ->
                    // The declared size can lie or be missing: count as it comes.
                    val buf = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > MAX_BYTES) {
                            tooLarge = true
                            break
                        }
                        out.write(buf, 0, n)
                    }
                }
            }
            if (tooLarge) {
                tmp.delete()
                return "rejected:$REJECT_TOO_LARGE"
            }
            val ext = extensionFor(uri, name, tmp)
            val base = if (name.substringAfterLast('.', "").lowercase() == ext) name else "$name.$ext"
            val out = File(dir, base)
            out.delete()
            if (!tmp.renameTo(out)) throw IllegalStateException("rename failed")
            return out.absolutePath
        } catch (_: Exception) {
            File(context.cacheDir, "incoming/incoming.part").delete()
            return null
        }
    }

    companion object {
        /** Largest file accepted from another app (1 GB). */
        const val MAX_BYTES = 1024L * 1024 * 1024
        const val REJECT_BLOCKED = "blocked"
        const val REJECT_TOO_LARGE = "tooLarge"

        private val known = setOf("pdf", "docx", "xlsx", "pptx")
        private val mimeToExt = mapOf(
            "application/pdf" to "pdf",
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document" to "docx",
            "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" to "xlsx",
            "application/vnd.openxmlformats-officedocument.presentationml.presentation" to "pptx",
        )
    }
}
