package com.tgstickers.wa.ui

import android.graphics.BitmapFactory
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.Checkbox
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tgstickers.wa.telegram.StickerKind
import com.tgstickers.wa.telegram.TgSticker
import com.tgstickers.wa.whatsapp.StickerPack
import com.tgstickers.wa.whatsapp.StickerPackStore
import com.tgstickers.wa.whatsapp.WhatsAppApp
import java.io.File

@Composable
fun ImportTab(state: UiState, vm: MainViewModel, padding: PaddingValues, onDeletePack: (StickerPack) -> Unit) {
    LazyVerticalGrid(
        columns = GridCells.Adaptive(84.dp),
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(
            start = 12.dp, end = 12.dp,
            top = padding.calculateTopPadding() + 12.dp,
            bottom = padding.calculateBottomPadding() + 12.dp,
        ),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        fullWidth { TokenCard(state, vm) }
        fullWidth { LinkCard(state, vm) }
        state.progress?.let { p -> fullWidth { ProgressCard(p) } }

        val packs = state.importedPacks
        if (packs.isNotEmpty()) {
            fullWidth { SectionTitle("الحزم المُرسلة سابقاً (${packs.size})") }
            packs.forEach { ui ->
                fullWidth(key = ui.pack.identifier) {
                    PackCard(ui, state.installedApps.isNotEmpty(), onAdd = { app -> vm.requestAdd(listOf(ui.pack), app) },
                        onDelete = { onDeletePack(ui.pack) })
                }
            }
        }

        state.set?.let { set ->
            fullWidth { SetHeader(state, vm) }
            items(set.stickers, key = { it.uniqueId }) { st ->
                SelectableStickerCell(
                    sticker = st,
                    thumb = vm.thumbnails[st.uniqueId],
                    selected = st.uniqueId in state.selected,
                    enabled = !state.busy,
                    onToggle = { vm.toggle(st) },
                )
            }
        }
    }
}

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
private fun SetHeader(state: UiState, vm: MainViewModel) {
    val set = state.set ?: return
    val hasVideo = set.stickers.any { it.kind == StickerKind.VIDEO_WEBM && it.uniqueId in state.selected }
    SectionCard("٣. ${set.title} (${set.stickers.size} ملصق)") {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedButton(onClick = vm::selectAll, enabled = !state.busy && state.selected.size < set.stickers.size) {
                Text("تحديد الكل")
            }
            OutlinedButton(onClick = vm::clearSelection, enabled = !state.busy && state.selected.isNotEmpty()) {
                Text("إلغاء التحديد")
            }
        }
        Text(
            "تم اختيار: ${state.selected.size} ملصق",
            fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.primary,
        )
        Hint("اضغط على أي ملصق لتحديده. واتساب يشترط 3 إلى 30 ملصقاً في الحزمة، ولا يخلط الثابت مع المتحرك.")
        if (hasVideo) {
            Hint("تنبيه: ملصقات الفيديو (WebM) قد تظهر بخلفية سوداء لأن أندرويد لا يفكّ شفافية VP9.")
        }
    }
}

@Composable
fun ImportActionsBar(state: UiState, vm: MainViewModel) {
    val count = state.selected.size
    val enabled = !state.busy && count > 0
    BottomActions {
        Button(onClick = vm::sendSelectedToWhatsApp, enabled = enabled, modifier = Modifier.fillMaxWidth()) {
            Text("إرسال المحدد إلى واتساب ($count)")
        }
        FilledTonalButton(onClick = vm::saveSelectedToCustom, enabled = enabled, modifier = Modifier.fillMaxWidth()) {
            Text("حفظ في حزمتي المخصصة")
        }
    }
}

@Composable
private fun SelectableStickerCell(
    sticker: TgSticker,
    thumb: ImageBitmap?,
    selected: Boolean,
    enabled: Boolean,
    onToggle: () -> Unit,
) {
    val primary = MaterialTheme.colorScheme.primary
    val shape = RoundedCornerShape(12.dp)
    Box(
        modifier = Modifier
            .aspectRatio(1f)
            .clip(shape)
            .background(if (selected) primary.copy(alpha = 0.12f) else MaterialTheme.colorScheme.surfaceVariant)
            .border(if (selected) BorderStroke(3.dp, primary) else BorderStroke(1.dp, Color.Transparent), shape)
            .clickable(enabled = enabled, onClick = onToggle),
        contentAlignment = Alignment.Center,
    ) {
        if (thumb != null) {
            Image(thumb, contentDescription = sticker.emoji, modifier = Modifier.fillMaxSize().padding(8.dp))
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
        // علامة الاختيار فوق كل ملصق
        Box(
            Modifier.align(Alignment.TopStart).padding(2.dp).size(30.dp)
                .background(MaterialTheme.colorScheme.surface.copy(alpha = 0.85f), RoundedCornerShape(8.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Checkbox(checked = selected, onCheckedChange = { onToggle() }, enabled = enabled)
        }
    }
}

@Composable
private fun PackCard(
    ui: PackUi,
    hasWhatsApp: Boolean,
    onAdd: (WhatsAppApp?) -> Unit,
    onDelete: () -> Unit,
) {
    val context = LocalContext.current
    val pack = ui.pack
    val tray = remember(pack.identifier, pack.imageDataVersion) {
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
                    Hint("${pack.stickers.size} ملصق • ${if (pack.animated) "متحركة" else "ثابتة"}" +
                        if (ui.addedTo.isNotEmpty()) " • ✓ مضافة في ${ui.addedTo.joinToString("، ") { it.label }}" else "")
                }
                IconButton(onClick = onDelete) { Icon(Icons.Default.Delete, "حذف") }
            }
            if (hasWhatsApp) {
                FilledTonalButton(onClick = { onAdd(null) }) { Text("إضافة إلى واتساب") }
            }
        }
    }
}
