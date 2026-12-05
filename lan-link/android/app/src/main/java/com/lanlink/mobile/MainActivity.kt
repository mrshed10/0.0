package com.lanlink.mobile

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.runtime.getValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lanlink.mobile.ui.ConnectScreen
import com.lanlink.mobile.ui.HomeScreen
import com.lanlink.mobile.ui.LanLinkTheme

class MainActivity : ComponentActivity() {
    private val vm: LinkViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        if (savedInstanceState == null) handleShare(intent)
        setContent {
            LanLinkTheme {
                val saved by vm.saved.collectAsStateWithLifecycle()
                if (saved == null) ConnectScreen(vm) else HomeScreen(vm, saved!!)
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleShare(intent)
    }

    /** "مشاركة" ملف أو نص من أي تطبيق: يُضاف لطابور الإرسال ويُرسل فور الاتصال. */
    private fun handleShare(intent: Intent?) {
        if (intent?.action != Intent.ACTION_SEND || vm.saved.value == null) return
        val uri: Uri? = if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
        when {
            uri != null -> vm.sendFiles(listOf(uri))
            !intent.getStringExtra(Intent.EXTRA_TEXT).isNullOrBlank() -> vm.sendText(intent.getStringExtra(Intent.EXTRA_TEXT)!!)
        }
    }
}
