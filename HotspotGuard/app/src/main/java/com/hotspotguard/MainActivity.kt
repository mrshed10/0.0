package com.hotspotguard

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.navigation.NavType
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.rememberNavController
import androidx.navigation.navArgument
import com.hotspotguard.ui.DeviceDetailScreen
import com.hotspotguard.ui.DevicesScreen
import com.hotspotguard.ui.HotspotGuardTheme
import com.hotspotguard.ui.MainViewModel
import com.hotspotguard.ui.SettingsScreen
import com.hotspotguard.service.GuardService

class MainActivity : ComponentActivity() {
    private val vm: MainViewModel by viewModels()
    private val openMac = mutableStateOf<String?>(null)

    private val notifPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) {}

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        openMac.value = intent?.getStringExtra(EXTRA_MAC)
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) notifPermission.launch(Manifest.permission.POST_NOTIFICATIONS)

        setContent {
            HotspotGuardTheme {
                Surface(color = MaterialTheme.colorScheme.background) {
                    val nav = rememberNavController()
                    val snackbar = remember { SnackbarHostState() }
                    LaunchedEffect(Unit) { vm.messages.collect { snackbar.showSnackbar(it) } }
                    LaunchedEffect(openMac.value) {
                        openMac.value?.let { nav.navigate("device/$it") { launchSingleTop = true }; openMac.value = null }
                    }
                    NavHost(navController = nav, startDestination = "devices") {
                        composable("devices") {
                            DevicesScreen(vm, snackbar, onOpen = { nav.navigate("device/$it") }, onSettings = { nav.navigate("settings") })
                        }
                        composable("device/{mac}", arguments = listOf(navArgument("mac") { type = NavType.StringType })) { e ->
                            DeviceDetailScreen(vm, e.arguments?.getString("mac").orEmpty(), snackbar, onBack = { nav.popBackStack() })
                        }
                        composable("settings") { SettingsScreen(vm, snackbar, onBack = { nav.popBackStack() }) }
                    }
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        // Make sure the service is alive whenever the user opens the app with protection on.
        if (vm.settings.value.protectionEnabled) GuardService.start(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra(EXTRA_MAC)?.let { openMac.value = it }
    }

    companion object {
        const val EXTRA_MAC = "open_mac"
    }
}
