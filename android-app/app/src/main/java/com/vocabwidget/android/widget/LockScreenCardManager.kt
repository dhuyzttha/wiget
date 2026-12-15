package com.vocabwidget.android.widget

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.vocabwidget.android.R
import com.vocabwidget.android.data.VocabWord
import com.vocabwidget.android.data.WidgetSettings

/**
 * Displays a crisp, silent, public-visibility vocabulary card right on the Lock Screen
 * across 100% of Samsung (One UI) and Xiaomi (MIUI / HyperOS) devices.
 */
object LockScreenCardManager {
    const val CHANNEL_ID = "vocab_lockscreen_card_v1"
    const val NOTIFICATION_ID = 4401

    fun ensureChannel(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL_ID) == null) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Thẻ từ vựng Màn hình khoá",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Hiển thị từ vựng tiếng Anh im lặng ngay trên Màn hình khoá"
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setSound(null, null)
                enableVibration(false)
                setShowBadge(false)
            }
            nm.createNotificationChannel(channel)
        }
    }

    fun buildNotification(context: Context, word: VocabWord, settings: WidgetSettings): Notification {
        ensureChannel(context)

        val title = buildString {
            append(word.formattedHeadword)
            if (settings.showPhonetic && word.phonetic.isNotBlank()) {
                append("  ")
                append(word.phonetic)
            }
        }

        val bigBody = buildString {
            append(word.meaning)
            if (settings.showDetail && word.detail.isNotBlank()) {
                append("\n")
                append(word.detail)
            }
        }

        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_vocab_notif)
            .setSubText("${word.level.code} · Đổi mỗi ${settings.rotationInterval.title}")
            .setContentTitle(title)
            .setContentText(word.meaning)
            .setStyle(NotificationCompat.BigTextStyle().bigText(bigBody))
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setSilent(true)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .setShowWhen(false)
            .setContentIntent(WidgetUpdater.openAppPendingIntent(context))
            .addAction(
                0,
                "↻ Đổi từ",
                WidgetUpdater.nextWordPendingIntent(context)
            )
            .addAction(
                0,
                if (word.isFavorite) "★ Đã thích" else "☆ Yêu thích",
                WidgetUpdater.toggleFavoritePendingIntent(context, word.id)
            )
            .build()
    }

    fun showOrUpdate(context: Context, word: VocabWord, settings: WidgetSettings) {
        if (!hasNotificationPermission(context)) return
        val notif = buildNotification(context, word, settings)
        runCatching {
            NotificationManagerCompat.from(context).notify(NOTIFICATION_ID, notif)
        }
    }

    fun dismiss(context: Context) {
        runCatching {
            NotificationManagerCompat.from(context).cancel(NOTIFICATION_ID)
        }
    }

    fun hasNotificationPermission(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }
}
