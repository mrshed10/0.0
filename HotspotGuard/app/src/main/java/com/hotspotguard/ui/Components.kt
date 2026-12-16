package com.hotspotguard.ui

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.background
import com.hotspotguard.data.Access
import com.hotspotguard.data.Device
import com.hotspotguard.data.LinkState
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

val Green = Color(0xFF1FA67A)
val Red = Color(0xFFD64545)
val Amber = Color(0xFFE0A100)
val Grey = Color(0xFF8A94A0)

@Composable
fun HotspotGuardTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val ctx = LocalContext.current
    val scheme = when {
        Build.VERSION.SDK_INT >= 31 -> if (dark) dynamicDarkColorScheme(ctx) else dynamicLightColorScheme(ctx)
        dark -> darkColorScheme(primary = Color(0xFF4FD1A5), secondary = Color(0xFF8AB4F8))
        else -> lightColorScheme(primary = Color(0xFF0E7C66), secondary = Color(0xFF2F6FDB))
    }
    MaterialTheme(colorScheme = scheme) {
        // The whole UI is Arabic: force right-to-left regardless of the system language.
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) { content() }
    }
}

private val latin = Locale.ENGLISH
fun fmtTime(ts: Long): String = SimpleDateFormat("yyyy/MM/dd  HH:mm:ss", latin).format(Date(ts))
fun fmtShort(ts: Long): String = SimpleDateFormat("MM/dd HH:mm:ss", latin).format(Date(ts))

fun fmtRemaining(ms: Long): String {
    val s = (ms / 1000).coerceAtLeast(0)
    val d = s / 86_400
    val h = (s % 86_400) / 3_600
    val m = (s % 3_600) / 60
    val sec = s % 60
    val clock = String.format(latin, "%02d:%02d:%02d", h, m, sec)
    return if (d > 0) "$d يوم  $clock" else clock
}

fun linkLabel(state: Int) = when (state) {
    LinkState.ACTIVE -> "متصل"
    LinkState.STALE -> "خامل"
    else -> "غير متصل"
}

fun linkColor(state: Int) = when (state) {
    LinkState.ACTIVE -> Green
    LinkState.STALE -> Amber
    else -> Grey
}

/** Label + colour describing the effective access decision for a device. */
fun accessBadge(d: Device, whitelist: Boolean, now: Long): Pair<String, Color> = when {
    d.access == Access.BLOCKED && d.expired -> "انتهت المدة" to Red
    d.access == Access.BLOCKED -> "محظور" to Red
    d.access == Access.ALLOWED && d.expiresAt != null && now >= d.expiresAt -> "انتهت المدة" to Red
    d.access == Access.ALLOWED && d.expiresAt != null -> "مسموح بمدة" to Green
    d.access == Access.ALLOWED -> "مسموح" to Green
    whitelist -> "بانتظار الموافقة • محظور" to Amber
    else -> "جديد (مسموح)" to Grey
}

@Composable
fun Dot(color: Color) {
    Spacer(Modifier.size(10.dp).clip(CircleShape).background(color))
}

@Composable
fun Badge(text: String, color: Color) {
    Surface(color = color.copy(alpha = 0.15f), shape = RoundedCornerShape(50)) {
        Text(
            text, color = color, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 3.dp),
        )
    }
}

/**
 * Pick an access duration: presets or a custom amount of hours/days/weeks/months, or permanent.
 * [onPick] receives (amount, unit) or (null, null) for "دائم / غير محدود".
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun DurationDialog(title: String, onDismiss: () -> Unit, onPick: (Int?, DurationUnit?) -> Unit) {
    var amount by remember { mutableStateOf("30") }
    var unit by remember { mutableStateOf(DurationUnit.MINUTES) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("اختيار سريع", style = MaterialTheme.typography.labelLarge)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    listOf(
                        "15 دقيقة" to (15 to DurationUnit.MINUTES), "30 دقيقة" to (30 to DurationUnit.MINUTES),
                        "ساعة" to (1 to DurationUnit.HOURS), "3 ساعات" to (3 to DurationUnit.HOURS),
                        "يوم" to (1 to DurationUnit.DAYS), "أسبوع" to (1 to DurationUnit.WEEKS),
                        "شهر" to (1 to DurationUnit.MONTHS),
                    ).forEach { (label, v) ->
                        FilterChip(selected = false, onClick = { onPick(v.first, v.second) }, label = { Text(label) })
                    }
                }
                Text("مدة مخصصة", style = MaterialTheme.typography.labelLarge)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = amount,
                        onValueChange = { v -> amount = v.filter { it.isDigit() }.take(4) },
                        label = { Text("العدد") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                        modifier = Modifier.width(110.dp),
                    )
                }
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    DurationUnit.entries.forEach { u ->
                        FilterChip(selected = unit == u, onClick = { unit = u }, label = { Text(u.label) })
                    }
                }
                TextButton(onClick = { onPick(null, null) }, modifier = Modifier.fillMaxWidth()) {
                    Text("دائم / غير محدود")
                }
            }
        },
        confirmButton = {
            TextButton(
                enabled = (amount.toIntOrNull() ?: 0) > 0,
                onClick = { onPick(amount.toInt(), unit) },
            ) { Text("تطبيق") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("إلغاء") } },
    )
}
