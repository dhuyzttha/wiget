package com.vocabwidget.android.widget

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.vocabwidget.android.data.VocabRepository

class VocabActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val repo = VocabRepository.getInstance(context)
        when (intent.action) {
            ACTION_NEXT_WORD, ACTION_TIMED_ROTATE -> {
                repo.advanceToNextWord()
                WidgetUpdater.updateAll(context)
                if (intent.action == ACTION_TIMED_ROTATE) {
                    RotationScheduler.scheduleNextAlarm(context)
                }
            }
            ACTION_TOGGLE_FAVORITE -> {
                val wordId = intent.getStringExtra(EXTRA_WORD_ID) ?: repo.currentWidgetWord().id
                repo.toggleFavorite(wordId)
                WidgetUpdater.updateAll(context)
            }
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                RotationScheduler.schedule(context)
                WidgetUpdater.updateAll(context)
            }
        }
    }

    companion object {
        const val ACTION_NEXT_WORD = "com.vocabwidget.android.ACTION_NEXT_WORD"
        const val ACTION_TOGGLE_FAVORITE = "com.vocabwidget.android.ACTION_TOGGLE_FAVORITE"
        const val ACTION_TIMED_ROTATE = "com.vocabwidget.android.ACTION_TIMED_ROTATE"
        const val EXTRA_WORD_ID = "extra_word_id"
    }
}
