package com.vocabwidget.android.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import com.vocabwidget.android.MainActivity
import com.vocabwidget.android.R
import com.vocabwidget.android.data.VocabRepository

object WidgetUpdater {

    fun updateAll(context: Context) {
        val appContext = context.applicationContext
        val repo = VocabRepository.getInstance(appContext)
        val settings = repo.settings.value
        val word = repo.currentWidgetWord()
        val theme = settings.theme

        val appWidgetManager = AppWidgetManager.getInstance(appContext)

        // 1. Update all 2x2 Small Widgets
        val smallComponent = ComponentName(appContext, VocabSmallWidgetProvider::class.java)
        val smallIds = appWidgetManager.getAppWidgetIds(smallComponent)
        if (smallIds.isNotEmpty()) {
            val smallViews = buildSmallRemoteViews(appContext, word, settings, theme)
            for (id in smallIds) {
                appWidgetManager.updateAppWidget(id, smallViews)
            }
        }

        // 2. Update all 4x2 Medium Widgets
        val mediumComponent = ComponentName(appContext, VocabMediumWidgetProvider::class.java)
        val mediumIds = appWidgetManager.getAppWidgetIds(mediumComponent)
        if (mediumIds.isNotEmpty()) {
            val mediumViews = buildMediumRemoteViews(appContext, word, settings, theme)
            for (id in mediumIds) {
                appWidgetManager.updateAppWidget(id, mediumViews)
            }
        }

        // 3. Update Lock Screen Card (Notification visible on Samsung & Xiaomi Lock Screen)
        if (settings.showLockScreenCard || settings.rotateOnUnlock) {
            LockScreenCardManager.showOrUpdate(appContext, word, settings)
        } else {
            LockScreenCardManager.dismiss(appContext)
        }
    }

    private fun buildSmallRemoteViews(
        context: Context,
        word: com.vocabwidget.android.data.VocabWord,
        settings: com.vocabwidget.android.data.WidgetSettings,
        theme: com.vocabwidget.android.data.WidgetTheme
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_vocab_small)
        views.setInt(R.id.widget_root, "setBackgroundResource", theme.backgroundDrawableRes)

        views.setTextViewText(R.id.tv_level, word.level.code)
        views.setTextViewText(R.id.tv_word, word.word)
        views.setTextColor(R.id.tv_word, theme.wordColorHex.toInt())

        val posPart = if (word.partOfSpeech.isNotBlank()) "(${word.partOfSpeech})" else ""
        val phoneticPart = if (settings.showPhonetic && word.phonetic.isNotBlank()) word.phonetic else ""
        val subline = listOf(posPart, phoneticPart).filter { it.isNotBlank() }.joinToString(" ")
        if (subline.isNotBlank()) {
            views.setViewVisibility(R.id.tv_pos_phonetic, View.VISIBLE)
            views.setTextViewText(R.id.tv_pos_phonetic, subline)
            views.setTextColor(R.id.tv_pos_phonetic, theme.secondaryColorHex.toInt())
        } else {
            views.setViewVisibility(R.id.tv_pos_phonetic, View.GONE)
        }

        views.setTextViewText(R.id.tv_meaning, word.meaning)
        views.setTextColor(R.id.tv_meaning, theme.meaningColorHex.toInt())

        if (settings.showDetail && word.detail.isNotBlank()) {
            views.setViewVisibility(R.id.tv_detail, View.VISIBLE)
            views.setTextViewText(R.id.tv_detail, word.detail)
            views.setTextColor(R.id.tv_detail, theme.detailColorHex.toInt())
        } else {
            views.setViewVisibility(R.id.tv_detail, View.GONE)
        }

        views.setTextColor(R.id.btn_next, theme.wordColorHex.toInt())
        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context))
        views.setOnClickPendingIntent(R.id.btn_next, nextWordPendingIntent(context))
        return views
    }

    private fun buildMediumRemoteViews(
        context: Context,
        word: com.vocabwidget.android.data.VocabWord,
        settings: com.vocabwidget.android.data.WidgetSettings,
        theme: com.vocabwidget.android.data.WidgetTheme
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_vocab_medium)
        views.setInt(R.id.widget_root, "setBackgroundResource", theme.backgroundDrawableRes)

        views.setTextViewText(R.id.tv_level, word.level.code)

        if (settings.showPhonetic && word.phonetic.isNotBlank()) {
            views.setViewVisibility(R.id.tv_phonetic, View.VISIBLE)
            views.setTextViewText(R.id.tv_phonetic, word.phonetic)
            views.setTextColor(R.id.tv_phonetic, theme.secondaryColorHex.toInt())
        } else {
            views.setViewVisibility(R.id.tv_phonetic, View.INVISIBLE)
        }

        views.setTextViewText(R.id.tv_word, word.word)
        views.setTextColor(R.id.tv_word, theme.wordColorHex.toInt())

        if (word.partOfSpeech.isNotBlank()) {
            views.setViewVisibility(R.id.tv_pos, View.VISIBLE)
            views.setTextViewText(R.id.tv_pos, "(${word.partOfSpeech})")
            views.setTextColor(R.id.tv_pos, theme.secondaryColorHex.toInt())
        } else {
            views.setViewVisibility(R.id.tv_pos, View.GONE)
        }

        views.setTextViewText(R.id.tv_meaning, word.meaning)
        views.setTextColor(R.id.tv_meaning, theme.meaningColorHex.toInt())

        if (settings.showDetail && word.detail.isNotBlank()) {
            views.setViewVisibility(R.id.tv_detail, View.VISIBLE)
            views.setTextViewText(R.id.tv_detail, word.detail)
            views.setTextColor(R.id.tv_detail, theme.detailColorHex.toInt())
        } else {
            views.setViewVisibility(R.id.tv_detail, View.GONE)
        }

        views.setTextViewText(R.id.btn_favorite, if (word.isFavorite) "★" else "☆")
        views.setTextColor(
            R.id.btn_favorite,
            if (word.isFavorite) 0xFFFACC3D.toInt() else theme.wordColorHex.toInt()
        )
        views.setTextColor(R.id.btn_next, theme.wordColorHex.toInt())

        views.setOnClickPendingIntent(R.id.widget_root, openAppPendingIntent(context))
        views.setOnClickPendingIntent(R.id.btn_next, nextWordPendingIntent(context))
        views.setOnClickPendingIntent(R.id.btn_favorite, toggleFavoritePendingIntent(context, word.id))
        return views
    }

    fun openAppPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            100,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun nextWordPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, VocabActionReceiver::class.java).apply {
            action = VocabActionReceiver.ACTION_NEXT_WORD
        }
        return PendingIntent.getBroadcast(
            context,
            101,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun toggleFavoritePendingIntent(context: Context, wordId: String): PendingIntent {
        val intent = Intent(context, VocabActionReceiver::class.java).apply {
            action = VocabActionReceiver.ACTION_TOGGLE_FAVORITE
            putExtra(VocabActionReceiver.EXTRA_WORD_ID, wordId)
        }
        return PendingIntent.getBroadcast(
            context,
            102,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
