package com.tgstickers.wa.ui

import android.content.ActivityNotFoundException
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Tab
import androidx.compose.material3.TabRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.tgstickers.wa.whatsapp.StickerPack
import com.tgstickers.wa.whatsapp.WhatsAppHelper

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MainScreen(vm: MainViewModel) {
    val state by vm.state.collectAsStateWithLifecycle()
    val snackbar = remember { SnackbarHostState() }
    var tab by rememberSaveable { mutableIntStateOf(0) }
    var packToDelete by remember { mutableStateOf<StickerPack?>(null) }

    val waLauncher = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) {
        vm.onWhatsAppResult(it.resultCode, it.data)
    }
    // فتح واتساب عند طلب الـ ViewModel (حزمة تلو الأخرى)
    LaunchedEffect(state.launch) {
        val req = state.launch ?: return@LaunchedEffect
        vm.consumeLaunch()
        try {
            waLauncher.launch(WhatsAppHelper.createAddIntent(req.pack, req.app))
        } catch (e: ActivityNotFoundException) {
            vm.onLaunchFailed(req.app)
        }
    }
    LaunchedEffect(state.message) {
        state.message?.let { snackbar.showSnackbar(it); vm.consumeMessage() }
    }

    Scaffold(
        topBar = {
            Column {
                TopAppBar(
                    title = { Text("ملصقات تيليجرام ← واتساب", fontWeight = FontWeight.Bold) },
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = MaterialTheme.colorScheme.primary,
                        titleContentColor = MaterialTheme.colorScheme.onPrimary,
                    ),
                )
                TabRow(selectedTabIndex = tab) {
                    Tab(selected = tab == 0, onClick = { tab = 0 }, text = { Text("استيراد من تيليجرام") })
                    Tab(selected = tab == 1, onClick = { tab = 1 }, text = { Text("حزمتي المخصصة (${state.custom.size})") })
                }
            }
        },
        bottomBar = {
            when (tab) {
                0 -> if (state.set != null) ImportActionsBar(state, vm)
                else -> CustomActionsBar(state, vm)
            }
        },
        snackbarHost = { SnackbarHost(snackbar) },
    ) { padding ->
        when (tab) {
            0 -> ImportTab(state, vm, padding, onDeletePack = { packToDelete = it })
            else -> CustomTab(state, vm, padding)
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

    state.alert?.let { msg ->
        AlertDialog(
            onDismissRequest = vm::dismissAlert,
            title = { Text("تنبيه") },
            text = { Text(msg) },
            confirmButton = { TextButton(onClick = vm::dismissAlert) { Text("حسناً") } },
        )
    }

    state.chooseAppFor?.let { packs ->
        AlertDialog(
            onDismissRequest = { vm.chooseApp(null) },
            title = { Text("إضافة إلى…") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(if (packs.size > 1) "سيتم إضافة ${packs.size} حزم بالتتابع." else "اختر التطبيق:")
                    state.installedApps.forEach { app ->
                        Button(onClick = { vm.chooseApp(app) }, modifier = Modifier.fillMaxWidth()) { Text(app.label) }
                    }
                }
            },
            confirmButton = {},
            dismissButton = { TextButton(onClick = { vm.chooseApp(null) }) { Text("إلغاء") } },
        )
    }
}
