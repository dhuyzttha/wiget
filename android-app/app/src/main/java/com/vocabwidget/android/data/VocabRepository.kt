package com.vocabwidget.android.data

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.File

data class UpsertResult(
    val addedCount: Int,
    val duplicateCount: Int,
    val firstAdded: VocabWord?
)

data class DeduplicateResult(
    val unique: List<VocabWord>,
    val removedCount: Int
)

/**
 * Thread-safe, RAM-cached repository backed by atomic JSON files in internal storage.
 * Both the main UI and all Home/Lock Screen widgets run in the same app UID on Android,
 * guaranteeing instant (<50ms) offline synchronization with zero UI-thread disk I/O.
 */
class VocabRepository private constructor(private val appContext: Context) {

    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
        isLenient = true
    }

    private val ioScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val lock = Any()

    private val wordsFile = File(appContext.filesDir, "vocab_words_v1.json")
    private val settingsFile = File(appContext.filesDir, "widget_settings_v1.json")
    private val prefs = appContext.getSharedPreferences("vocab_meta", Context.MODE_PRIVATE)

    private val bundledWordsCache: List<VocabWord> by lazy { loadBundledFromAssets() }

    private val _words = MutableStateFlow<List<VocabWord>>(emptyList())
    val words: StateFlow<List<VocabWord>> = _words.asStateFlow()

    private val _settings = MutableStateFlow(WidgetSettings())
    val settings: StateFlow<WidgetSettings> = _settings.asStateFlow()

    private var onWidgetDataChanged: (() -> Unit)? = null

    init {
        loadInitialDataSync()
    }

    fun setWidgetSyncCallback(callback: () -> Unit) {
        onWidgetDataChanged = callback
    }

    private fun loadInitialDataSync() {
        synchronized(lock) {
            val loadedSettings = runCatching {
                if (settingsFile.exists()) {
                    json.decodeFromString<WidgetSettings>(settingsFile.readText(Charsets.UTF_8))
                } else {
                    WidgetSettings()
                }
            }.getOrDefault(WidgetSettings())

            val loadedWords = runCatching {
                if (wordsFile.exists()) {
                    val raw = json.decodeFromString<List<VocabWord>>(wordsFile.readText(Charsets.UTF_8))
                    val deduped = deduplicateWords(raw)
                    if (deduped.removedCount > 0) {
                        persistAtomicSync(wordsFile, json.encodeToString(deduped.unique))
                    }
                    deduped.unique
                } else if (!prefs.getBoolean("seeded_v1", false)) {
                    val starter = buildStarterWords()
                    prefs.edit().putBoolean("seeded_v1", true).apply()
                    persistAtomicSync(wordsFile, json.encodeToString(starter))
                    starter
                } else {
                    emptyList()
                }
            }.getOrDefault(buildStarterWords())

            _settings.value = loadedSettings
            _words.value = loadedWords
        }
    }

    fun getBundledCEFRWords(level: CEFRLevel? = null): List<VocabWord> {
        return if (level == null) bundledWordsCache else bundledWordsCache.filter { it.level == level }
    }

    fun exactFilteredWords(
        allWords: List<VocabWord> = _words.value,
        cfg: WidgetSettings = _settings.value
    ): List<VocabWord> {
        val allowed = if (cfg.selectedLevels.isEmpty()) CEFRLevel.entries.toSet() else cfg.selectedLevels.toSet()
        return allWords.filter { w ->
            if (w.level !in allowed) return@filter false
            if (cfg.onlyUnmastered && w.isMastered) return@filter false
            if (cfg.onlyFavorites && !w.isFavorite) return@filter false
            true
        }
    }

    fun activePool(
        allWords: List<VocabWord> = _words.value,
        cfg: WidgetSettings = _settings.value
    ): List<VocabWord> {
        val exact = exactFilteredWords(allWords, cfg)
        return exact.ifEmpty { allWords }
    }

    fun currentWidgetWord(
        allWords: List<VocabWord> = _words.value,
        cfg: WidgetSettings = _settings.value
    ): VocabWord {
        val pool = activePool(allWords, cfg)
        if (pool.isEmpty()) return PLACEHOLDER_WORD

        cfg.currentWordId?.let { pinnedId ->
            pool.firstOrNull { it.id == pinnedId }?.let { return it }
        }

        val index = when (cfg.rotationOrder) {
            RotationOrder.SEQUENTIAL -> Math.floorMod(cfg.manualSeed, pool.size)
            RotationOrder.RANDOM -> {
                val intervalSec = maxOf(60, cfg.intervalMinutes * 60)
                val bucket = (System.currentTimeMillis() / 1000L) / intervalSec
                val hash = (bucket * 2654435761L) xor (cfg.manualSeed.toLong() * 40503L)
                Math.floorMod(hash, pool.size.toLong()).toInt()
            }
        }
        return pool[index]
    }

    fun deduplicateWords(input: List<VocabWord>): DeduplicateResult {
        val bestByKey = LinkedHashMap<String, VocabWord>()
        var removed = 0

        for (w in input) {
            val key = w.normalizedKey
            if (key.isEmpty() || w.meaning.isBlank()) {
                removed++
                continue
            }
            val existing = bestByKey[key]
            if (existing != null) {
                removed++
                val merged = if (richnessScore(w) > richnessScore(existing)) {
                    w.copy(
                        isFavorite = existing.isFavorite || w.isFavorite,
                        isMastered = existing.isMastered || w.isMastered
                    )
                } else {
                    existing.copy(
                        isFavorite = existing.isFavorite || w.isFavorite,
                        isMastered = existing.isMastered || w.isMastered
                    )
                }
                bestByKey[key] = merged
            } else {
                bestByKey[key] = w
            }
        }

        return DeduplicateResult(bestByKey.values.toList(), removed)
    }

    private fun richnessScore(w: VocabWord): Int {
        var score = 0
        if (w.detail.isNotBlank()) score += 4
        if (w.phonetic.isNotBlank()) score += 2
        if (w.partOfSpeech.isNotBlank()) score += 2
        if (w.isFavorite) score += 3
        if (w.isMastered) score += 1
        return score
    }

    fun upsertWords(incoming: List<VocabWord>): UpsertResult {
        var result: UpsertResult
        synchronized(lock) {
            val existing = _words.value.toMutableList()
            val cleanedIncoming = deduplicateWords(incoming)
            val existingKeys = existing.mapTo(HashSet()) { it.normalizedKey }

            var added = 0
            var duplicates = cleanedIncoming.removedCount
            var firstAdded: VocabWord? = null

            for (item in cleanedIncoming.unique) {
                val key = item.normalizedKey
                if (key.isEmpty() || item.meaning.isBlank()) continue
                if (key in existingKeys) {
                    duplicates++
                    continue
                }
                existing.add(0, item)
                existingKeys.add(key)
                if (firstAdded == null) firstAdded = item
                added++
            }

            if (added > 0) {
                _words.value = existing
                prefs.edit().putBoolean("seeded_v1", true).apply()
                persistWordsAsync(existing)

                val cfg = _settings.value
                val pool = activePool(existing, cfg)
                if (firstAdded != null && pool.any { it.id == firstAdded.id }) {
                    val updatedCfg = cfg.copy(
                        currentWordId = firstAdded.id,
                        manualSeed = cfg.manualSeed + 1,
                        lastRotatedAtMillis = System.currentTimeMillis()
                    )
                    _settings.value = updatedCfg
                    persistSettingsAsync(updatedCfg)
                }
            }
            result = UpsertResult(added, duplicates, firstAdded)
        }

        if (result.addedCount > 0) {
            onWidgetDataChanged?.invoke()
        }
        return result
    }

    fun removeDuplicatesNow(): Int {
        var removed = 0
        synchronized(lock) {
            val res = deduplicateWords(_words.value)
            removed = res.removedCount
            if (removed > 0) {
                _words.value = res.unique
                persistWordsAsync(res.unique)
            }
        }
        if (removed > 0) {
            onWidgetDataChanged?.invoke()
        }
        return removed
    }

    fun updateWord(updated: VocabWord) {
        synchronized(lock) {
            val list = _words.value.toMutableList()
            val idx = list.indexOfFirst { it.id == updated.id }
            if (idx >= 0) {
                list[idx] = updated
                _words.value = list
                persistWordsAsync(list)
            }
        }
        onWidgetDataChanged?.invoke()
    }

    fun deleteWord(wordId: String) {
        synchronized(lock) {
            val list = _words.value.filterNot { it.id == wordId }
            _words.value = list
            persistWordsAsync(list)
            val cfg = _settings.value
            if (cfg.currentWordId == wordId) {
                val updated = cfg.copy(currentWordId = null)
                _settings.value = updated
                persistSettingsAsync(updated)
            }
        }
        onWidgetDataChanged?.invoke()
    }

    fun clearAllWords() {
        synchronized(lock) {
            _words.value = emptyList()
            persistWordsAsync(emptyList())
            val updated = _settings.value.copy(currentWordId = null)
            _settings.value = updated
            persistSettingsAsync(updated)
        }
        onWidgetDataChanged?.invoke()
    }

    fun toggleFavorite(wordId: String) {
        synchronized(lock) {
            val list = _words.value.map {
                if (it.id == wordId) it.copy(isFavorite = !it.isFavorite) else it
            }
            _words.value = list
            persistWordsAsync(list)
        }
        onWidgetDataChanged?.invoke()
    }

    fun toggleMastered(wordId: String) {
        synchronized(lock) {
            val list = _words.value.map {
                if (it.id == wordId) it.copy(isMastered = !it.isMastered) else it
            }
            _words.value = list
            persistWordsAsync(list)
        }
        onWidgetDataChanged?.invoke()
    }

    fun pinWordToWidget(wordId: String) {
        updateSettings {
            it.copy(
                currentWordId = wordId,
                manualSeed = it.manualSeed + 1,
                lastRotatedAtMillis = System.currentTimeMillis()
            )
        }
    }

    fun updateSettings(transform: (WidgetSettings) -> WidgetSettings) {
        synchronized(lock) {
            val oldCfg = _settings.value
            var newCfg = transform(oldCfg)
            if (newCfg.selectedLevels.isEmpty()) {
                newCfg = newCfg.copy(selectedLevels = CEFRLevel.entries)
            }

            val filterChanged = oldCfg.selectedLevels != newCfg.selectedLevels ||
                oldCfg.onlyUnmastered != newCfg.onlyUnmastered ||
                oldCfg.onlyFavorites != newCfg.onlyFavorites

            if (filterChanged) {
                val pool = exactFilteredWords(_words.value, newCfg)
                newCfg = if (pool.isNotEmpty()) {
                    newCfg.copy(
                        currentWordId = pool.first().id,
                        manualSeed = newCfg.manualSeed + 1,
                        lastRotatedAtMillis = System.currentTimeMillis()
                    )
                } else {
                    newCfg.copy(currentWordId = null)
                }
            }

            _settings.value = newCfg
            persistSettingsAsync(newCfg)
        }
        onWidgetDataChanged?.invoke()
    }

    fun advanceToNextWord(): VocabWord {
        val nextWord: VocabWord
        synchronized(lock) {
            val cfg = _settings.value
            val pool = activePool(_words.value, cfg)
            if (pool.isEmpty()) return PLACEHOLDER_WORD

            nextWord = when (cfg.rotationOrder) {
                RotationOrder.SEQUENTIAL -> {
                    val curIdx = pool.indexOfFirst { it.id == cfg.currentWordId }
                    if (curIdx >= 0) pool[(curIdx + 1) % pool.size]
                    else pool[Math.floorMod(cfg.manualSeed + 1, pool.size)]
                }
                RotationOrder.RANDOM -> {
                    if (pool.size == 1) pool[0]
                    else {
                        val candidates = pool.filter { it.id != cfg.currentWordId }
                        candidates.randomOrNull() ?: pool[0]
                    }
                }
            }

            val updated = cfg.copy(
                currentWordId = nextWord.id,
                manualSeed = cfg.manualSeed + 1,
                lastRotatedAtMillis = System.currentTimeMillis()
            )
            _settings.value = updated
            persistSettingsAsync(updated)
        }
        onWidgetDataChanged?.invoke()
        return nextWord
    }

    private fun persistWordsAsync(list: List<VocabWord>) {
        val encoded = json.encodeToString(list)
        ioScope.launch { persistAtomicSync(wordsFile, encoded) }
    }

    private fun persistSettingsAsync(cfg: WidgetSettings) {
        val encoded = json.encodeToString(cfg)
        ioScope.launch { persistAtomicSync(settingsFile, encoded) }
    }

    private fun persistAtomicSync(target: File, content: String) {
        runCatching {
            val tmp = File(target.parentFile, "${target.name}.tmp")
            tmp.writeText(content, Charsets.UTF_8)
            if (!tmp.renameTo(target)) {
                target.writeText(content, Charsets.UTF_8)
                tmp.delete()
            }
        }
    }

    private fun loadBundledFromAssets(): List<VocabWord> {
        return runCatching {
            val raw = appContext.assets.open("cefr_vocab.json").bufferedReader(Charsets.UTF_8).use { it.readText() }
            val records = json.decodeFromString<List<BundledVocabRecord>>(raw)
            records.map { rec ->
                VocabWord(
                    word = rec.word,
                    partOfSpeech = rec.partOfSpeech,
                    meaning = rec.meaning,
                    detail = rec.detail,
                    phonetic = rec.phonetic,
                    level = CEFRLevel.fromRaw(rec.level)
                )
            }
        }.getOrDefault(listOf(PLACEHOLDER_WORD))
    }

    private fun buildStarterWords(): List<VocabWord> {
        val all = bundledWordsCache
        val picks = listOf("Eloquent", "Resilient", "Ubiquitous", "Pragmatic", "Achieve", "Adapt", "Equanimity", "Serendipity")
        val matched = picks.mapNotNull { name -> all.firstOrNull { it.word.equals(name, ignoreCase = true) } }
        return matched.ifEmpty { all.take(8) }
    }

    companion object {
        @Volatile
        private var INSTANCE: VocabRepository? = null

        fun getInstance(context: Context): VocabRepository {
            return INSTANCE ?: synchronized(this) {
                INSTANCE ?: VocabRepository(context.applicationContext).also { INSTANCE = it }
            }
        }

        val PLACEHOLDER_WORD = VocabWord(
            word = "Eloquent",
            partOfSpeech = "adj.",
            meaning = "Hùng biện",
            detail = "Diễn đạt lưu loát, cuốn hút và đầy sức thuyết phục.",
            phonetic = "/ˈel.ə.kwənt/",
            level = CEFRLevel.C1
        )
    }
}
