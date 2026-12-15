package com.vocabwidget.android.widget

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings

/**
 * Helper tailored for Samsung (One UI) and Xiaomi/Redmi/POCO (MIUI & HyperOS)
 * so background widget rotation and lock screen cards run smoothly without being killed by OEM battery savers.
 */
object OemOptimizationHelper {

    val manufacturerLabel: String
        get() {
            val m = Build.MANUFACTURER.lowercase()
            return when {
                m.contains("samsung") -> "Samsung (One UI)"
                m.contains("xiaomi") || m.contains("redmi") || m.contains("poco") -> "Xiaomi (HyperOS / MIUI)"
                else -> Build.MANUFACTURER.replaceFirstChar { it.uppercase() }
            }
        }

    val isXiaomi: Boolean
        get() {
            val m = Build.MANUFACTURER.lowercase()
            return m.contains("xiaomi") || m.contains("redmi") || m.contains("poco")
        }

    val isSamsung: Boolean
        get() = Build.MANUFACTURER.lowercase().contains("samsung")

    fun openBatterySettings(context: Context) {
        val intents = listOf(
            Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:${context.packageName}")
            }
        )
        launchFirstAvailable(context, intents)
    }

    fun openXiaomiAutostart(context: Context) {
        val intents = listOf(
            Intent().setComponent(
                ComponentName(
                    "com.miui.securitycenter",
                    "com.miui.permcenter.autostart.AutoStartManagementActivity"
                )
            ),
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:${context.packageName}")
            }
        )
        launchFirstAvailable(context, intents)
    }

    fun openAppNotificationSettings(context: Context) {
        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        }
        launchFirstAvailable(
            context,
            listOf(
                intent,
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:${context.packageName}")
                }
            )
        )
    }

    private fun launchFirstAvailable(context: Context, intents: List<Intent>) {
        for (intent in intents) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            val launched = runCatching {
                context.startActivity(intent)
                true
            }.getOrDefault(false)
            if (launched) return
        }
    }
}
