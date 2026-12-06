package com.quiz100.app

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.view.View
import android.view.WindowManager
import android.webkit.JavascriptInterface
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

/**
 * نسخة الأندرويد: تعرض نفس واجهة الويب المشتركة مع نسخة الكمبيوتر (assets ← quiz100/web)
 * وتضيف جسراً أصلياً (AndroidBridge) لما لا يدعمه WebView:
 *  - القراءة الصوتية عبر TextToSpeech مع قائمة الأصوات المتاحة على الجهاز
 *  - حفظ ملف التصدير في المكان الذي يختاره المستخدم
 *  - فتح ملف للاستيراد (عبر <input type=file>) أو فتح ملف .json من مدير الملفات مباشرة
 */
class MainActivity : Activity() {

    private lateinit var web: WebView
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var pendingSave: String? = null
    private var fileCallback: ValueCallback<Array<Uri>>? = null
    private var pendingImport: String? = null

    companion object {
        private const val REQ_SAVE = 41
        private const val REQ_OPEN = 42
    }

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        web = WebView(this)
        web.setBackgroundColor(0xFF120A2E.toInt())
        web.overScrollMode = View.OVER_SCROLL_NEVER
        setContentView(web)

        with(web.settings) {
            javaScriptEnabled = true
            domStorageEnabled = true              // localStorage لحفظ البيانات
            allowFileAccess = true
            mediaPlaybackRequiresUserGesture = false
            mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
            cacheMode = WebSettings.LOAD_NO_CACHE
            textZoom = 100
        }
        web.addJavascriptInterface(Bridge(), "AndroidBridge")
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val url = request.url.toString()
                if (url.startsWith("file:///android_asset/")) return false
                runCatching { startActivity(Intent(Intent.ACTION_VIEW, request.url)) }
                return true
            }

            override fun onPageFinished(view: WebView, url: String) {
                pendingImport?.let { deliverImport(it) }
                pendingImport = null
            }
        }
        web.webChromeClient = object : WebChromeClient() {
            override fun onShowFileChooser(
                view: WebView,
                callback: ValueCallback<Array<Uri>>,
                params: FileChooserParams
            ): Boolean {
                fileCallback?.onReceiveValue(null)
                fileCallback = callback
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain", "application/octet-stream"))
                }
                return try {
                    startActivityForResult(intent, REQ_OPEN); true
                } catch (e: Exception) {
                    fileCallback = null; false
                }
            }
        }

        tts = TextToSpeech(this) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
            if (ttsReady) {
                tts?.language = Locale("ar", "SA")
                tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(id: String?) {}
                    override fun onDone(id: String?) = js("window.__ttsDone && window.__ttsDone()")
                    @Deprecated("Deprecated in Java")
                    override fun onError(id: String?) = js("window.__ttsDone && window.__ttsDone()")
                })
            }
        }

        handleViewIntent(intent)
        if (savedInstanceState != null) web.restoreState(savedInstanceState)
        else web.loadUrl("file:///android_asset/index.html")
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleViewIntent(intent)
        pendingImport?.let { deliverImport(it); pendingImport = null }
    }

    /** فتح ملف .json من مدير الملفات أو المشاركة ← استيراده في التطبيق */
    private fun handleViewIntent(i: Intent?) {
        if (i?.action != Intent.ACTION_VIEW) return
        val uri = i.data ?: return
        pendingImport = runCatching {
            contentResolver.openInputStream(uri)?.use { it.readBytes().toString(Charsets.UTF_8) }
        }.getOrNull()
    }

    private fun deliverImport(text: String) {
        js("window.__importText && window.__importText(" + JSONObject.quote(text) + ")")
    }

    private fun js(code: String) {
        web.post { web.evaluateJavascript(code, null) }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_OPEN -> {
                val uri = if (resultCode == RESULT_OK) data?.data else null
                fileCallback?.onReceiveValue(if (uri != null) arrayOf(uri) else null)
                fileCallback = null
            }
            REQ_SAVE -> {
                val uri = if (resultCode == RESULT_OK) data?.data else null
                val content = pendingSave
                pendingSave = null
                var ok = false
                if (uri != null && content != null) {
                    ok = runCatching {
                        contentResolver.openOutputStream(uri, "wt")?.use { it.write(content.toByteArray(Charsets.UTF_8)) }
                        true
                    }.getOrDefault(false)
                }
                js("window.__fileSaved && window.__fileSaved($ok)")
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (web.canGoBack()) web.goBack() else super.onBackPressed()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        web.saveState(outState)
    }

    override fun onDestroy() {
        tts?.stop(); tts?.shutdown()
        web.destroy()
        super.onDestroy()
    }

    /** الواجهة التي يستدعيها app.js عبر window.AndroidBridge */
    inner class Bridge {
        @JavascriptInterface
        fun ttsVoices(): String {
            val arr = JSONArray()
            if (!ttsReady) return arr.toString()
            runCatching {
                tts?.voices?.sortedBy { it.name }?.forEach { v ->
                    arr.put(JSONObject().put("name", v.name).put("lang", v.locale.toLanguageTag()))
                }
            }
            return arr.toString()
        }

        @JavascriptInterface
        fun ttsSpeak(text: String, rate: Double, voiceName: String) {
            val t = tts ?: return
            if (!ttsReady) {
                runOnUiThread { Toast.makeText(this@MainActivity, "محرك القراءة الصوتية غير جاهز", Toast.LENGTH_SHORT).show() }
                js("window.__ttsDone && window.__ttsDone()")
                return
            }
            runCatching {
                val v = t.voices?.firstOrNull { it.name == voiceName }
                if (v != null) t.voice = v else t.language = Locale("ar", "SA")
            }
            t.setSpeechRate(rate.toFloat())
            t.speak(text, TextToSpeech.QUEUE_FLUSH, null, "q" + System.currentTimeMillis())
        }

        @JavascriptInterface
        fun ttsStop() {
            tts?.stop()
        }

        @JavascriptInterface
        fun saveFile(name: String, content: String) {
            pendingSave = content
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "application/json"
                putExtra(Intent.EXTRA_TITLE, name)
            }
            runOnUiThread {
                try {
                    startActivityForResult(intent, REQ_SAVE)
                } catch (e: Exception) {
                    pendingSave = null
                    js("window.__fileSaved && window.__fileSaved(false)")
                }
            }
        }

        @JavascriptInterface
        fun platform(): String = "android"
    }
}
