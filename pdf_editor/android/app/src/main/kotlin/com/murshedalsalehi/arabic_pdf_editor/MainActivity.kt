package com.murshedalsalehi.arabic_pdf_editor

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var incoming: IncomingFileHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "arabic_pdf/text_engine").setMethodCallHandler(ArabicTextEngine())
        MethodChannel(messenger, "arabic_pdf/ocr").setMethodCallHandler(OcrEngine())
        MethodChannel(messenger, "arabic_pdf/image").setMethodCallHandler(ImageCodec())
        val intentChannel = MethodChannel(messenger, "arabic_pdf/intent")
        incoming = IncomingFileHandler(applicationContext, intentChannel).also {
            intentChannel.setMethodCallHandler(it)
            it.handleIntent(intent, notify = false)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        incoming?.handleIntent(intent, notify = true)
    }
}
