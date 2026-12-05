package com.lanlink.mobile.ui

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
import androidx.compose.material.icons.filled.Computer
import androidx.compose.material.icons.filled.Search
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
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lanlink.mobile.LinkViewModel

/** شاشة الربط: إدخال IP والمنفذ يدوياً أو البحث التلقائي، ثم رمز الاقتران. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ConnectScreen(vm: LinkViewModel) {
    val (lastHost, lastPort) = remember { vm.lastHost() }
    var host by rememberSaveable { mutableStateOf(lastHost) }
    var port by rememberSaveable { mutableStateOf(lastPort) }
    var code by rememberSaveable { mutableStateOf("") }
    val discovery by vm.discovery.collectAsStateWithLifecycle()
    val error by vm.pairingError.collectAsStateWithLifecycle()
    val busy by vm.pairingBusy.collectAsStateWithLifecycle()
    val net by vm.network.collectAsStateWithLifecycle()

    Scaffold(topBar = { TopAppBar(title = { Text("ربط الهاتف بالكمبيوتر") }) }) { pad ->
        Column(
            Modifier.padding(pad).fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            NetworkCard(net.phoneIp, net.warningFor(host.takeIf { it.count { c -> c == '.' } == 3 }))

            Card {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("1. ابحث عن الكمبيوتر", fontWeight = FontWeight.Bold)
                    Text(
                        "شغّل برنامج LanLink على الكمبيوتر، ثم ابحث تلقائياً أو أدخل العنوان الظاهر فيه.",
                        style = MaterialTheme.typography.bodySmall,
                    )
                    OutlinedButton(onClick = { vm.discover(port) }, enabled = !discovery.running, modifier = Modifier.fillMaxWidth()) {
                        Icon(Icons.Default.Search, null)
                        Spacer(Modifier.width(8.dp))
                        Text(if (discovery.running) "جارٍ فحص الشبكة…" else "بحث تلقائي في الشبكة")
                    }
                    if (discovery.running) LinearProgressIndicator(progress = { discovery.progress }, modifier = Modifier.fillMaxWidth())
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

                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(
                            value = host, onValueChange = { host = it.trim() }, label = { Text("عنوان IP") },
                            placeholder = { Text("192.168.1.20") }, singleLine = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                            modifier = Modifier.weight(2f),
                        )
                        OutlinedTextField(
                            value = port, onValueChange = { port = it.filter(Char::isDigit).take(5) }, label = { Text("المنفذ") },
                            singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }

            Card {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("2. رمز الاقتران", fontWeight = FontWeight.Bold)
                    Text("الرمز المكوّن من 6 أرقام الظاهر في لوحة برنامج الكمبيوتر (مرة واحدة فقط).", style = MaterialTheme.typography.bodySmall)
                    OutlinedTextField(
                        value = code, onValueChange = { code = it.filter(Char::isDigit).take(6) },
                        label = { Text("رمز الاقتران") }, singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.NumberPassword),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Button(
                        onClick = { vm.rememberHost(host, port); vm.pair(host, port, code) },
                        enabled = !busy && host.isNotBlank() && code.length == 6,
                        modifier = Modifier.fillMaxWidth().height(48.dp),
                    ) {
                        if (busy) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                        else Text("اتصال")
                    }
                    error?.let {
                        Card(colors = CardDefaults.cardColors(containerColor = StatusColors.bad.copy(alpha = 0.12f))) {
                            Text(it, color = StatusColors.bad, modifier = Modifier.padding(12.dp))
                        }
                    }
                }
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
