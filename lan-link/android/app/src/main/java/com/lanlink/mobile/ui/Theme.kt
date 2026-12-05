package com.lanlink.mobile.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection

/** ألوان الحالة ثابتة وواضحة: أخضر متصل، كهرماني إعادة محاولة، أحمر خطأ. */
object StatusColors {
    val ok = Color(0xFF138A52)
    val warn = Color(0xFFB7791F)
    val bad = Color(0xFFC53030)
}

private val Light = lightColorScheme(
    primary = Color(0xFF1F5FBF),
    onPrimary = Color.White,
    primaryContainer = Color(0xFFDCE7FA),
    background = Color(0xFFF4F6F8),
    surface = Color.White,
)

private val Dark = darkColorScheme(
    primary = Color(0xFF6EA8FF),
    onPrimary = Color(0xFF002D6B),
    primaryContainer = Color(0xFF1C365E),
    background = Color(0xFF11161C),
    surface = Color(0xFF1A2129),
)

@Composable
fun LanLinkTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) Dark else Light) {
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl, content = content)
    }
}
