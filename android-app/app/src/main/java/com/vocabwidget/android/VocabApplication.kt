package com.vocabwidget.android

import android.app.Application
import com.vocabwidget.android.data.VocabRepository
import com.vocabwidget.android.widget.LockScreenCardManager
import com.vocabwidget.android.widget.RotationScheduler
import com.vocabwidget.android.widget.WidgetUpdater

class VocabApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        LockScreenCardManager.ensureChannel(this)
        val repo = VocabRepository.getInstance(this)
        repo.setWidgetSyncCallback {
            WidgetUpdater.updateAll(this)
            RotationScheduler.schedule(this)
        }
        RotationScheduler.schedule(this)
        WidgetUpdater.updateAll(this)
    }
}
