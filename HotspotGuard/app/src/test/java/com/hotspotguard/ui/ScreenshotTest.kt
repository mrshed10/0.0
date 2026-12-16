package com.hotspotguard.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import app.cash.paparazzi.DeviceConfig
import app.cash.paparazzi.Paparazzi
import com.hotspotguard.core.EngineStatus
import com.hotspotguard.data.Access
import com.hotspotguard.data.Device
import com.hotspotguard.data.GuardSettings
import com.hotspotguard.data.LinkState
import org.junit.Rule
import org.junit.Test

/** Renders the real device-list composables (RTL, Arabic) without a device. Run: ./gradlew recordPaparazziDebug */
class ScreenshotTest {
    @get:Rule
    val paparazzi = Paparazzi(deviceConfig = DeviceConfig.PIXEL_6.copy(softButtons = false, locale = "ar"))

    private val now = 1_765_800_000_000L

    @Test
    fun deviceList() {
        val s = GuardSettings(protectionEnabled = true, whitelistMode = true)
        val st = EngineStatus(root = true, active = true, ifaceUp = true, rulesApplied = true, connected = 3, blocked = 2, snifferRunning = true, activeIfaces = listOf("eth0"))
        val devices = listOf(
            Device(mac = "a2:4f:11:9c:00:21", nickname = "جوال أحمد", hostname = "Galaxy-S24", lastIp = "192.168.43.21", iface = "eth0",
                linkState = LinkState.ACTIVE, access = Access.ALLOWED, expiresAt = now + 2 * 86_400_000L + 3_723_000L),
            Device(mac = "6e:02:aa:10:4b:7f", nickname = "لابتوب البيت", lastIp = "192.168.43.35", iface = "eth0",
                linkState = LinkState.ACTIVE, access = Access.ALLOWED),
            Device(mac = "da:11:5e:77:90:03", hostname = "iPhone", lastIp = "192.168.43.77", iface = "eth0",
                linkState = LinkState.ACTIVE, access = Access.PENDING),
            Device(mac = "3c:9a:01:22:e8:4d", nickname = "تابلت الأطفال", lastIp = "192.168.43.90", iface = "wlan0",
                linkState = LinkState.STALE, access = Access.BLOCKED, expired = true, expiresAt = now - 600_000L),
        )
        paparazzi.snapshot {
            MaterialTheme(colorScheme = darkColorScheme(primary = Color(0xFF4FD1A5))) {
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                    Surface(Modifier.fillMaxSize()) {
                        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            Text("حارس الشبكة", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                            ControlCard(s, st, onProtection = {}, onWhitelist = {})
                            devices.forEach { d ->
                                DeviceCard(d, s.whitelistMode, now, if (d.nickname == "جوال أحمد") 214 else 0, {}, {}, {})
                            }
                        }
                    }
                }
            }
        }
    }
}
