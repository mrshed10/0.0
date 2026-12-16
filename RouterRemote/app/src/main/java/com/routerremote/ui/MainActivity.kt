package com.routerremote.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.OpenInBrowser
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.routerremote.BuildConfig
import com.routerremote.core.Settings
import com.routerremote.service.AuthHolder
import com.routerremote.service.RemoteService
import com.routerremote.service.ServiceState
import com.routerremote.service.StatusCollector
import com.routerremote.web.SelfSignedCert
import kotlinx.coroutines.delay
import java.io.File

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val settings = Settings(this)
        if (settings.serviceWanted) RemoteService.start(this)
        setContent {
            val dark = isSystemInDarkTheme()
            MaterialTheme(colorScheme = if (dark) darkColorScheme(primary = Color(0xFF7CC4FF)) else lightColorScheme(primary = Color(0xFF0B5CAD))) {
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                    Surface(Modifier.fillMaxSize()) { MainScreen(settings) }
                }
            }
        }
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @Composable
    private fun MainScreen(settings: Settings) {
        val snap by ServiceState.state.collectAsState()
        var tick by remember { mutableIntStateOf(0) }
        LaunchedEffect(Unit) { while (true) { delay(3000); tick++ } }
        val addresses = remember(tick, snap.servers) { StatusCollector.accessAddresses() }

        Scaffold(topBar = {
            TopAppBar(title = { Text("ريموت الراوتر", fontWeight = FontWeight.Bold) })
        }) { pad ->
            Column(
                Modifier.padding(pad).fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                StatusCard(snap.running, snap.rootOk, snap.daemonConnected, snap.daemonUid, snap.method, snap.video, snap.viewers, snap.fps, snap.kbps, snap.error)
                AddressesCard(settings, addresses, snap.servers)
                SecurityCard(settings)
                StreamCard(settings)
                ServerCard(settings)
                AppsCard(settings)
                LogCard()
                Text("الإصدار ${BuildConfig.VERSION_NAME} — لا يلمس قواعد iptables أو HOTSPOT_GUARD أو SocialGate إطلاقاً.",
                    style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(bottom = 24.dp))
            }
        }
    }

    @Composable
    private fun Section(title: String, content: @Composable () -> Unit) {
        Card(Modifier.fillMaxWidth(), colors = CardDefaults.cardColors()) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                content()
            }
        }
    }

    @Composable
    private fun StatusCard(
        running: Boolean, rootOk: Boolean?, daemon: Boolean, uid: Int, method: String, video: String,
        viewers: Int, fps: Int, kbps: Int, error: String?,
    ) = Section("الحالة") {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(if (running) "🟢 الخدمة تعمل" else "🔴 الخدمة متوقفة", Modifier.weight(1f))
            if (running) {
                Button(onClick = { RemoteService.stop(this@MainActivity) }) {
                    Icon(Icons.Default.Stop, null); Spacer(Modifier.width(6.dp)); Text("إيقاف")
                }
            } else {
                Button(onClick = { Settings(this@MainActivity).serviceWanted = true; RemoteService.start(this@MainActivity) }) {
                    Icon(Icons.Default.PlayArrow, null); Spacer(Modifier.width(6.dp)); Text("تشغيل")
                }
            }
        }
        Text("صلاحية الروت: " + when (rootOk) { true -> "✅ ممنوحة"; false -> "❌ غير ممنوحة (امنحها من Magisk)"; null -> "…" })
        val uidName = when (uid) { 0 -> "root"; 1000 -> "system"; 2000 -> "shell"; else -> "—" }
        Text("خدمة الالتقاط (app_process): " + if (daemon) "✅ متصلة ($uidName)" else "⏳ غير متصلة")
        if (method.isNotEmpty()) Text("طريقة الالتقاط: $method", style = MaterialTheme.typography.bodySmall)
        if (video.isNotEmpty()) Text("الفيديو: $video • $fps إطار/ث • $kbps كيلوبت/ث", style = MaterialTheme.typography.bodySmall)
        Text("المشاهدون الآن: $viewers")
        if (error != null) Text("آخر خطأ: $error", color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall)
        OutlinedButton(onClick = { RemoteService.start(this@MainActivity, RemoteService.ACTION_RESTART_DAEMON) }) {
            Icon(Icons.Default.Refresh, null); Spacer(Modifier.width(6.dp)); Text("إعادة تشغيل الالتقاط")
        }
    }

    @Composable
    private fun AddressesCard(settings: Settings, addresses: List<Pair<String, String>>, servers: List<String>) = Section("عناوين الدخول من المتصفح") {
        if (addresses.isEmpty()) Text("لا توجد شبكة محلية أو Tailscale حالياً.")
        for ((kind, ip) in addresses) {
            val label = when (kind) { "tailscale" -> "Tailscale"; "tether" -> "نقطة الاتصال"; "wifi" -> "Wi-Fi"; else -> kind }
            if (settings.httpsEnabled) UrlRow(label, "https://$ip:${settings.httpsPort}")
            if (settings.httpEnabled) UrlRow(label, "http://$ip:${settings.httpPort}")
        }
        Text("• HTTPS أفضل وأنعم (فك ترميز WebCodecs بالعتاد). اقبل تحذير الشهادة مرة واحدة.\n• HTTP يعمل أيضاً مع فك ترميز بديل (MSE / MJPEG).",
            style = MaterialTheme.typography.bodySmall)
        val fp = remember(servers) { SelfSignedCert.fingerprint(File(createDeviceProtectedStorageContext().filesDir, "tls")) }
        if (fp != null) Text("بصمة الشهادة SHA-256:\n$fp", style = MaterialTheme.typography.bodySmall, fontFamily = FontFamily.Monospace, fontSize = 10.sp)
    }

    @Composable
    private fun UrlRow(label: String, url: String) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(label, style = MaterialTheme.typography.labelSmall)
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                    SelectionContainer { Text(url, fontFamily = FontFamily.Monospace) }
                }
            }
            IconButton(onClick = {
                getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("url", url))
            }) { Icon(Icons.Default.ContentCopy, "نسخ") }
            IconButton(onClick = {
                runCatching { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
            }) { Icon(Icons.Default.OpenInBrowser, "فتح") }
        }
    }

    @Composable
    private fun SecurityCard(settings: Settings) = Section("الحماية") {
        var initial by remember { mutableStateOf(settings.initialPin) }
        var showDialog by remember { mutableStateOf(false) }
        var restrict by remember { mutableStateOf(settings.restrictLocal) }
        if (initial != null) {
            Text("رمز الدخول المؤقت:", style = MaterialTheme.typography.bodyMedium)
            Text(initial!!, style = MaterialTheme.typography.headlineMedium, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold)
            Text("غيّره إلى كلمة مرور خاصة بك.", style = MaterialTheme.typography.bodySmall)
        } else Text("🔒 كلمة المرور مُعيّنة.")
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FilledTonalButton(onClick = { showDialog = true }) { Icon(Icons.Default.Lock, null); Spacer(Modifier.width(6.dp)); Text("تغيير كلمة المرور") }
            OutlinedButton(onClick = { AuthHolder.auth?.logoutAll() ?: run { settings.sessions = emptySet() } }) { Text("تسجيل خروج الجميع") }
        }
        HorizontalDivider()
        SwitchRow("السماح فقط للشبكة المحلية و Tailscale (100.64.0.0/10)", restrict) {
            restrict = it; settings.restrictLocal = it
        }
        if (showDialog) PasswordDialog(onDismiss = { showDialog = false }) { pw ->
            settings.setPassword(pw)
            AuthHolder.auth?.logoutAll() ?: run { settings.sessions = emptySet() }
            initial = null; showDialog = false
        }
    }

    @Composable
    private fun PasswordDialog(onDismiss: () -> Unit, onSave: (String) -> Unit) {
        var a by remember { mutableStateOf("") }
        var b by remember { mutableStateOf("") }
        val valid = a.length >= 4 && a == b
        AlertDialog(
            onDismissRequest = onDismiss,
            title = { Text("كلمة مرور / رمز جديد") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(a, { a = it }, label = { Text("الجديدة (4 خانات على الأقل)") }, singleLine = true,
                        visualTransformation = PasswordVisualTransformation(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password))
                    OutlinedTextField(b, { b = it }, label = { Text("تأكيد") }, singleLine = true,
                        visualTransformation = PasswordVisualTransformation(), keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password))
                    Text("سيتم تسجيل خروج كل الأجهزة.", style = MaterialTheme.typography.bodySmall)
                }
            },
            confirmButton = { TextButton(onClick = { onSave(a) }, enabled = valid) { Text("حفظ") } },
            dismissButton = { TextButton(onClick = onDismiss) { Text("إلغاء") } },
        )
    }

    @Composable
    private fun SwitchRow(text: String, checked: Boolean, onChange: (Boolean) -> Unit) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(text, Modifier.weight(1f))
            Switch(checked, onChange)
        }
    }

    @Composable
    private fun StreamCard(settings: Settings) = Section("جودة البث الافتراضية") {
        var maxSize by remember { mutableIntStateOf(settings.maxSize) }
        var bitrate by remember { mutableStateOf(settings.bitrate / 1_000_000f) }
        var fps by remember { mutableIntStateOf(settings.fps) }
        var adaptive by remember { mutableStateOf(settings.adaptive) }
        var identity by remember { mutableStateOf(settings.daemonIdentity) }
        var secure by remember { mutableStateOf(settings.secureCapture) }
        fun apply() = RemoteService.start(this@MainActivity, RemoteService.ACTION_APPLY_QUALITY)

        Text("الدقة (أطول ضلع)")
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for ((v, l) in listOf(720 to "720", 1080 to "1080", 1280 to "1280", 1600 to "1600", 0 to "أصلية")) {
                FilterChip(selected = maxSize == v, onClick = { maxSize = v; settings.maxSize = v; apply() }, label = { Text(l) })
            }
        }
        Text("معدل البت: ${"%.1f".format(bitrate)} ميغابت/ث")
        Slider(bitrate, { bitrate = it }, valueRange = 1f..20f, onValueChangeFinished = {
            settings.bitrate = (bitrate * 1_000_000).toInt(); apply()
        })
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("الإطارات:")
            for (v in listOf(30, 60)) FilterChip(selected = fps == v, onClick = { fps = v; settings.fps = v; apply() }, label = { Text("$v") })
        }
        SwitchRow("جودة تكيّفية (تخفض معدل البت تلقائياً عند بطء الشبكة)", adaptive) { adaptive = it; settings.adaptive = it; apply() }
        HorizontalDivider()
        Text("هوية خدمة الالتقاط (تُشغَّل دائماً عبر su)")
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for ((v, l) in listOf("auto" to "تلقائي", "shell" to "shell", "system" to "system", "root" to "root")) {
                FilterChip(selected = identity == v, onClick = {
                    identity = v; settings.daemonIdentity = v
                    RemoteService.start(this@MainActivity, RemoteService.ACTION_RESTART_DAEMON)
                }, label = { Text(l) })
            }
        }
        SwitchRow("التقاط النوافذ المحمية FLAG_SECURE (يتطلب system أو root)", secure) {
            secure = it; settings.secureCapture = it
            RemoteService.start(this@MainActivity, RemoteService.ACTION_RESTART_DAEMON)
        }
    }

    @Composable
    private fun ServerCard(settings: Settings) = Section("الخادم والتشغيل التلقائي") {
        var http by remember { mutableStateOf(settings.httpEnabled) }
        var https by remember { mutableStateOf(settings.httpsEnabled) }
        var httpPort by remember { mutableStateOf(settings.httpPort.toString()) }
        var httpsPort by remember { mutableStateOf(settings.httpsPort.toString()) }
        var auto by remember { mutableStateOf(settings.autoStart) }
        var awake by remember { mutableStateOf(settings.keepAwake) }
        SwitchRow("HTTPS (موصى به)", https) { https = it; settings.httpsEnabled = it }
        OutlinedTextField(httpsPort, { httpsPort = it.filter(Char::isDigit).take(5) }, label = { Text("منفذ HTTPS") }, singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.fillMaxWidth())
        SwitchRow("HTTP", http) { http = it; settings.httpEnabled = it }
        OutlinedTextField(httpPort, { httpPort = it.filter(Char::isDigit).take(5) }, label = { Text("منفذ HTTP") }, singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.fillMaxWidth())
        Button(onClick = {
            httpPort.toIntOrNull()?.takeIf { it in 1024..65535 }?.let { settings.httpPort = it }
            httpsPort.toIntOrNull()?.takeIf { it in 1024..65535 }?.let { settings.httpsPort = it }
            settings.serviceWanted = true
            RemoteService.restart(this@MainActivity)
        }) { Text("حفظ وإعادة تشغيل الخادم") }
        HorizontalDivider()
        SwitchRow("التشغيل تلقائياً بعد إعادة تشغيل الجهاز (حتى قبل فك القفل)", auto) { auto = it; settings.autoStart = it }
        SwitchRow("إبقاء المعالج مستيقظاً دائماً (Wake lock)", awake) { awake = it; settings.keepAwake = it }
    }

    @Composable
    private fun AppsCard(settings: Settings) = Section("أزرار التطبيقات السريعة") {
        var guard by remember { mutableStateOf(settings.guardPackage) }
        var sg by remember { mutableStateOf(settings.socialGatePackage) }
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(guard, { guard = it; settings.guardPackage = it }, label = { Text("حزمة حارس الشبكة") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(sg, { sg = it; settings.socialGatePackage = it }, label = { Text("حزمة SocialGate") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            }
        }
    }

    @Composable
    private fun LogCard() = Section("السجل") {
        val v by ServiceState.logVersion.collectAsState()
        var expanded by remember { mutableStateOf(false) }
        val text = remember(v, expanded) { ServiceState.logText().lines().takeLast(if (expanded) 300 else 12).joinToString("\n") }
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            SelectionContainer {
                Text(text.ifEmpty { "—" }, fontFamily = FontFamily.Monospace, fontSize = 10.sp, lineHeight = 13.sp,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 40.dp))
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = { expanded = !expanded }) { Text(if (expanded) "أقل" else "المزيد") }
            TextButton(onClick = {
                getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("log", ServiceState.logText()))
            }) { Text("نسخ السجل") }
        }
        Spacer(Modifier.height(4.dp).size(1.dp))
    }
}
