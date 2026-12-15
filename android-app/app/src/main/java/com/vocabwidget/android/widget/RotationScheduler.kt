package com.vocabwidget.android.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import androidx.core.content.ContextCompat
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.vocabwidget.android.data.VocabRepository
import java.util.concurrent.TimeUnit

class VocabRotationWorker(
    appContext: Context,
    params: WorkerParameters
) : CoroutineWorker(appContext, params) {
    override suspend fun doWork(): Result {
        val repo = VocabRepository.getInstance(applicationContext)
        val cfg = repo.settings.value
        val elapsedMs = System.currentTimeMillis() - cfg.lastRotatedAtMillis
        val intervalMs = maxOf(5, cfg.intervalMinutes) * 60_000L
        if (elapsedMs >= intervalMs - 15_000L) {
            repo.advanceToNextWord()
        }
        WidgetUpdater.updateAll(applicationContext)
        RotationScheduler.scheduleNextAlarm(applicationContext)
        return Result.success()
    }
}

/**
 * Dual-reliability scheduler built for Samsung One UI & Xiaomi MIUI/HyperOS:
 * 1. AlarmManager handles accurate intervals (including 5-minute intervals).
 * 2. WorkManager periodic backup survives OEM doze/app-kill cycles.
 * 3. Optional UnlockWatchService handles instant rotation on screen unlock.
 */
object RotationScheduler {
    private const val WORK_NAME = "vocab_timed_rotation_v1"

    fun schedule(context: Context) {
        val appContext = context.applicationContext
        val repo = VocabRepository.getInstance(appContext)
        val cfg = repo.settings.value

        scheduleNextAlarm(appContext)

        val workMinutes = maxOf(15L, cfg.intervalMinutes.toLong())
        val request = PeriodicWorkRequestBuilder<VocabRotationWorker>(workMinutes, TimeUnit.MINUTES)
            .build()
        WorkManager.getInstance(appContext).enqueueUniquePeriodicWork(
            WORK_NAME,
            ExistingPeriodicWorkPolicy.UPDATE,
            request
        )

        syncUnlockService(appContext, cfg.rotateOnUnlock)
    }

    fun scheduleNextAlarm(context: Context) {
        val appContext = context.applicationContext
        val cfg = VocabRepository.getInstance(appContext).settings.value
        val intervalMs = maxOf(5, cfg.intervalMinutes) * 60_000L

        val alarmManager = appContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(appContext, VocabActionReceiver::class.java).apply {
            action = VocabActionReceiver.ACTION_TIMED_ROTATE
        }
        val pi = PendingIntent.getBroadcast(
            appContext,
            200,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val triggerAt = SystemClock.elapsedRealtime() + intervalMs
        runCatching {
            alarmManager.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, triggerAt, pi)
        }
    }

    fun syncUnlockService(context: Context, enabled: Boolean) {
        val serviceIntent = Intent(context, UnlockWatchService::class.java)
        if (enabled && LockScreenCardManager.hasNotificationPermission(context)) {
            runCatching {
                ContextCompat.startForegroundService(context, serviceIntent)
            }
        } else {
            runCatching { context.stopService(serviceIntent) }
        }
    }
}
