package com.tgstickers.wa.ui

import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.tgstickers.wa.telegram.StickerKind
import com.tgstickers.wa.telegram.TgSticker
import com.tgstickers.wa.whatsapp.StickerPack
import com.tgstickers.wa.whatsapp.StickerPackStore
import com.tgstickers.wa.whatsapp.WhatsAppApp
import com.tgstickers.wa.whatsapp.WhatsAppHelper
import java.io.File

private fun LazyGridScope.fullWidth(content: @Composable () -> Unit) =
    item(span = { GridItemSpan(maxLineSpan) }) { content() }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MainScreen(vm: MainViewModel) {
    val state by vm.state.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val snackbar = remember { SnackbarHostState() }
    var packToDelete by remember { mutableStateOf<StickerPack?>(null) }

    val waLauncher = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        vm.onWhatsAppResult(it.resultCode, it.data)
    }
    val addToWhatsApp: (StickerPack, WhatsAppApp) -> Unit = { pack, app ->
        try {
            waLauncher.launch(WhatsAppHelper.createAddIntent(pack, app))
        } catch (e: ActivityNotFoundException) {
            vm.toast("${app.label} غير مثبت أو لا يدعم إضافة الملصقات")
        }
    }

    LaunchedEffect(state.message) {
        state.message?.let { snackbar.showSnackbar(it); vm.consumeMessage() }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("ملصقات تيليجرام ← واتساب", fontWeight = FontWeight.Bold) },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.primary,
                    titleContentColor = MaterialTheme.colorScheme.onPrimary,
                ),
            )
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { padding ->
        LazyVerticalGrid(
            columns = GridCells.Adaptive(84.dp),
            modifier = Modifier.fillMaxSize().padding(padding),
            contentPadding = PaddingValues(12.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            fullWidth { TokenCard(state, vm) }
            fullWidth { LinkCard(state, vm) }
            state.progress?.let { p -> fullWidth { ProgressCard(p) } }

            if (state.packs.isNotEmpty()) {
                fullWidth { SectionTitle("الحزم الجاهزة (${state.packs.size})") }
                if (state.installedApps.isEmpty()) {
                    fullWidth { Hint("لم يُعثر على واتساب أو واتساب بزنس على هذا الجهاز.") }
                }
                state.packs.forEach { ui ->
                    fullWidth {
                        PackCard(ui, state.installedApps, onAdd = addToWhatsApp, onDelete = { packToDelete = ui.pack })
                    }
                }
            }

            state.set?.let { set ->
                fullWidth { SetHeader(state, vm) }
                items(set.stickers, key = { it.uniqueId }) { st ->
                    StickerCell(
                        sticker = st,
                        thumb = vm.thumbnails[st.uniqueId],
                        selected = st.uniqueId in state.selected,
                        onClick = { vm.toggle(st) },
                    )
                }
            }
        }
    }

    packToDelete?.let { pack ->
        AlertDialog(
            onDismissRequest = { packToDelete = null },
            title = { Text("حذف الحزمة") },
            text = { Text("سيتم حذف \"${pack.name}\" من التطبيق، وقد تختفي من واتساب أيضاً.") },
            confirmButton = { TextButton(onClick = { vm.deletePack(pack); packToDelete = null }) { Text("حذف") } },
            dismissButton = { TextButton(onClick = { packToDelete = null }) { Text("إلغاء") } },
        )
    }
}

@Composable
private fun SectionCard(title: String, content: @Composable () -> Unit) {
    Card(modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            content()
        }
    }
}

@Composable
private fun SectionTitle(text: String) =
    Text(text, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 8.dp))

@Composable
private fun Hint(text: String) =
    Text(text, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)

@Composable
private fun TokenCard(state: UiState, vm: MainViewModel) {
    SectionCard("١. توكن بوت تيليجرام") {
        if (state.tokenSaved) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Default.Check, null, tint = MaterialTheme.colorScheme.primary)
                Spacer(Modifier.width(6.dp))
                Text("التوكن محفوظ (…${state.token.takeLast(4)}) • الناشر: ${state.publisher}", Modifier.weight(1f))
                TextButton(onClick = vm::editToken) { Text("تعديل") }
            }
        } else {
            var visible by rememberSaveable { mutableStateOf(false) }
            OutlinedTextField(
                value = state.token,
                onValueChange = vm::onTokenChange,
                label = { Text("Bot Token") },
                placeholder = { Text("123456789:ABC…") },
                singleLine = true,
                visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                trailingIcon = { TextButton(onClick = { visible = !visible }) { Text(if (visible) "إخفاء" else "إظهار") } },
                modifier = Modifier.fillMaxWidth(),
            )
            OutlinedTextField(
                value = state.publisher,
                onValueChange = vm::onPublisherChange,
                label = { Text("اسم الناشر (يظهر في واتساب)") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            Hint("أنشئ بوتاً مجانياً من @BotFather في تيليجرام وانسخ التوكن. يُحفظ على جهازك فقط.")
            Button(onClick = { vm.saveSettings() }, modifier = Modifier.fillMaxWidth()) { Text("حفظ") }
        }
    }
}

@Composable
private fun LinkCard(state: UiState, vm: MainViewModel) {
    val clipboard = LocalClipboardManager.current
    SectionCard("٢. رابط حزمة الملصقات") {
        OutlinedTextField(
            value = state.link,
            onValueChange = vm::onLinkChange,
            label = { Text("t.me/addstickers/…") },
            singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
            trailingIcon = {
                TextButton(onClick = { clipboard.getText()?.text?.let(vm::onLinkChange) }) { Text("لصق") }
            },
            modifier = Modifier.fillMaxWidth(),
        )
        Button(onClick = vm::fetchSet, enabled = !state.busy, modifier = Modifier.fillMaxWidth()) {
            Text("جلب الحزمة")
        }
    }
}

@Composable
private fun ProgressCard(p: ProgressState) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.secondaryContainer),
    ) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row {
                Text(p.text, Modifier.weight(1f))
                if (p.fraction >= 0) Text("${(p.fraction * 100).toInt()}%", fontWeight = FontWeight.Bold)
            }
            if (p.fraction < 0) {
                LinearProgressIndicator(Modifier.fillMaxWidth())
            } else {
                LinearProgressIndicator(progress = { p.fraction }, modifier = Modifier.fillMaxWidth())
            }
        }
    }
}

@Composable
private fun SetHeader(state: UiState, vm: MainViewModel) {
    val set = state.set ?: return
    val all = state.selected.size == set.stickers.size
    val hasVideo = set.stickers.any { it.kind == StickerKind.VIDEO_WEBM && it.uniqueId in state.selected }
    SectionCard("٣. ${set.title}") {
        Hint("${set.stickers.size} ملصق • المحدد: ${state.selected.size} • تُقسَّم تلقائياً إلى حزم من 3 إلى 30، ويُفصل الثابت عن المتحرك.")
        if (hasVideo) {
            Hint("تنبيه: ملصقات الفيديو (WebM) قد تظهر بخلفية سوداء لأن أندرويد لا يفكّ شفافية VP9.")
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton(onClick = vm::toggleAll, enabled = !state.busy) {
                Text(if (all) "إلغاء التحديد" else "تحديد الكل")
            }
            Button(
                onClick = vm::convertSelected,
                enabled = !state.busy && state.selected.isNotEmpty(),
                modifier = Modifier.weight(1f),
            ) { Text("تحويل وإنشاء الحزم (${state.selected.size})") }
        }
    }
}

@Composable
private fun StickerCell(sticker: TgSticker, thumb: androidx.compose.ui.graphics.ImageBitmap?, selected: Boolean, onClick: () -> Unit) {
    val primary = MaterialTheme.colorScheme.primary
    Box(
        modifier = Modifier
            .aspectRatio(1f)
            .clip(RoundedCornerShape(12.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .border(if (selected) BorderStroke(3.dp, primary) else BorderStroke(1.dp, Color.Transparent), RoundedCornerShape(12.dp))
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        if (thumb != null) {
            Image(thumb, contentDescription = sticker.emoji, modifier = Modifier.fillMaxSize().padding(6.dp))
        } else {
            Text(sticker.emoji ?: "…", fontSize = 30.sp)
        }
        if (sticker.kind != StickerKind.STATIC) {
            Text(
                if (sticker.kind == StickerKind.VIDEO_WEBM) "فيديو" else "متحرك",
                fontSize = 9.sp,
                color = Color.White,
                modifier = Modifier.align(Alignment.BottomStart).padding(4.dp)
                    .background(Color(0x99000000), RoundedCornerShape(4.dp)).padding(horizontal = 4.dp),
            )
        }
        if (selected) {
            Icon(
                Icons.Default.Check, null, tint = Color.White,
                modifier = Modifier.align(Alignment.TopEnd).padding(4.dp).size(20.dp)
                    .background(primary, CircleShape).padding(2.dp),
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PackCard(
    ui: PackUi,
    installed: List<WhatsAppApp>,
    onAdd: (StickerPack, WhatsAppApp) -> Unit,
    onDelete: () -> Unit,
) {
    val context = LocalContext.current
    val pack = ui.pack
    val tray = remember(pack.identifier) {
        val f = File(StickerPackStore.packDir(context, pack.identifier), pack.trayImageFile)
        BitmapFactory.decodeFile(f.absolutePath)?.asImageBitmap()
    }
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(52.dp).clip(RoundedCornerShape(10.dp)).background(MaterialTheme.colorScheme.surfaceVariant),
                    contentAlignment = Alignment.Center,
                ) { tray?.let { Image(it, null, Modifier.fillMaxSize().padding(4.dp)) } }
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(pack.name, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Hint("${pack.stickers.size} ملصق • ${if (pack.animated) "متحركة" else "ثابتة"}")
                }
                IconButton(onClick = onDelete) { Icon(Icons.Default.Delete, "حذف") }
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                installed.forEach { app ->
                    if (app in ui.addedTo) {
                        OutlinedButton(onClick = { onAdd(pack, app) }) { Text("✓ مضافة في ${app.label}") }
                    } else {
                        FilledTonalButton(onClick = { onAdd(pack, app) }) { Text("إضافة إلى ${app.label}") }
                    }
                }
                if (installed.isEmpty()) {
                    Text("ثبّت واتساب لإضافة الحزمة", textAlign = TextAlign.Center)
                }
            }
        }
    }
}
