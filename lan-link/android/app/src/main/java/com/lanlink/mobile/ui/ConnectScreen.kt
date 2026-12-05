package com.lanlink.mobile.ui

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bluetooth
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.NetworkCheck
import androidx.compose.material.icons.filled.QrCodeScanner
import androidx.compose.material.icons.filled.Radar
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Usb
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.journeyapps.barcodescanner.ScanContract
import com.journeyapps.barcodescanner.ScanOptions
import com.lanlink.mobile.LinkEngine
import com.lanlink.mobile.net.BluetoothLink
import com.lanlink.mobile.net.NetUtils

/** شاشة الربط: رمز QR (الأسرع)، أو Wi-Fi (بحث/فحص/يدوي)، أو كابل USB، أو البلوتوث. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ConnectScreen(engine: LinkEngine) {
    var tab by rememberSaveable { mutableIntStateOf(0) }
    val error by engine.pairingError.collectAsStateWithLifecycle()
    val busy by engine.pairingBusy.collectAsStateWithLifecycle()
    val diag by engine.diag.collectAsStateWithLifecycle()

    Scaffold(topBar = { TopAppBar(title = { Text("ربط الهاتف بالكمبيوتر") }) }) { pad ->
        Column(Modifier.padding(pad).fillMaxSize()) {
            TabRow(selectedTabIndex = tab) {
                listOf(
                    "QR" to Icons.Default.QrCodeScanner, "Wi-Fi" to Icons.Default.Wifi,
                    "USB" to Icons.Default.Usb, "بلوتوث" to Icons.Default.Bluetooth,
                ).forEachIndexed { i, (label, icon) ->
                    Tab(selected = tab == i, onClick = { tab = i }, text = { Text(label) }, icon = { Icon(icon, null) })
                }
            }
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                when (tab) {
                    0 -> QrTab(engine)
                    1 -> WifiTab(engine)
                    2 -> UsbTab(engine)
                    else -> BluetoothTab(engine)
                }
                busy?.let {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
                        Spacer(Modifier.width(10.dp))
                        Text(it)
                    }
                }
                error?.let {
                    Card(colors = CardDefaults.cardColors(containerColor = StatusColors.bad.copy(alpha = 0.12f))) {
                        Column(Modifier.padding(12.dp)) {
                            Text(it, color = StatusColors.bad)
                            if (tab != 1) TextButton(onClick = { tab = 1 }) { Text("جرّب الإدخال اليدوي أو التشخيص في تبويب Wi-Fi") }
                        }
                    }
                }
            }
        }
    }
    DiagnosisDialog(diag, onDismiss = engine::dismissDiagnostics, onRetry = { engine.runDiagnostics() })
}

@Composable
private fun QrTab(engine: LinkEngine) {
    val scanner = rememberLauncherForActivityResult(ScanContract()) { result ->
        result.contents?.let { engine.pairFromLink(it) }
    }
    Card {
        Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Icon(Icons.Default.QrCodeScanner, null, Modifier.size(64.dp), tint = MaterialTheme.colorScheme.primary)
            Text("الربط بضغطة واحدة", fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleMedium)
            Text(
                "رمز QR في برنامج الكمبيوتر يحتوي العنوان الصحيح والمنفذ ورمز الاقتران وعناوين بديلة. " +
                    "لا حاجة لكتابة أي شيء.",
                style = MaterialTheme.typography.bodyMedium,
            )
            Button(
                onClick = {
                    scanner.launch(
                        ScanOptions().setDesiredBarcodeFormats(ScanOptions.QR_CODE)
                            .setPrompt("وجّه الكاميرا إلى رمز QR في لوحة LanLink على الكمبيوتر")
                            .setBeepEnabled(false).setOrientationLocked(false),
                    )
                },
                modifier = Modifier.fillMaxWidth().height(52.dp),
            ) {
                Icon(Icons.Default.QrCodeScanner, null)
                Spacer(Modifier.width(8.dp))
                Text("مسح رمز QR")
            }
            Text("يمكنك أيضاً مسحه بكاميرا الهاتف العادية: سيفتح LanLink ويتصل تلقائياً.", style = MaterialTheme.typography.bodySmall)
        }
    }
}

@Composable
private fun WifiTab(engine: LinkEngine) {
    val (lastHost, lastPort) = remember { engine.lastHost() }
    var host by rememberSaveable { mutableStateOf(lastHost) }
    var port by rememberSaveable { mutableStateOf(lastPort) }
    var code by rememberSaveable { mutableStateOf("") }
    val discovery by engine.discovery.collectAsStateWithLifecycle()
    val net by engine.network.collectAsStateWithLifecycle()
    val busy by engine.pairingBusy.collectAsStateWithLifecycle()

    NetworkCard(net.phoneIp, net.warningFor(host.takeIf { NetUtils.parseIpv4(it) != null }))
    Card {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("1. ابحث عن الكمبيوتر", fontWeight = FontWeight.Bold)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = { engine.discover(port, broadcast = true, scan = false) }, enabled = !discovery.running,
                    modifier = Modifier.weight(1f)) {
                    Icon(Icons.Default.Search, null); Spacer(Modifier.width(6.dp)); Text("بحث تلقائي")
                }
                OutlinedButton(onClick = { engine.discover(port, broadcast = true, scan = true) }, enabled = !discovery.running,
                    modifier = Modifier.weight(1f)) {
                    Icon(Icons.Default.Radar, null); Spacer(Modifier.width(6.dp)); Text("فحص الشبكة")
                }
            }
            NetUtils.scanRangeLabel(net.phoneIp)?.let {
                Text("فحص الشبكة المحلية يبحث في $it على المنفذ ${port.ifBlank { "8765" }}", style = MaterialTheme.typography.bodySmall)
            }
            if (discovery.running) {
                if (discovery.scanning) LinearProgressIndicator(progress = { discovery.progress }, modifier = Modifier.fillMaxWidth())
                else LinearProgressIndicator(Modifier.fillMaxWidth())
            }
            discovery.results.forEach { h ->
                Row(
                    Modifier.fillMaxWidth().clickable { host = h.ip; port = h.port.toString() }.padding(vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Default.Computer, null, tint = MaterialTheme.colorScheme.primary)
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(h.name.ifBlank { "LanLink" }, fontWeight = FontWeight.SemiBold)
                        Text("${h.ip}:${h.port}", style = MaterialTheme.typography.bodySmall)
                    }
                    Text(if (host == h.ip) "✓ مختار" else "اختيار", color = MaterialTheme.colorScheme.primary)
                }
                HorizontalDivider()
            }
            discovery.message?.let { Text(it, color = StatusColors.warn, style = MaterialTheme.typography.bodySmall) }

            Text("أو أدخل العنوان الظاهر في برنامج الكمبيوتر:", style = MaterialTheme.typography.bodySmall)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = host, onValueChange = { host = it.trim() }, label = { Text("عنوان IP") },
                    placeholder = { Text("192.168.1.20") }, singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri), modifier = Modifier.weight(2f),
                )
                OutlinedTextField(
                    value = port, onValueChange = { port = it.filter(Char::isDigit).take(5) }, label = { Text("المنفذ") },
                    singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.weight(1f),
                )
            }
        }
    }
    PairCard(code, { code = it }, busy != null, "اتصال") {
        engine.rememberHost(host, port)
        engine.pairManual(host, port, code)
    }
    OutlinedButton(
        onClick = { engine.runDiagnostics(host.takeIf { NetUtils.parseIpv4(it) != null }, port.toIntOrNull()) },
        modifier = Modifier.fillMaxWidth(),
    ) {
        Icon(Icons.Default.NetworkCheck, null); Spacer(Modifier.width(8.dp)); Text("تشخيص مشكلة الاتصال")
    }
}

@Composable
private fun UsbTab(engine: LinkEngine) {
    var port by rememberSaveable { mutableStateOf("8765") }
    var code by rememberSaveable { mutableStateOf("") }
    val busy by engine.pairingBusy.collectAsStateWithLifecycle()
    Card {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("الاتصال عبر كابل USB", fontWeight = FontWeight.Bold)
            Text("الأسرع والأكثر ثباتاً: لا يحتاج Wi-Fi ولا راوتر ولا جدار حماية.", style = MaterialTheme.typography.bodySmall)
            listOf(
                "فعّل \"خيارات المطوّر\" (اضغط رقم الإصدار 7 مرات في \"حول الهاتف\").",
                "فعّل \"تصحيح USB\" ثم وصّل الكابل ووافق على نافذة الهاتف.",
                "في برنامج الكمبيوتر فعّل \"وضع USB\" (ينفّذ adb reverse تلقائياً).",
                "أدخل رمز الاقتران واضغط \"اتصال عبر USB\".",
            ).forEachIndexed { i, s -> Text("${i + 1}. $s", style = MaterialTheme.typography.bodyMedium) }
            OutlinedTextField(
                value = port, onValueChange = { port = it.filter(Char::isDigit).take(5) }, label = { Text("المنفذ") },
                singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.fillMaxWidth(),
            )
        }
    }
    PairCard(code, { code = it }, busy != null, "اتصال عبر USB") { engine.pairUsb(port, code) }
}

@Composable
private fun BluetoothTab(engine: LinkEngine) {
    val context = LocalContext.current
    var code by rememberSaveable { mutableStateOf("") }
    var selected by rememberSaveable { mutableStateOf<String?>(null) }
    var refresh by remember { mutableIntStateOf(0) }
    val busy by engine.pairingBusy.collectAsStateWithLifecycle()
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { refresh++ }
    val hasPermission = remember(refresh) { BluetoothLink.hasPermission(context) }
    val devices = remember(refresh, hasPermission) { engine.bondedDevices() }

    Card {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("الاتصال عبر البلوتوث (احتياطي)", fontWeight = FontWeight.Bold)
            Text(
                "للنصوص والأوامر والملفات الصغيرة (حتى 20MB) عندما لا توجد شبكة مشتركة أو يعزل الراوتر الأجهزة. " +
                    "اقرن الهاتف بالكمبيوتر من إعدادات البلوتوث أولاً، وشغّل \"جسر البلوتوث\" في لوحة LanLink.",
                style = MaterialTheme.typography.bodySmall,
            )
            if (!hasPermission && Build.VERSION.SDK_INT >= 31) {
                Button(onClick = { permission.launch(Manifest.permission.BLUETOOTH_CONNECT) }) { Text("السماح بالوصول إلى البلوتوث") }
            } else if (devices.isEmpty()) {
                Text("لا توجد أجهزة مقترنة. اقرن الكمبيوتر من إعدادات بلوتوث الهاتف ثم عد هنا.", color = StatusColors.warn)
                TextButton(onClick = { refresh++ }) { Text("تحديث القائمة") }
            } else {
                devices.forEach { (name, address) ->
                    Row(Modifier.fillMaxWidth().clickable { selected = address }, verticalAlignment = Alignment.CenterVertically) {
                        RadioButton(selected = selected == address, onClick = { selected = address })
                        Column {
                            Text(name, fontWeight = FontWeight.SemiBold)
                            Text(address, style = MaterialTheme.typography.bodySmall)
                        }
                    }
                }
            }
        }
    }
    val chosen = devices.firstOrNull { it.second == selected }
    PairCard(code, { code = it }, busy != null || chosen == null, "اتصال عبر البلوتوث") {
        chosen?.let { engine.pairBluetooth(it.second, it.first, code) }
    }
}

@Composable
private fun PairCard(code: String, onCode: (String) -> Unit, disabled: Boolean, action: String, onPair: () -> Unit) {
    Card {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("رمز الاقتران", fontWeight = FontWeight.Bold)
            Text("الرمز المكوّن من 6 أرقام الظاهر في لوحة برنامج الكمبيوتر (مرة واحدة فقط).", style = MaterialTheme.typography.bodySmall)
            OutlinedTextField(
                value = code, onValueChange = { onCode(it.filter(Char::isDigit).take(6)) },
                label = { Text("رمز الاقتران") }, singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword), modifier = Modifier.fillMaxWidth(),
            )
            Button(onClick = onPair, enabled = !disabled && code.length == 6, modifier = Modifier.fillMaxWidth().height(48.dp)) {
                Text(action)
            }
        }
    }
}

@Composable
fun NetworkCard(phoneIp: String?, warning: String?) {
    if (warning != null) {
        Card(colors = CardDefaults.cardColors(containerColor = StatusColors.warn.copy(alpha = 0.15f))) {
            Text("⚠ $warning", color = StatusColors.warn, modifier = Modifier.padding(12.dp))
        }
    } else if (phoneIp != null) {
        Text("عنوان الهاتف على الشبكة: $phoneIp", style = MaterialTheme.typography.bodySmall)
    }
}
