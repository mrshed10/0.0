package com.hotspotguard.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Block
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.DeleteForever
import androidx.compose.material.icons.filled.DeleteSweep
import androidx.compose.material.icons.filled.Save
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import com.hotspotguard.data.Access
import com.hotspotguard.data.DomainHit

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DeviceDetailScreen(vm: MainViewModel, mac: String, snackbar: SnackbarHostState, onBack: () -> Unit) {
    val device by vm.device(mac).collectAsState(initial = null)
    val settings by vm.settings.collectAsState()
    val now by vm.now.collectAsState(initial = System.currentTimeMillis())
    var query by rememberSaveable { mutableStateOf("") }
    val log by remember(mac, query) { vm.domainLog(mac, query) }.collectAsState(initial = emptyList())
    var name by rememberSaveable(mac) { mutableStateOf<String?>(null) }
    var showTimer by remember { mutableStateOf(false) }
    var confirmClear by remember { mutableStateOf(false) }
    var confirmForget by remember { mutableStateOf(false) }

    LaunchedEffect(device?.nickname) { if (name == null) device?.let { name = it.nickname } }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(device?.displayName ?: mac.uppercase(), maxLines = 1) },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "رجوع") } },
                actions = { IconButton(onClick = { confirmForget = true }) { Icon(Icons.Default.DeleteForever, "حذف الجهاز") } },
            )
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { pad ->
        val d = device
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(pad),
            contentPadding = PaddingValues(12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (d != null) {
                item {
                    Card {
                        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                OutlinedTextField(
                                    value = name ?: "",
                                    onValueChange = { name = it.take(40) },
                                    label = { Text("اسم مخصص (مثال: جوال فلان)") },
                                    singleLine = true,
                                    modifier = Modifier.weight(1f),
                                )
                                IconButton(onClick = { vm.rename(mac, name ?: "") }) { Icon(Icons.Default.Save, "حفظ") }
                            }
                            val (badge, color) = accessBadge(d, settings.whitelistMode, now)
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Dot(linkColor(d.linkState)); Spacer(Modifier.width(6.dp))
                                Text(linkLabel(d.linkState), Modifier.weight(1f))
                                Badge(badge, color)
                            }
                            Info("MAC", d.mac.uppercase())
                            Info("IPv4", d.lastIp.ifBlank { "—" })
                            if (d.ipv6.isNotBlank()) Info("IPv6", d.ipv6.replace(' ', '\n'))
                            if (d.hostname.isNotBlank()) Info("اسم المضيف", d.hostname)
                            if (d.vendorClass.isNotBlank()) Info("نوع العميل", d.vendorClass)
                            Info("أول ظهور", fmtTime(d.firstSeen))
                            Info("آخر ظهور", fmtTime(d.lastSeen))
                        }
                    }
                }
                item {
                    Card {
                        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text("الوصول إلى الإنترنت", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            TimerLine(d, now)
                            val blocked = d.isBlocked(settings.whitelistMode, now)
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Button(
                                    onClick = { vm.allow(mac) }, enabled = blocked || d.access != Access.ALLOWED || d.expiresAt != null,
                                    colors = ButtonDefaults.buttonColors(containerColor = Green),
                                ) { Icon(Icons.Default.CheckCircle, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("سماح دائم") }
                                Button(
                                    onClick = { vm.block(mac) }, enabled = d.access != Access.BLOCKED,
                                    colors = ButtonDefaults.buttonColors(containerColor = Red),
                                ) { Icon(Icons.Default.Block, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("حظر فوري") }
                            }
                            OutlinedButton(onClick = { showTimer = true }, modifier = Modifier.fillMaxWidth()) {
                                Icon(Icons.Default.Timer, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp))
                                Text("تحديد مدة وصول (ساعات / أيام / أسابيع / أشهر)")
                            }
                        }
                    }
                }
            }
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        "سجل النطاقات (${log.size}${if (log.size >= 2000) "+" else ""})",
                        style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold,
                        modifier = Modifier.weight(1f),
                    )
                    TextButton(onClick = { confirmClear = true }, enabled = log.isNotEmpty() || query.isNotEmpty()) {
                        Icon(Icons.Default.DeleteSweep, null, Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)); Text("مسح السجل")
                    }
                }
            }
            item {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it.take(80) },
                    leadingIcon = { Icon(Icons.Default.Search, null) },
                    trailingIcon = { if (query.isNotEmpty()) IconButton(onClick = { query = "" }) { Icon(Icons.Default.Clear, "مسح") } },
                    placeholder = { Text("بحث في النطاقات…") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            if (log.isEmpty()) {
                item {
                    Text(
                        if (query.isEmpty()) "لا توجد نطاقات مسجلة لهذا الجهاز بعد." else "لا نتائج.",
                        color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(16.dp),
                    )
                }
            }
            items(log, key = { it.id }) { DomainRow(it) }
        }
    }

    if (showTimer) {
        DurationDialog(
            title = "مدة الوصول",
            onDismiss = { showTimer = false },
            onPick = { a, u -> vm.setTimer(mac, a, u); showTimer = false },
        )
    }
    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("مسح سجل النطاقات؟") },
            text = { Text("سيتم حذف كل النطاقات المسجلة لهذا الجهاز.") },
            confirmButton = { TextButton(onClick = { vm.clearLog(mac); confirmClear = false }) { Text("مسح") } },
            dismissButton = { TextButton(onClick = { confirmClear = false }) { Text("إلغاء") } },
        )
    }
    if (confirmForget) {
        AlertDialog(
            onDismissRequest = { confirmForget = false },
            title = { Text("حذف الجهاز من القائمة؟") },
            text = { Text("سيُحذف الاسم المخصص والمؤقت والسجل. إذا اتصل مجدداً سيظهر كجهاز جديد (ويُحظر تلقائياً في وضع القائمة البيضاء).") },
            confirmButton = { TextButton(onClick = { vm.forget(mac); confirmForget = false; onBack() }) { Text("حذف") } },
            dismissButton = { TextButton(onClick = { confirmForget = false }) { Text("إلغاء") } },
        )
    }
}

@Composable
private fun Info(label: String, value: String) {
    Row {
        Text(label, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.width(100.dp))
        Text(
            value, style = MaterialTheme.typography.bodyMedium.copy(textDirection = TextDirection.Ltr),
            fontFamily = FontFamily.Monospace, modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun DomainRow(h: DomainHit) {
    Column {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(vertical = 6.dp)) {
            Badge(if (h.source == "S") "HTTPS" else "DNS", if (h.source == "S") Green else Amber)
            Spacer(Modifier.width(8.dp))
            Text(
                h.domain, modifier = Modifier.weight(1f),
                style = MaterialTheme.typography.bodyMedium.copy(textDirection = TextDirection.Ltr),
                fontFamily = FontFamily.Monospace,
            )
            Text(fmtShort(h.timestamp), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        HorizontalDivider()
    }
}
