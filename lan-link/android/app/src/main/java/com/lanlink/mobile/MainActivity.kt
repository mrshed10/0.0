package com.lanlink.mobile

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.runtime.getValue
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lanlink.mobile.ui.ConnectScreen
import com.lanlink.mobile.ui.HomeScreen
import com.lanlink.mobile.ui.LanLinkTheme

class MainActivity : ComponentActivity() {
    private val engine by lazy { LinkEngine.get(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) handleIntent(intent)
        // إشعار حالة الاتصال في الخلفية (أندرويد 13+ يتطلب إذناً)
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
        setContent {
            LanLinkTheme {
                val saved by engine.saved.collectAsStateWithLifecycle()
                val s = saved
                if (s == null) ConnectScreen(engine) else HomeScreen(engine, s)
            }
        }
    }

    override fun onStart() {
        super.onStart()
        engine.foreground = true
        engine.retryNow()   // عند العودة للتطبيق: تحقق من الاتصال فوراً
    }

    override fun onStop() {
        engine.foreground = false
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    /**
     * - رابط lanlink://pair?... (من مسح QR بكاميرا الهاتف العادية): اقتران فوري.
     * - "مشاركة" ملف أو نص من أي تطبيق: يُضاف لطابور الإرسال ويُرسل فور الاتصال.
     */
    private fun handleIntent(intent: Intent?) {
        if (intent == null) return
        if (intent.action == Intent.ACTION_VIEW && intent.data?.scheme == "lanlink") {
            engine.pairFromLink(intent.dataString ?: return)
            return
        }
        if (intent.action != Intent.ACTION_SEND || engine.saved.value == null) return
        val uri: Uri? = if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
        when {
            uri != null -> engine.sendFiles(listOf(uri))
            !intent.getStringExtra(Intent.EXTRA_TEXT).isNullOrBlank() -> engine.sendText(intent.getStringExtra(Intent.EXTRA_TEXT)!!)
        }
    }
}
