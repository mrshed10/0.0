package com.lanlink.mobile.ui

import android.Manifest
import android.os.Build
import androidx.compose.foundation.clickable
import androidx.compose.material3.RadioButton
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.platform.LocalContext
import com.lanlink.mobile.net.BluetoothLink
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.NotificationsActive
import androidx.compose.material.icons.filled.UploadFile
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.lanlink.mobile.ChatItem
import com.lanlink.mobile.ItemStatus
import com.lanlink.mobile.LinkState
import com.lanlink.mobile.LinkEngine
import com.lanlink.mobile.OutKind
import com.lanlink.mobile.net.Saved
import com.lanlink.mobile.net.ConnMode
import com.lanlink.mobile.net.Route
import com.lanlink.mobile.net.LinkError
import com.lanlink.mobile.net.NetUtils
import kotlinx.coroutines.delay
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(engine: LinkEngine, saved: Saved) {
    val state by engine.state.collectAsStateWithLifecycle()
    val net by engine.network.collectAsStateWithLifecycle()
    val items by engine.items.collectAsStateWithLifecycle()
    val diag by engine.diag.collectAsStateWithLifecycle()
    val notice by engine.notice.collectAsStateWithLifecycle()
    val keepAlive by engine.keepAlive.collectAsStateWithLifecycle()
    var tab by rememberSaveable { mutableStateOf(0) }
    var menu by remember { mutableStateOf(false) }
    var confirmUnpair by remember { mutableStateOf(false) }
    var modeDialog by remember { mutableStateOf(false) }

    LaunchedEffect(notice) { if (notice != null) { delay(8000); engine.clearNotice() } }
    val route = (state as? LinkState.Connected)?.route
    val lanHost = (route as? Route.Lan)?.host ?: saved.hosts.firstOrNull()

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(saved.serverName, fontWeight = FontWeight.Bold)
                        Text(
                            when (route) {
                                is Route.Lan -> "${route.host}:${route.port}"
                                is Route.Usb -> "USB · 127.0.0.1:${route.port}"
                                is Route.Bluetooth -> "بلوتوث · ${route.name}"
                                null -> saved.mode.label
                            },
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                },
                actions = {
                    IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, "المزيد") }
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        DropdownMenuItem(text = { Text("طريقة الاتصال…") }, onClick = { modeDialog = true; menu = false })
                        DropdownMenuItem(text = { Text("تشخيص الاتصال") }, onClick = { engine.runDiagnostics(); menu = false })
                        DropdownMenuItem(
                            text = { Text((if (keepAlive) "✓ " else "") + "البقاء متصلاً في الخلفية") },
                            onClick = { engine.setKeepAlive(!keepAlive); menu = false },
                        )
                        DropdownMenuItem(text = { Text("مسح المحادثة") }, onClick = { engine.clearChat(); menu = false })
                        DropdownMenuItem(text = { Text("فصل وإلغاء الاقتران") }, onClick = { confirmUnpair = true; menu = false })
                    }
                },
            )
        },
    ) { pad ->
        Column(Modifier.padding(pad).fillMaxSize().imePadding()) {
            StatusBar(state, onRetry = engine::retryNow, onRepair = engine::unpair, onDiagnose = { engine.runDiagnostics() })
            notice?.let {
                Text(
                    "ℹ $it", color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.bodySmall,
                    modifier = Modifier.fillMaxWidth().background(MaterialTheme.colorScheme.primaryContainer).padding(10.dp),
                )
            }
            if (saved.mode == ConnMode.AUTO && route !is Route.Usb && route !is Route.Bluetooth) {
                net.warningFor(lanHost)?.let {
                    Text(
                        "⚠ $it", color = StatusColors.warn, style = MaterialTheme.typography.bodySmall,
                        modifier = Modifier.fillMaxWidth().background(StatusColors.warn.copy(alpha = 0.12f)).padding(10.dp),
                    )
                }
            }
            TabRow(selectedTabIndex = tab) {
                listOf("الرسائل", "الملفات", "الأوامر").forEachIndexed { i, t ->
                    Tab(selected = tab == i, onClick = { tab = i }, text = { Text(t) })
                }
            }
            when (tab) {
                0 -> MessagesTab(items, engine)
                1 -> FilesTab(items.filter { it.kind is OutKind.FileUpload }, engine)
                else -> CommandsTab(engine)
            }
        }
    }

    if (confirmUnpair) {
        AlertDialog(
            onDismissRequest = { confirmUnpair = false },
            title = { Text("فصل الهاتف؟") },
            text = { Text("سيُحذف الاقتران من هذا الهاتف، وستحتاج رمز QR أو رمز الاقتران للاتصال مجدداً.") },
            confirmButton = { TextButton(onClick = { confirmUnpair = false; engine.unpair() }) { Text("فصل") } },
            dismissButton = { TextButton(onClick = { confirmUnpair = false }) { Text("إلغاء") } },
        )
    }
    if (modeDialog) ModeDialog(engine, saved) { modeDialog = false }
    DiagnosisDialog(diag, onDismiss = engine::dismissDiagnostics, onRetry = { engine.runDiagnostics() })
}

/** اختيار طريقة الاتصال بعد الاقتران: تلقائي (Wi-Fi ← USB ← بلوتوث)، أو USB فقط، أو البلوتوث فقط. */
@Composable
private fun ModeDialog(engine: LinkEngine, saved: Saved, onDismiss: () -> Unit) {
    val context = LocalContext.current
    var mode by remember { mutableStateOf(saved.mode) }
    var bt by remember { mutableStateOf(saved.btAddress) }
    var refresh by remember { mutableIntStateOf(0) }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { refresh++ }
    val devices = remember(refresh) { engine.bondedDevices() }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("طريقة الاتصال") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                ConnMode.entries.forEach { m ->
                    Row(Modifier.fillMaxWidth().clickable { mode = m }, verticalAlignment = Alignment.CenterVertically) {
                        RadioButton(selected = mode == m, onClick = { mode = m })
                        Text(m.label)
                    }
                }
                Text(
                    "البلوتوث يُستخدم احتياطياً في الوضع التلقائي إذا اخترت جهازاً:",
                    style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(top = 8.dp),
                )
                if (!BluetoothLink.hasPermission(context) && Build.VERSION.SDK_INT >= 31) {
                    TextButton(onClick = { permission.launch(Manifest.permission.BLUETOOTH_CONNECT) }) { Text("السماح بالبلوتوث") }
                }
                devices.forEach { (name, address) ->
                    Row(Modifier.fillMaxWidth().clickable { bt = address }, verticalAlignment = Alignment.CenterVertically) {
                        RadioButton(selected = bt == address, onClick = { bt = address })
                        Text(name)
                    }
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = mode != ConnMode.BLUETOOTH || bt != null,
                onClick = {
                    engine.setMode(mode, bt, devices.firstOrNull { it.second == bt }?.first)
                    onDismiss()
                },
            ) { Text("حفظ") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("إلغاء") } },
    )
}

/** شريط حالة الاتصال: لون + طريق الاتصال + زمن الاستجابة + عدّاد إعادة المحاولة. */
@Composable
fun StatusBar(state: LinkState, onRetry: () -> Unit, onRepair: () -> Unit, onDiagnose: () -> Unit) {
    val (color, title, detail) = when (state) {
        is LinkState.Connected -> Triple(
            StatusColors.ok, "متصل عبر ${state.route.label}",
            "زمن الاستجابة ${state.latencyMs} ms — ${NetUtils.latencyLabel(state.latencyMs)}",
        )
        is LinkState.Connecting -> Triple(StatusColors.warn, "جارٍ الاتصال…", state.trying?.let { "يجرب: $it" })
        is LinkState.Retrying -> {
            var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
            LaunchedEffect(state) { while (true) { now = System.currentTimeMillis(); delay(250) } }
            val secs = ((state.nextRetryAt - now + 999) / 1000).coerceAtLeast(0)
            Triple(
                StatusColors.warn, state.error.title,
                "${state.error.hint}\nالمحاولة ${state.attempt} (كل الطرق المتاحة) · " +
                    if (secs > 0) "التالية خلال $secs ث" else "جارٍ المحاولة…",
            )
        }
        is LinkState.NeedsAction -> Triple(StatusColors.bad, state.error.title, state.error.hint)
        LinkState.NotPaired -> Triple(StatusColors.bad, "غير مقترن", null)
    }
    val pulse = rememberInfiniteTransition(label = "pulse")
    val alpha by pulse.animateFloat(1f, 0.25f, infiniteRepeatable(tween(700), RepeatMode.Reverse), label = "a")

    Row(
        Modifier.fillMaxWidth().background(color.copy(alpha = 0.12f)).padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(12.dp).alpha(if (state is LinkState.Connected) 1f else alpha)
                .background(color, CircleShape),
        )
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(title, color = color, fontWeight = FontWeight.Bold)
            detail?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
        }
        when {
            state is LinkState.Retrying -> Column {
                TextButton(onClick = onRetry) { Text("حاول الآن") }
                TextButton(onClick = onDiagnose) { Text("تشخيص") }
            }
            state is LinkState.NeedsAction && state.error is LinkError.Unauthorized ->
                TextButton(onClick = onRepair) { Text("إعادة الاقتران") }
            state is LinkState.NeedsAction -> TextButton(onClick = onRetry) { Text("حاول مجدداً") }
        }
    }
}

@Composable
private fun MessagesTab(chat: List<ChatItem>, engine: LinkEngine) {
    var text by rememberSaveable { mutableStateOf("") }
    val list = rememberLazyListState()
    LaunchedEffect(chat.size) { if (chat.isNotEmpty()) list.animateScrollToItem(chat.size - 1) }
    Column(Modifier.fillMaxSize()) {
        if (chat.isEmpty()) {
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                Text(
                    "أرسل نصاً إلى الكمبيوتر، والرسائل التي يرسلها الكمبيوتر تظهر هنا.",
                    style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(32.dp),
                )
            }
        } else {
            LazyColumn(Modifier.weight(1f), state = list, contentPadding = PaddingValues(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(chat, key = { it.id }) { Bubble(it, engine) }
            }
        }
        Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                value = text, onValueChange = { text = it }, placeholder = { Text("اكتب رسالة للكمبيوتر…") },
                modifier = Modifier.weight(1f), maxLines = 4,
            )
            IconButton(onClick = { engine.sendText(text); text = "" }, enabled = text.isNotBlank()) {
                Icon(Icons.AutoMirrored.Filled.Send, "إرسال", tint = MaterialTheme.colorScheme.primary)
            }
        }
    }
}

private val timeFmt = SimpleDateFormat("HH:mm", Locale.US)

@Composable
private fun Bubble(item: ChatItem, engine: LinkEngine) {
    val mine = !item.fromPc
    Row(Modifier.fillMaxWidth(), horizontalArrangement = if (mine) Arrangement.Start else Arrangement.End) {
        Card(
            shape = RoundedCornerShape(14.dp),
            colors = CardDefaults.cardColors(
                containerColor = if (mine) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surface,
            ),
            modifier = Modifier.widthIn(max = 320.dp),
        ) {
            Column(Modifier.padding(10.dp)) {
                if (!mine) Text("💻 الكمبيوتر", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                Text(item.text)
                item.progress?.let { LinearProgressIndicator(progress = { it }, modifier = Modifier.fillMaxWidth().padding(top = 6.dp)) }
                item.note?.let {
                    Text(it, style = MaterialTheme.typography.bodySmall,
                        color = if (item.status == ItemStatus.FAILED) StatusColors.bad else MaterialTheme.colorScheme.onSurfaceVariant)
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(timeFmt.format(Date(item.time)), style = MaterialTheme.typography.labelSmall)
                    if (mine) {
                        Spacer(Modifier.width(6.dp))
                        StatusLabel(item.status)
                        if (item.status == ItemStatus.FAILED) {
                            TextButton(onClick = { engine.retryItem(item.id) }) { Text("إعادة") }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun StatusLabel(status: ItemStatus) {
    val (txt, color) = when (status) {
        ItemStatus.PENDING -> "⏳ في الانتظار" to StatusColors.warn
        ItemStatus.SENDING -> "↗ يُرسل" to MaterialTheme.colorScheme.primary
        ItemStatus.SENT -> "✓ وصل" to StatusColors.ok
        ItemStatus.FAILED -> "✗ فشل" to StatusColors.bad
    }
    Text(txt, style = MaterialTheme.typography.labelSmall, color = color)
}

@Composable
private fun FilesTab(files: List<ChatItem>, engine: LinkEngine) {
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) engine.sendFiles(uris)
    }
    Column(Modifier.fillMaxSize().padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = { picker.launch(arrayOf("*/*")) }, modifier = Modifier.fillMaxWidth()) {
            Icon(Icons.Default.UploadFile, null)
            Spacer(Modifier.width(8.dp))
            Text("اختيار ملفات وإرسالها للكمبيوتر")
        }
        Text(
            "تُحفظ الملفات في مجلد LanLink/received على الكمبيوتر، ويُتحقق من سلامتها (SHA-256). " +
                "إذا انقطعت الشبكة يُعاد الإرسال تلقائياً. يمكنك أيضاً استخدام \"مشاركة\" من أي تطبيق.",
            style = MaterialTheme.typography.bodySmall,
        )
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(files.reversed(), key = { it.id }) { Bubble(it, engine) }
        }
    }
}

@Composable
private fun CommandsTab(engine: LinkEngine) {
    var dialog by remember { mutableStateOf<String?>(null) }
    var input by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("أوامر آمنة يُنفّذها الكمبيوتر (قائمة محددة مسبقاً):", style = MaterialTheme.typography.bodySmall)
        CommandButton(Icons.Default.NotificationsActive, "إظهار تنبيه على الكمبيوتر") { input = ""; dialog = "notify" }
        CommandButton(Icons.Default.Link, "فتح رابط في متصفح الكمبيوتر") { input = "https://"; dialog = "open_url" }
        CommandButton(Icons.Default.Folder, "فتح مجلد الملفات المستلمة") { engine.sendCommand("open_received_folder", "فتح مجلد الملفات المستلمة") }
        CommandButton(Icons.Default.Info, "معلومات الكمبيوتر") { engine.sendCommand("system_info", "معلومات الكمبيوتر") }
        Text("نتيجة كل أمر تظهر في تبويب الرسائل.", style = MaterialTheme.typography.bodySmall)
    }
    dialog?.let { cmd ->
        AlertDialog(
            onDismissRequest = { dialog = null },
            title = { Text(if (cmd == "notify") "نص التنبيه" else "الرابط") },
            text = { OutlinedTextField(value = input, onValueChange = { input = it }, singleLine = cmd == "open_url") },
            confirmButton = {
                TextButton(enabled = input.isNotBlank(), onClick = {
                    if (cmd == "notify") engine.sendCommand("notify", "تنبيه: $input", mapOf("text" to input))
                    else engine.sendCommand("open_url", "فتح $input", mapOf("url" to input.trim()))
                    dialog = null
                }) { Text("إرسال") }
            },
            dismissButton = { TextButton(onClick = { dialog = null }) { Text("إلغاء") } },
        )
    }
}

@Composable
private fun CommandButton(icon: ImageVector, label: String, onClick: () -> Unit) {
    FilledTonalButton(onClick = onClick, modifier = Modifier.fillMaxWidth()) {
        Icon(icon, null)
        Spacer(Modifier.width(10.dp))
        Text(label, modifier = Modifier.weight(1f))
    }
}

