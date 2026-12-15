package com.vocabwidget.android.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

class VocabMediumWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        WidgetUpdater.updateAll(context)
        RotationScheduler.schedule(context)
    }

    override fun onEnabled(context: Context) {
        RotationScheduler.schedule(context)
    }
}
