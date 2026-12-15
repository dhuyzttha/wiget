package com.vocabwidget.android.data

import androidx.annotation.DrawableRes
import com.vocabwidget.android.R
import kotlinx.serialization.Serializable
import java.util.UUID

@Serializable
enum class CEFRLevel(
    val code: String,
    val displayTitle: String,
    val badgeColorHex: Long
) {
    B1("B1", "B1 · Trung cấp", 0xFF33B88F),
    B2("B2", "B2 · Trên trung cấp", 0xFF4094F5),
    C1("C1", "C1 · Cao cấp", 0xFFAD6BF5),
    C2("C2", "C2 · Thành thạo", 0xFFF5C238),
    CUSTOM("Tự nhập", "Tự nhập", 0xFFF28552);

    companion object {
        val onlineLevels: List<CEFRLevel> = listOf(B1, B2, C1, C2)

        fun fromRaw(raw: String): CEFRLevel {
            return when (raw.trim().uppercase()) {
                "B1" -> B1
                "B2" -> B2
                "C1" -> C1
                "C2" -> C2
                else -> CUSTOM
            }
        }
    }
}

@Serializable
data class VocabWord(
    val id: String = UUID.randomUUID().toString(),
    val word: String,
    val partOfSpeech: String = "",
    val meaning: String,
    val detail: String = "",
    val phonetic: String = "",
    val level: CEFRLevel = CEFRLevel.CUSTOM,
    val isFavorite: Boolean = false,
    val isMastered: Boolean = false,
    val createdAtMillis: Long = System.currentTimeMillis()
) {
    val normalizedKey: String
        get() = word.trim().lowercase().replace(Regex("\\s+"), " ")

    val formattedHeadword: String
        get() {
            val cleanedPos = partOfSpeech.trim().trim('(', ')', ' ')
            return if (cleanedPos.isEmpty()) word else "$word ($cleanedPos)"
        }
}

enum class RotationInterval(val minutes: Int, val title: String) {
    MIN_5(5, "5 phút"),
    MIN_15(15, "15 phút"),
    MIN_30(30, "30 phút"),
    HOUR_1(60, "1 giờ"),
    HOUR_2(120, "2 giờ"),
    HOUR_4(240, "4 giờ"),
    HOUR_6(360, "6 giờ"),
    HOUR_12(720, "12 giờ"),
    DAY_1(1440, "Mỗi ngày (24h)");

    companion object {
        fun fromMinutes(min: Int): RotationInterval =
            entries.firstOrNull { it.minutes == min } ?: MIN_30
    }
}

@Serializable
enum class RotationOrder(val title: String) {
    RANDOM("Ngẫu nhiên"),
    SEQUENTIAL("Tuần tự")
}

@Serializable
enum class WidgetTheme(
    val title: String,
    @DrawableRes val backgroundDrawableRes: Int,
    val bgStartHex: Long,
    val bgEndHex: Long,
    val wordColorHex: Long,
    val meaningColorHex: Long,
    val detailColorHex: Long,
    val secondaryColorHex: Long,
    val isLight: Boolean = false
) {
    MIDNIGHT_GOLD(
        title = "Đêm vàng",
        backgroundDrawableRes = R.drawable.bg_widget_midnight_gold,
        bgStartHex = 0xFF0F1424,
        bgEndHex = 0xFF1C243D,
        wordColorHex = 0xFFFFFFFF,
        meaningColorHex = 0xFFFACC3D,
        detailColorHex = 0xD1FFFFFF,
        secondaryColorHex = 0x99FFFFFF
    ),
    SLATE_GLASS(
        title = "Xám kính",
        backgroundDrawableRes = R.drawable.bg_widget_slate_glass,
        bgStartHex = 0xFF23262E,
        bgEndHex = 0xFF333845,
        wordColorHex = 0xFFFFFFFF,
        meaningColorHex = 0xFF85D1FF,
        detailColorHex = 0xD1FFFFFF,
        secondaryColorHex = 0x99FFFFFF
    ),
    OCEAN_BLUE(
        title = "Đại dương",
        backgroundDrawableRes = R.drawable.bg_widget_ocean_blue,
        bgStartHex = 0xFF0D2445,
        bgEndHex = 0xFF144270,
        wordColorHex = 0xFFFFFFFF,
        meaningColorHex = 0xFF7AE0FA,
        detailColorHex = 0xD1FFFFFF,
        secondaryColorHex = 0x99FFFFFF
    ),
    EMERALD_DARK(
        title = "Lục bảo",
        backgroundDrawableRes = R.drawable.bg_widget_emerald_dark,
        bgStartHex = 0xFF0D2E29,
        bgEndHex = 0xFF12473D,
        wordColorHex = 0xFFFFFFFF,
        meaningColorHex = 0xFF70F2B8,
        detailColorHex = 0xD1FFFFFF,
        secondaryColorHex = 0x99FFFFFF
    ),
    PURE_LIGHT(
        title = "Sáng tối giản",
        backgroundDrawableRes = R.drawable.bg_widget_pure_light,
        bgStartHex = 0xFFF7F8FA,
        bgEndHex = 0xFFEBEDF5,
        wordColorHex = 0xFF141A29,
        meaningColorHex = 0xFFCC7A0A,
        detailColorHex = 0xFF474F61,
        secondaryColorHex = 0xFF737A8C,
        isLight = true
    )
}

@Serializable
data class WidgetSettings(
    val intervalMinutes: Int = RotationInterval.MIN_30.minutes,
    val rotationOrder: RotationOrder = RotationOrder.RANDOM,
    val selectedLevels: List<CEFRLevel> = CEFRLevel.entries.toList(),
    val onlyUnmastered: Boolean = true,
    val onlyFavorites: Boolean = false,
    val theme: WidgetTheme = WidgetTheme.MIDNIGHT_GOLD,
    val rotateOnUnlock: Boolean = false,
    val showLockScreenCard: Boolean = true,
    val showPhonetic: Boolean = true,
    val showDetail: Boolean = true,
    val currentWordId: String? = null,
    val manualSeed: Int = 0,
    val lastRotatedAtMillis: Long = System.currentTimeMillis()
) {
    val rotationInterval: RotationInterval
        get() = RotationInterval.fromMinutes(intervalMinutes)

    val selectedLevelsSummary: String
        get() {
            val active = if (selectedLevels.isEmpty()) CEFRLevel.entries else selectedLevels
            if (active.size == CEFRLevel.entries.size) return "Tất cả cấp độ"
            return CEFRLevel.entries.filter { it in active }.joinToString(", ") { it.code }
        }
}

@Serializable
data class BundledVocabRecord(
    val word: String,
    val partOfSpeech: String = "",
    val phonetic: String = "",
    val meaning: String,
    val detail: String = "",
    val level: String = "B2"
)
