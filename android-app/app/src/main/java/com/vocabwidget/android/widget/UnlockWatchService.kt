package com.vocabwidget.android.widget

import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.content.ContextCompat
import com.vocabwidget.android.data.VocabRepository

/**
 * Ultra-lightweight service that only runs when the user enables "Đổi từ mỗi lần mở khoá".
 * Listens for Android's ACTION_USER_PRESENT broadcast so vocabulary rotates immediately
 * whenever the Samsung or Xiaomi screen is unlocked.
 */
class UnlockWatchService : Service() {

    private var unlockReceiver: BroadcastReceiver? = null

    override fun onCreate() {
        super.onCreate()
        val repo = VocabRepository.getInstance(this)
        val notif = LockScreenCardManager.buildNotification(
            this,
            repo.currentWidgetWord(),
            repo.settings.value
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                LockScreenCardManager.NOTIFICATION_ID,
                notif,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
            )
        } else {
            startForeground(LockScreenCardManager.NOTIFICATION_ID, notif)
        }

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action == Intent.ACTION_USER_PRESENT) {
                    val r = VocabRepository.getInstance(context)
                    if (r.settings.value.rotateOnUnlock) {
                        r.advanceToNextWord()
                        WidgetUpdater.updateAll(context)
                    }
                }
            }
        }
        ContextCompat.registerReceiver(
            this,
            receiver,
            IntentFilter(Intent.ACTION_USER_PRESENT),
            ContextCompat.RECEIVER_EXPORTED
        )
        unlockReceiver = receiver
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val repo = VocabRepository.getInstance(this)
        if (!repo.settings.value.rotateOnUnlock) {
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    override fun onDestroy() {
        unlockReceiver?.let { runCatching { unregisterReceiver(it) } }
        unlockReceiver = null
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
