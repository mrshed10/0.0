package com.hotspotguard.core

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.hotspotguard.MainActivity
import com.hotspotguard.R
import com.hotspotguard.data.Device
import com.hotspotguard.service.DeviceActionReceiver
import com.hotspotguard.service.ExpiryAlarmReceiver

object Notifier {
    const val CH_SERVICE = "guard_service"
    const val CH_NEW = "new_devices"
    const val CH_EXPIRY = "expiry"
    const val ID_SERVICE = 1

    fun createChannels(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannels(
            listOf(
                NotificationChannel(CH_SERVICE, "حالة الحماية", NotificationManager.IMPORTANCE_LOW),
                NotificationChannel(CH_NEW, "أجهزة جديدة", NotificationManager.IMPORTANCE_HIGH).apply {
                    description = "تنبيه عند محاولة جهاز جديد الاتصال بالشبكة المشتركة"
                },
                NotificationChannel(CH_EXPIRY, "انتهاء مدة الوصول", NotificationManager.IMPORTANCE_DEFAULT),
            )
        )
    }

    private fun openApp(ctx: Context, mac: String? = null): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            mac?.let { putExtra(MainActivity.EXTRA_MAC, it) }
        }
        return PendingIntent.getActivity(ctx, mac?.hashCode() ?: 0, i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun serviceNotification(ctx: Context, text: String): Notification =
        Notification.Builder(ctx, CH_SERVICE)
            .setSmallIcon(R.drawable.ic_shield)
            .setContentTitle("حارس الشبكة يعمل")
            .setContentText(text)
            .setOngoing(true)
            .setContentIntent(openApp(ctx))
            .setCategory(Notification.CATEGORY_SERVICE)
            .build()

    private fun canPost(ctx: Context) = Build.VERSION.SDK_INT < 33 ||
        ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    fun updateService(ctx: Context, text: String) {
        if (!canPost(ctx)) return
        ctx.getSystemService(NotificationManager::class.java).notify(ID_SERVICE, serviceNotification(ctx, text))
    }

    private fun action(ctx: Context, d: Device, act: String, label: String): Notification.Action {
        val i = Intent(ctx, DeviceActionReceiver::class.java).apply {
            action = act
            putExtra(DeviceActionReceiver.EXTRA_MAC, d.mac)
        }
        val pi = PendingIntent.getBroadcast(ctx, (d.mac + act).hashCode(), i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        return Notification.Action.Builder(null, label, pi).build()
    }

    fun newDevice(ctx: Context, d: Device, whitelistMode: Boolean) {
        if (!canPost(ctx)) return
        val body = buildString {
            append(d.displayName)
            if (d.lastIp.isNotBlank()) append(" • ").append(d.lastIp)
            append(" • ").append(d.mac.uppercase())
            append('\n')
            append(if (whitelistMode) "تم حظره تلقائياً (وضع القائمة البيضاء) حتى توافق عليه." else "متصل الآن بالشبكة المشتركة.")
        }
        val n = Notification.Builder(ctx, CH_NEW)
            .setSmallIcon(R.drawable.ic_shield)
            .setContentTitle(if (whitelistMode) "جهاز جديد يحاول الاتصال" else "جهاز جديد اتصل")
            .setContentText(body.lineSequence().first())
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(openApp(ctx, d.mac))
            .setAutoCancel(true)
            .addAction(action(ctx, d, DeviceActionReceiver.ACTION_ALLOW, "سماح"))
            .addAction(action(ctx, d, DeviceActionReceiver.ACTION_BLOCK, "حظر"))
            .build()
        ctx.getSystemService(NotificationManager::class.java).notify(d.mac.hashCode(), n)
    }

    fun expired(ctx: Context, d: Device) {
        if (!canPost(ctx)) return
        val n = Notification.Builder(ctx, CH_EXPIRY)
            .setSmallIcon(R.drawable.ic_shield)
            .setContentTitle("انتهت مدة الوصول")
            .setContentText("تم قطع الإنترنت عن ${d.displayName}")
            .setContentIntent(openApp(ctx, d.mac))
            .setAutoCancel(true)
            .addAction(action(ctx, d, DeviceActionReceiver.ACTION_ALLOW, "سماح دائم"))
            .build()
        ctx.getSystemService(NotificationManager::class.java).notify(d.mac.hashCode() xor 0x5a5a, n)
    }

    fun cancelFor(ctx: Context, mac: String) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.cancel(mac.hashCode())
        nm.cancel(mac.hashCode() xor 0x5a5a)
    }
}

/** Exact, Doze-proof wake-up at the next access expiry. */
object ExpiryAlarm {
    private fun pi(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 42, Intent(ctx, ExpiryAlarmReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    fun schedule(ctx: Context, at: Long?) {
        val am = ctx.getSystemService(AlarmManager::class.java)
        if (at == null) { am.cancel(pi(ctx)); return }
        val exact = Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()
        if (exact) am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi(ctx))
        else am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi(ctx))
    }
}
