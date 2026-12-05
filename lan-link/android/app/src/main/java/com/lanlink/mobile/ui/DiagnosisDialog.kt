package com.lanlink.mobile.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.lanlink.mobile.DiagState

/** نافذة "تشخيص الاتصال": خطوات الفحص مع ✓/✗ ثم السبب المرجّح وخطوات الحل. */
@Composable
fun DiagnosisDialog(diag: DiagState, onDismiss: () -> Unit, onRetry: () -> Unit) {
    if (!diag.running && diag.result == null) return
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("تشخيص الاتصال") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                if (diag.running) {
                    Text("جارٍ فحص Wi-Fi، الراوتر، الاكتشاف، والمنفذ…")
                    LinearProgressIndicator(Modifier.fillMaxWidth())
                }
                diag.result?.let { d ->
                    d.steps.forEach { st ->
                        Row {
                            Text(
                                when (st.ok) { true -> "✓"; false -> "✗"; null -> "•" },
                                color = when (st.ok) { true -> StatusColors.ok; false -> StatusColors.bad; null -> MaterialTheme.colorScheme.onSurfaceVariant },
                                fontWeight = FontWeight.Bold,
                            )
                            Spacer(Modifier.width(8.dp))
                            Column {
                                Text(st.label, fontWeight = FontWeight.SemiBold)
                                Text(st.detail, style = MaterialTheme.typography.bodySmall)
                            }
                        }
                    }
                    if (d.steps.isNotEmpty()) HorizontalDivider()
                    Card(colors = CardDefaults.cardColors(
                        containerColor = (if (d.healthy) StatusColors.ok else StatusColors.warn).copy(alpha = 0.13f),
                    )) {
                        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(d.verdict, fontWeight = FontWeight.Bold, color = if (d.healthy) StatusColors.ok else StatusColors.warn)
                            d.fixes.forEachIndexed { i, f -> Text("${i + 1}. $f", style = MaterialTheme.typography.bodySmall) }
                        }
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("إغلاق") } },
        dismissButton = { if (!diag.running) TextButton(onClick = onRetry) { Text("إعادة الفحص") } },
    )
}
