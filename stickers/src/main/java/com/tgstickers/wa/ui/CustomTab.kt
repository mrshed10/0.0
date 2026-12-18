package com.tgstickers.wa.ui

import android.graphics.BitmapFactory
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.tgstickers.wa.convert.WhatsAppSpec.MIN_STICKERS_PER_PACK
import com.tgstickers.wa.whatsapp.CustomCollectionStore
import com.tgstickers.wa.whatsapp.CustomSticker
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

@Composable
fun CustomTab(state: UiState, vm: MainViewModel, padding: PaddingValues) {
    var toDelete by remember { mutableStateOf<CustomSticker?>(null) }
    val statics = state.custom.filter { !it.animated }
    val animated = state.custom.filter { it.animated }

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
        state.progress?.let { p -> fullWidth { ProgressCard(p) } }
        fullWidth {
            SectionCard("حزمتي المخصصة") {
                Text("${state.custom.size} ملصق • ثابتة: ${statics.size} • متحركة: ${animated.size}", fontWeight = FontWeight.Bold)
                Hint(
                    "اجمع ملصقات مفردة من حزم تيليجرام مختلفة: اختر ملصقات من تبويب الاستيراد ثم اضغط \"حفظ في حزمتي المخصصة\". " +
                        "واتساب يشترط 3 ملصقات على الأقل من النوع نفسه، لذا تُضاف الثابتة والمتحركة كحزمتين منفصلتين، " +
                        "وما زاد عن 30 يُقسَّم تلقائياً."
                )
                val added = state.customPacks.filter { it.addedTo.isNotEmpty() }
                if (added.isNotEmpty()) {
                    Hint("✓ مضافة في واتساب: " + added.joinToString("، ") { it.pack.name } +
                        ". بعد أي تعديل اضغط زر الإضافة مجدداً لتحديثها.")
                }
            }
        }
        if (state.custom.isEmpty()) {
            fullWidth {
                Text(
                    "لا توجد ملصقات بعد.",
                    modifier = Modifier.fillMaxWidth().padding(24.dp),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
        if (statics.isNotEmpty()) {
            fullWidth { SectionTitle("ثابتة (${statics.size})") }
            items(statics, key = { it.id }) { CustomStickerCell(it, onDelete = { toDelete = it }) }
        }
        if (animated.isNotEmpty()) {
            fullWidth { SectionTitle("متحركة (${animated.size})") }
            items(animated, key = { it.id }) { CustomStickerCell(it, onDelete = { toDelete = it }) }
        }
    }

    toDelete?.let { s ->
        AlertDialog(
            onDismissRequest = { toDelete = null },
            title = { Text("حذف الملصق") },
            text = { Text("حذف هذا الملصق ${s.emoji ?: ""} من حزمتي المخصصة؟") },
            confirmButton = { TextButton(onClick = { vm.removeCustom(s); toDelete = null }) { Text("حذف") } },
            dismissButton = { TextButton(onClick = { toDelete = null }) { Text("إلغاء") } },
        )
    }
}

@Composable
fun CustomActionsBar(state: UiState, vm: MainViewModel) {
    if (state.custom.isEmpty()) return
    val best = maxOf(state.customStatic, state.customAnimated)
    val ready = best >= MIN_STICKERS_PER_PACK
    BottomActions {
        Button(onClick = vm::addCustomToWhatsApp, enabled = ready && !state.busy, modifier = Modifier.fillMaxWidth()) {
            Text("إضافة الحزمة المخصصة إلى واتساب")
        }
        if (!ready) {
            Hint("أضف ${MIN_STICKERS_PER_PACK - best} ملصق آخر من النوع نفسه لتفعيل الإضافة (الحد الأدنى 3).")
        }
    }
}

@Composable
private fun CustomStickerCell(sticker: CustomSticker, onDelete: () -> Unit) {
    val context = LocalContext.current
    val image by produceState<ImageBitmap?>(null, sticker.id) {
        value = withContext(Dispatchers.IO) {
            val f = CustomCollectionStore.file(context, sticker)
            // BitmapFactory يفكّ الإطار الأول من WebP المتحرك
            BitmapFactory.decodeFile(f.absolutePath, BitmapFactory.Options().apply { inSampleSize = 2 })?.asImageBitmap()
        }
    }
    Box(
        Modifier.aspectRatio(1f).clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.surfaceVariant),
        contentAlignment = Alignment.Center,
    ) {
        image?.let { Image(it, sticker.emoji, Modifier.fillMaxSize().padding(8.dp)) }
            ?: Text(sticker.emoji ?: "…", fontSize = 30.sp)
        IconButton(
            onClick = onDelete,
            modifier = Modifier.align(Alignment.TopStart).padding(2.dp).size(28.dp)
                .background(Color(0xCCB00020), CircleShape),
        ) { Icon(Icons.Default.Close, "حذف", tint = Color.White, modifier = Modifier.size(16.dp)) }
        if (sticker.animated) {
            Text(
                "متحرك", fontSize = 9.sp, color = Color.White,
                modifier = Modifier.align(Alignment.BottomStart).padding(4.dp)
                    .background(Color(0x99000000), RoundedCornerShape(4.dp)).padding(horizontal = 4.dp),
            )
        }
    }
}
