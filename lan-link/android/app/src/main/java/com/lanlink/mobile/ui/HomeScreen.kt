package com.lanlink.mobile.ui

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
import com.lanlink.mobile.LinkViewModel
import com.lanlink.mobile.OutKind
import com.lanlink.mobile.Saved
import com.lanlink.mobile.net.LinkError
import com.lanlink.mobile.net.NetUtils
import kotlinx.coroutines.delay
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(vm: LinkViewModel, saved: Saved) {
    val state by vm.state.collectAsStateWithLifecycle()
    val net by vm.network.collectAsStateWithLifecycle()
    val items by vm.items.collectAsStateWithLifecycle()
    var tab by rememberSaveable { mutableStateOf(0) }
    var menu by remember { mutableStateOf(false) }
    var confirmUnpair by remember { mutableStateOf(false) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(saved.serverName, fontWeight = FontWeight.Bold)
                        Text("${saved.host}:${saved.port}", style = MaterialTheme.typography.bodySmall)
                    }
                },
                actions = {
                    IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, "المزيد") }
                    DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        DropdownMenuItem(text = { Text("مسح المحادثة") }, onClick = { vm.clearChat(); menu = false })
                        DropdownMenuItem(text = { Text("فصل وإلغاء الاقتران") }, onClick = { confirmUnpair = true; menu = false })
                    }
                },
            )
        },
    ) { pad ->
        Column(Modifier.padding(pad).fillMaxSize().imePadding()) {
            StatusBar(state, onRetry = vm::retryNow, onRepair = vm::unpair)
            net.warningFor(saved.host)?.let {
                Text(
                    "⚠ $it", color = StatusColors.warn, style = MaterialTheme.typography.bodySmall,
                    modifier = Modifier.fillMaxWidth().background(StatusColors.warn.copy(alpha = 0.12f)).padding(10.dp),
                )
            }
            TabRow(selectedTabIndex = tab) {
                listOf("الرسائل", "الملفات", "الأوامر").forEachIndexed { i, t ->
                    Tab(selected = tab == i, onClick = { tab = i }, text = { Text(t) })
                }
            }
            when (tab) {
                0 -> MessagesTab(items, vm)
                1 -> FilesTab(items.filter { it.kind is OutKind.FileUpload }, vm)
                else -> CommandsTab(vm)
            }
        }
    }

    if (confirmUnpair) {
        AlertDialog(
            onDismissRequest = { confirmUnpair = false },
            title = { Text("فصل الهاتف؟") },
            text = { Text("سيُحذف الاقتران من هذا الهاتف، وستحتاج رمز الاقتران للاتصال مجدداً.") },
            confirmButton = { TextButton(onClick = { confirmUnpair = false; vm.unpair() }) { Text("فصل") } },
            dismissButton = { TextButton(onClick = { confirmUnpair = false }) { Text("إلغاء") } },
        )
    }
}

/** شريط حالة الاتصال: لون + نص + زمن الاستجابة + عدّاد إعادة المحاولة. */
@Composable
fun StatusBar(state: LinkState, onRetry: () -> Unit, onRepair: () -> Unit) {
    val (color, title, detail) = when (state) {
        is LinkState.Connected -> Triple(
            StatusColors.ok, "متصل",
            "زمن الاستجابة ${state.latencyMs} ms — ${NetUtils.latencyLabel(state.latencyMs)}",
        )
        LinkState.Connecting -> Triple(StatusColors.warn, "جارٍ الاتصال…", null)
        is LinkState.Retrying -> {
            var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
            LaunchedEffect(state) { while (true) { now = System.currentTimeMillis(); delay(250) } }
            val secs = ((state.nextRetryAt - now + 999) / 1000).coerceAtLeast(0)
            Triple(
                StatusColors.warn, "غير متصل — إعادة المحاولة",
                "${state.error.title}. ${state.error.hint}\nالمحاولة ${state.attempt} · " +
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
            state is LinkState.Retrying -> TextButton(onClick = onRetry) { Text("حاول الآن") }
            state is LinkState.NeedsAction && state.error is LinkError.Unauthorized ->
                TextButton(onClick = onRepair) { Text("إعادة الاقتران") }
            state is LinkState.NeedsAction -> TextButton(onClick = onRetry) { Text("حاول مجدداً") }
        }
    }
}

@Composable
private fun MessagesTab(items: List<ChatItem>, vm: LinkViewModel) {
    var text by rememberSaveable { mutableStateOf("") }
    val list = rememberLazyListState()
    LaunchedEffect(items.size) { if (items.isNotEmpty()) list.animateScrollToItem(items.size - 1) }
    Column(Modifier.fillMaxSize()) {
        if (items.isEmpty()) {
            Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                Text(
                    "أرسل نصاً إلى الكمبيوتر، والرسائل التي يرسلها الكمبيوتر تظهر هنا.",
                    style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(32.dp),
                )
            }
        } else {
            LazyColumn(Modifier.weight(1f), state = list, contentPadding = PaddingValues(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(items, key = { it.id }) { Bubble(it, vm) }
            }
        }
        Row(Modifier.fillMaxWidth().padding(8.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                value = text, onValueChange = { text = it }, placeholder = { Text("اكتب رسالة للكمبيوتر…") },
                modifier = Modifier.weight(1f), maxLines = 4,
            )
            IconButton(onClick = { vm.sendText(text); text = "" }, enabled = text.isNotBlank()) {
                Icon(Icons.AutoMirrored.Filled.Send, "إرسال", tint = MaterialTheme.colorScheme.primary)
            }
        }
    }
}

private val timeFmt = SimpleDateFormat("HH:mm", Locale.US)

@Composable
private fun Bubble(item: ChatItem, vm: LinkViewModel) {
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
                            TextButton(onClick = { vm.retryItem(item.id) }) { Text("إعادة") }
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
private fun FilesTab(files: List<ChatItem>, vm: LinkViewModel) {
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) vm.sendFiles(uris)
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
            items(files.reversed(), key = { it.id }) { Bubble(it, vm) }
        }
    }
}

@Composable
private fun CommandsTab(vm: LinkViewModel) {
    var dialog by remember { mutableStateOf<String?>(null) }
    var input by remember { mutableStateOf("") }
    Column(Modifier.fillMaxSize().padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("أوامر آمنة يُنفّذها الكمبيوتر (قائمة محددة مسبقاً):", style = MaterialTheme.typography.bodySmall)
        CommandButton(Icons.Default.NotificationsActive, "إظهار تنبيه على الكمبيوتر") { input = ""; dialog = "notify" }
        CommandButton(Icons.Default.Link, "فتح رابط في متصفح الكمبيوتر") { input = "https://"; dialog = "open_url" }
        CommandButton(Icons.Default.Folder, "فتح مجلد الملفات المستلمة") { vm.sendCommand("open_received_folder", "فتح مجلد الملفات المستلمة") }
        CommandButton(Icons.Default.Info, "معلومات الكمبيوتر") { vm.sendCommand("system_info", "معلومات الكمبيوتر") }
        Text("نتيجة كل أمر تظهر في تبويب الرسائل.", style = MaterialTheme.typography.bodySmall)
    }
    dialog?.let { cmd ->
        AlertDialog(
            onDismissRequest = { dialog = null },
            title = { Text(if (cmd == "notify") "نص التنبيه" else "الرابط") },
            text = { OutlinedTextField(value = input, onValueChange = { input = it }, singleLine = cmd == "open_url") },
            confirmButton = {
                TextButton(enabled = input.isNotBlank(), onClick = {
                    if (cmd == "notify") vm.sendCommand("notify", "تنبيه: $input", mapOf("text" to input))
                    else vm.sendCommand("open_url", "فتح $input", mapOf("url" to input.trim()))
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

