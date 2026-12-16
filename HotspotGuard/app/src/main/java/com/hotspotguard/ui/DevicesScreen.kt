package com.hotspotguard.ui

import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Block
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.SettingsEthernet
import androidx.compose.material.icons.filled.Shield
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material.icons.filled.Usb
import androidx.compose.material.icons.filled.Wifi
import androidx.compose.material.icons.filled.WifiOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.hotspotguard.core.EngineStatus
import com.hotspotguard.core.IfaceKind
import com.hotspotguard.core.TetherDetector
import com.hotspotguard.data.Access
import com.hotspotguard.data.Device
import com.hotspotguard.data.GuardSettings
import com.hotspotguard.data.LinkState

private enum class Filter(val label: String) { ALL("الكل"), ONLINE("متصل"), PENDING("بانتظار الموافقة"), BLOCKED("محظور") }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DevicesScreen(vm: MainViewModel, snackbar: SnackbarHostState, onOpen: (String) -> Unit, onSettings: () -> Unit) {
    val devices by vm.devices.collectAsState()
    val settings by vm.settings.collectAsState()
    val status by vm.status.collectAsState()
    val counts by vm.domainCounts.collectAsState()
    val now by vm.now.collectAsState(initial = System.currentTimeMillis())
    var filter by rememberSaveable { mutableStateOf(Filter.ALL) }
    var timerFor by remember { mutableStateOf<Device?>(null) }
    var askWhitelist by remember { mutableStateOf(false) }
    val scanning by vm.scanning.collectAsState()
    val pendingOnline = devices.count { it.access == Access.PENDING && it.linkState != LinkState.OFFLINE }

    val shown = devices.filter { d ->
        when (filter) {
            Filter.ALL -> true
            Filter.ONLINE -> d.linkState != LinkState.OFFLINE
            Filter.PENDING -> d.access == Access.PENDING
            Filter.BLOCKED -> d.isBlocked(settings.whitelistMode, now)
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("حارس الشبكة", fontWeight = FontWeight.Bold) },
                actions = {
                    if (scanning) CircularProgressIndicator(Modifier.size(22.dp).padding(2.dp), strokeWidth = 2.dp)
                    else IconButton(onClick = vm::rescan) { Icon(Icons.Default.Refresh, "إعادة فحص الأجهزة") }
                    IconButton(onClick = onSettings) { Icon(Icons.Default.Settings, "الإعدادات") }
                },
            )
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { pad ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(pad),
            contentPadding = PaddingValues(12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            item {
                ControlCard(
                    settings, status,
                    onProtection = vm::setProtection,
                    onWhitelist = { on -> if (on) askWhitelist = true else vm.setWhitelist(false) },
                )
            }
            if (settings.protectionEnabled && status.restartHotspotNeeded) {
                item {
                    Banner(
                        "أعد تشغيل مشاركة الإنترنت مرة واحدة",
                        "تم إيقاف تسريع الربط (Offload)، ولا يسري ذلك إلا بعد إطفاء المشاركة (نقطة الاتصال أو الإيثرنت) وتشغيلها. " +
                            "حتى ذلك الحين قد تتجاوز بعض الاتصالات القائمة الحظر.",
                        Amber,
                    )
                }
            }
            if (settings.protectionEnabled && settings.whitelistMode && pendingOnline > 0) {
                item {
                    Banner(
                        "$pendingOnline جهاز بانتظار موافقتك",
                        "هذه الأجهزة محظورة حتى توافق عليها. اضغط \"موافقة\" أو حدّد مدة.",
                        Amber,
                        action = "عرض" to { filter = Filter.PENDING },
                    )
                }
            }
            item {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    items(Filter.entries) { f ->
                        val n = when (f) {
                            Filter.ALL -> devices.size
                            Filter.ONLINE -> devices.count { it.linkState != LinkState.OFFLINE }
                            Filter.PENDING -> devices.count { it.access == Access.PENDING }
                            Filter.BLOCKED -> devices.count { it.isBlocked(settings.whitelistMode, now) }
                        }
                        FilterChip(selected = filter == f, onClick = { filter = f }, label = { Text("${f.label} ($n)") })
                    }
                }
            }
            if (shown.isEmpty()) {
                item {
                    Text(
                        if (devices.isEmpty()) "لا توجد أجهزة بعد. شغّل نقطة الاتصال أو مشاركة الإيثرنت وفعّل الحماية لبدء الرصد."
                        else "لا توجد أجهزة في هذا التصنيف.",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(24.dp),
                    )
                }
            }
            items(shown, key = { it.mac }) { d ->
                DeviceCard(
                    d, settings.whitelistMode, now, counts[d.mac] ?: 0,
                    onOpen = { onOpen(d.mac) },
                    onToggle = { if (d.isBlocked(settings.whitelistMode, now)) vm.allow(d.mac) else vm.block(d.mac) },
                    onTimer = { timerFor = d },
                    onReject = { vm.block(d.mac) },
                )
            }
        }
    }

    timerFor?.let { d ->
        DurationDialog(
            title = "مدة الوصول: ${d.displayName}",
            onDismiss = { timerFor = null },
            onPick = { amount, unit -> vm.setTimer(d.mac, amount, unit); timerFor = null },
        )
    }

    if (askWhitelist) {
        AlertDialog(
            onDismissRequest = { askWhitelist = false },
            title = { Text("تفعيل وضع القائمة البيضاء") },
            text = {
                Text(
                    "سيتم حظر أي جهاز غير معتمد تلقائياً، بما في ذلك الأجهزة الجديدة ذات عناوين MAC العشوائية، " +
                        "حتى توافق عليها يدوياً." +
                        if (pendingOnline > 0) "\n\nيوجد $pendingOnline جهاز متصل الآن غير معتمد؛ سينتقل إلى \"بانتظار الموافقة\" ويُحظر فوراً حتى توافق عليه." else ""
                )
            },
            confirmButton = {
                TextButton(onClick = { vm.setWhitelist(true, approveConnected = false); askWhitelist = false }) {
                    Text("تفعيل")
                }
            },
            dismissButton = {
                if (pendingOnline > 0) {
                    TextButton(onClick = { vm.setWhitelist(true, approveConnected = true); askWhitelist = false }) {
                        Text("تفعيل مع اعتماد المتصلين الآن")
                    }
                } else TextButton(onClick = { askWhitelist = false }) { Text("إلغاء") }
            },
        )
    }
}

internal fun ifaceIcon(active: List<String>): ImageVector = when {
    active.isEmpty() -> Icons.Default.WifiOff
    active.all { TetherDetector.kind(it) == IfaceKind.ETHERNET } -> Icons.Default.SettingsEthernet
    active.all { TetherDetector.kind(it) == IfaceKind.USB } -> Icons.Default.Usb
    else -> Icons.Default.Wifi
}

@Composable
internal fun ControlCard(
    s: GuardSettings,
    st: EngineStatus,
    onProtection: (Boolean) -> Unit,
    onWhitelist: (Boolean) -> Unit,
) {
    Card(colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.secondaryContainer)) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Default.Shield, null, tint = if (s.protectionEnabled && st.active) Green else Grey, modifier = Modifier.size(32.dp))
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text("تفعيل الحماية", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Text(
                        when {
                            !s.protectionEnabled -> "متوقفة — لا توجد قواعد مطبّقة"
                            st.root == false -> "بانتظار صلاحية الروت"
                            st.active && st.rulesApplied && st.activeIfaces.isNotEmpty() ->
                                "سلسلة HOTSPOT_GUARD مطبّقة على ${st.activeIfaces.joinToString("، ")}"
                            st.active && st.rulesApplied ->
                                if (s.autoIface) "بانتظار تشغيل مشاركة الإنترنت (Wi-Fi / إيثرنت / USB)" else "سلسلة HOTSPOT_GUARD جاهزة على ${s.manualIfaces.joinToString("، ")}"
                            st.active -> "تحذير: تعذّر تطبيق بعض القواعد"
                            else -> "جارٍ التشغيل…"
                        },
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
                Switch(checked = s.protectionEnabled, onCheckedChange = onProtection)
            }
            if (s.protectionEnabled) {
                HorizontalDivider()
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(ifaceIcon(st.activeIfaces), null, tint = if (st.ifaceUp) Green else Grey)
                    Text(
                        TetherDetector.statusText(st.activeIfaces) +
                            "  •  متصل: ${st.connected}  •  محظور: ${st.blocked}" +
                            if (s.domainMonitor) (if (st.snifferRunning) "  •  مراقبة النطاقات تعمل" else "") else "",
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
                st.error?.let { Text(it, color = Red, style = MaterialTheme.typography.bodySmall) }
            }
            HorizontalDivider()
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    "وضع القائمة البيضاء (حظر أي جهاز جديد تلقائياً)",
                    modifier = Modifier.weight(1f),
                    style = MaterialTheme.typography.bodyLarge,
                )
                Switch(checked = s.whitelistMode, onCheckedChange = onWhitelist)
            }
        }
    }
}

@Composable
internal fun DeviceCard(
    d: Device,
    whitelist: Boolean,
    now: Long,
    domainCount: Int,
    onOpen: () -> Unit,
    onToggle: () -> Unit,
    onTimer: () -> Unit,
    onReject: () -> Unit = {},
) {
    val blocked = d.isBlocked(whitelist, now)
    val awaiting = whitelist && d.access == Access.PENDING
    val (badge, badgeColor) = accessBadge(d, whitelist, now)
    Card(modifier = Modifier.fillMaxWidth().clickable(onClick = onOpen)) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Dot(linkColor(d.linkState))
                Spacer(Modifier.width(8.dp))
                Text(
                    d.displayName, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f),
                )
                Badge(badge, badgeColor)
            }
            Text(
                "${linkLabel(d.linkState)}" +
                    (if (d.iface.isNotEmpty()) "  •  ${TetherDetector.shortLabel(d.iface)} ${d.iface}" else "") +
                    "  •  ${d.lastIp.ifBlank { "—" }}  •  ${d.mac.uppercase()}",
                style = MaterialTheme.typography.bodySmall, fontFamily = FontFamily.Monospace,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            if (d.nickname.isNotBlank() && d.hostname.isNotBlank()) {
                Text("اسم الجهاز: ${d.hostname}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            TimerLine(d, now)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                FilledTonalButton(
                    onClick = onToggle,
                    colors = ButtonDefaults.filledTonalButtonColors(
                        containerColor = (if (blocked) Green else Red).copy(alpha = 0.18f),
                        contentColor = if (blocked) Green else Red,
                    ),
                ) {
                    Icon(if (blocked) Icons.Default.CheckCircle else Icons.Default.Block, null, Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(if (awaiting) "موافقة" else if (blocked) "سماح" else "حظر فوري")
                }
                if (awaiting) {
                    TextButton(onClick = onReject, colors = ButtonDefaults.textButtonColors(contentColor = Red)) { Text("رفض") }
                }
                OutlinedButton(onClick = onTimer) {
                    Icon(Icons.Default.Timer, null, Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("مدة")
                }
                Spacer(Modifier.weight(1f))
                if (domainCount > 0) {
                    Icon(Icons.Default.History, null, Modifier.size(16.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(" $domainCount", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}

@Composable
fun TimerLine(d: Device, now: Long) {
    val (text, color) = when {
        d.access == Access.ALLOWED && d.expiresAt != null && d.expiresAt > now ->
            "⏱ الوقت المتبقي: ${fmtRemaining(d.expiresAt - now)}" to Green
        d.expired || (d.access == Access.ALLOWED && d.expiresAt != null) ->
            "⏱ انتهت مدة الوصول${d.expiresAt?.let { " في " + fmtShort(it) } ?: ""}" to Red
        d.access == Access.ALLOWED -> "وصول دائم / غير محدود" to Color.Unspecified
        else -> return
    }
    Text(text, color = color, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium)
}

@Composable
private fun Banner(title: String, body: String, color: Color, action: Pair<String, () -> Unit>? = null) {
    Card(colors = CardDefaults.cardColors(containerColor = color.copy(alpha = 0.14f))) {
        Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, color = color, fontWeight = FontWeight.Bold, style = MaterialTheme.typography.titleSmall)
                Text(body, style = MaterialTheme.typography.bodySmall)
            }
            action?.let { (label, onClick) -> TextButton(onClick = onClick) { Text(label) } }
        }
    }
}
