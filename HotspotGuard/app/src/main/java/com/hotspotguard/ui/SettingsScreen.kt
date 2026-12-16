package com.hotspotguard.ui

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Button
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
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.hotspotguard.core.TetherDetector
import com.hotspotguard.data.GuardSettings
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(vm: MainViewModel, snackbar: SnackbarHostState, onBack: () -> Unit) {
    val s by vm.settings.collectAsState()
    val st by vm.status.collectAsState()
    var iface by remember(s.iface) { mutableStateOf(s.iface) }
    var retention by remember(s.logRetentionDays) { mutableStateOf(s.logRetentionDays.toString()) }
    var diag by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("الإعدادات") },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "رجوع") } },
            )
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { pad ->
        Column(
            Modifier.fillMaxSize().padding(pad).verticalScroll(rememberScrollState()).padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Card {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("واجهات المشاركة", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Toggle(
                        "اكتشاف تلقائي لواجهة المشاركة",
                        "يحمي أي مشاركة إنترنت نشطة: نقطة اتصال Wi-Fi (wlan0/ap0) أو الإيثرنت عبر محول USB-C ‏(eth0/enx…) " +
                            "أو USB ‏(rndis0/usb0)، مع استثناء بيانات الجوال (rmnet) والواجهات الوهمية.",
                        s.autoIface,
                    ) { vm.setSetting(GuardSettings.K_AUTO_IFACE, it) }
                    Text(
                        "النشطة الآن: " + st.activeIfaces.joinToString("، ") { "${TetherDetector.shortLabel(it)} $it" }.ifEmpty { "لا شيء" },
                        style = MaterialTheme.typography.bodySmall,
                    )
                    if (!s.autoIface) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            OutlinedTextField(
                                value = iface, onValueChange = { iface = it.take(80) },
                                label = { Text("الواجهات (مفصولة بفاصلة)") }, singleLine = true, modifier = Modifier.weight(1f),
                            )
                            OutlinedButton(
                                onClick = { vm.setSetting(GuardSettings.K_IFACE, iface) },
                                enabled = iface != s.iface, modifier = Modifier.padding(start = 8.dp),
                            ) { Text("حفظ") }
                        }
                        Text("مثال: wlan0, eth0. تُطبّق القواعد على هذه الواجهات فقط.", style = MaterialTheme.typography.bodySmall)
                    }
                    HorizontalDivider()
                    Toggle(
                        "تعطيل تسريع الربط (Tethering offload)",
                        "يضمن مرور كل الحزم عبر iptables حتى لا يتجاوز جهاز محظور الحظر عبر التسريع العتادي/BPF. " +
                            "تُستعاد القيم الأصلية عند إيقاف الحماية. أعد تشغيل المشاركة بعد التغيير.",
                        s.disableOffload,
                    ) { vm.setSetting(GuardSettings.K_OFFLOAD, it) }
                }
            }
            Card {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("التنبيهات والمراقبة", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Toggle("إشعار عند اتصال جهاز جديد", null, s.notifyNewDevices) { vm.setSetting(GuardSettings.K_NOTIFY, it) }
                    HorizontalDivider()
                    Toggle(
                        "مراقبة النطاقات (DNS + HTTPS SNI)",
                        "قراءة فقط عبر مقبس AF_PACKET مع مرشح BPF على كل واجهة مشاركة نشطة؛ لا يغيّر أي حزمة ولا يؤثر على SocialGate.",
                        s.domainMonitor,
                    ) { vm.setSetting(GuardSettings.K_DOMAINS, it) }
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        OutlinedTextField(
                            value = retention, onValueChange = { retention = it.filter(Char::isDigit).take(3) },
                            label = { Text("مدة حفظ السجل (أيام)") }, singleLine = true, modifier = Modifier.weight(1f),
                        )
                        OutlinedButton(
                            onClick = { retention.toIntOrNull()?.let { vm.setSetting(GuardSettings.K_RETENTION, it.coerceIn(1, 365)) } },
                            enabled = retention != s.logRetentionDays.toString() && (retention.toIntOrNull() ?: 0) > 0,
                            modifier = Modifier.padding(start = 8.dp),
                        ) { Text("حفظ") }
                    }
                    OutlinedButton(onClick = vm::clearAllLogs, modifier = Modifier.fillMaxWidth()) { Text("مسح سجلات كل الأجهزة") }
                }
            }
            Card {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("التشخيص", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Text(
                        "الروت: ${when (st.root) { true -> "متاح"; false -> "غير متاح"; null -> "لم يُفحص" }}  •  " +
                            "مطابقة MAC: ${when (st.macMatch) { true -> "مدعومة"; false -> "غير مدعومة (حظر بالـ IP)"; null -> "—" }}",
                        style = MaterialTheme.typography.bodySmall,
                    )
                    Text(
                        "التعايش مع SocialGate: يدير التطبيق سلسلتيه HOTSPOT_GUARD و HOTSPOT_GUARD_IN فقط، مع قفزات في أول FORWARD " +
                            "(-i/-o لكل واجهة مشاركة نشطة) وفي أول INPUT. لا يفرّغ FORWARD ولا يغيّر سياسته ولا يلمس برامج eBPF الأخرى. " +
                            "الأجهزة المسموحة تُعاد (RETURN) لتكمل طريقها الطبيعي.",
                        style = MaterialTheme.typography.bodySmall,
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Button(onClick = vm::reapply, enabled = s.protectionEnabled) {
                            Icon(Icons.Default.Refresh, null); Text(" إعادة تطبيق القواعد")
                        }
                        OutlinedButton(onClick = { scope.launch { diag = "…"; diag = vm.diagnostics() } }) { Text("عرض القواعد") }
                    }
                    diag?.let {
                        SelectionContainer {
                            Text(
                                it, fontFamily = FontFamily.Monospace, fontSize = 11.sp,
                                style = MaterialTheme.typography.bodySmall.copy(textDirection = TextDirection.Ltr),
                                modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Toggle(title: String, subtitle: String?, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge)
            subtitle?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
        Switch(checked = checked, onCheckedChange = onChange)
    }
}
