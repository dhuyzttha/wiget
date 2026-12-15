package com.vocabwidget.android

import android.app.Application
import android.net.Uri
import android.speech.tts.TextToSpeech
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.vocabwidget.android.data.CEFRLevel
import com.vocabwidget.android.data.OnlineVocabService
import com.vocabwidget.android.data.VocabParser
import com.vocabwidget.android.data.VocabRepository
import com.vocabwidget.android.data.VocabWord
import com.vocabwidget.android.data.WidgetSettings
import com.vocabwidget.android.widget.RotationScheduler
import com.vocabwidget.android.widget.WidgetUpdater
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.util.Locale

data class VocabUiState(
    val words: List<VocabWord> = emptyList(),
    val settings: WidgetSettings = WidgetSettings(),
    val levelCounts: Map<CEFRLevel, Int> = emptyMap(),
    val activePoolCount: Int = 0,
    val currentWidgetWord: VocabWord = VocabRepository.PLACEHOLDER_WORD
)

data class OnlineFetchProgress(
    val isLoading: Boolean = false,
    val completed: Int = 0,
    val total: Int = 0,
    val currentWord: String = "",
    val error: String? = null
)

class VocabViewModel(application: Application) : AndroidViewModel(application) {

    private val repo = VocabRepository.getInstance(application)
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    val uiState: StateFlow<VocabUiState> = combine(repo.words, repo.settings) { words, settings ->
        val counts = HashMap<CEFRLevel, Int>(CEFRLevel.entries.size)
        for (w in words) {
            counts[w.level] = (counts[w.level] ?: 0) + 1
        }
        val activeCount = repo.exactFilteredWords(words, settings).size
        val currentWord = repo.currentWidgetWord(words, settings)
        VocabUiState(
            words = words,
            settings = settings,
            levelCounts = counts,
            activePoolCount = activeCount,
            currentWidgetWord = currentWord
        )
    }
        .flowOn(Dispatchers.Default)
        .stateIn(
            scope = viewModelScope,
            started = SharingStarted.WhileSubscribed(5000),
            initialValue = VocabUiState(
                words = repo.words.value,
                settings = repo.settings.value,
                currentWidgetWord = repo.currentWidgetWord()
            )
        )

    private val _onlineProgress = MutableStateFlow(OnlineFetchProgress())
    val onlineProgress: StateFlow<OnlineFetchProgress> = _onlineProgress.asStateFlow()

    private val _lookedUpWord = MutableStateFlow<VocabWord?>(null)
    val lookedUpWord: StateFlow<VocabWord?> = _lookedUpWord.asStateFlow()

    private val _isLookingUp = MutableStateFlow(false)
    val isLookingUp: StateFlow<Boolean> = _isLookingUp.asStateFlow()

    private val _messages = MutableSharedFlow<String>(extraBufferCapacity = 4)
    val messages = _messages.asSharedFlow()

    init {
        tts = TextToSpeech(application) { status ->
            if (status == TextToSpeech.SUCCESS) {
                tts?.language = Locale.US
                tts?.setSpeechRate(0.92f)
                ttsReady = true
            }
        }
    }

    fun speak(word: String) {
        if (ttsReady && word.isNotBlank()) {
            tts?.speak(word, TextToSpeech.QUEUE_FLUSH, null, "vocab_tts")
        }
    }

    fun bundledCount(level: CEFRLevel): Int = repo.getBundledCEFRWords(level).size

    fun importCuratedPack(level: CEFRLevel) {
        viewModelScope.launch(Dispatchers.Default) {
            val pack = repo.getBundledCEFRWords(level)
            val res = repo.upsertWords(pack)
            emitUpsertToast(res.addedCount, res.duplicateCount)
        }
    }

    fun addParsedWords(words: List<VocabWord>) {
        if (words.isEmpty() || _onlineProgress.value.isLoading) return
        viewModelScope.launch {
            val needCount = words.count { it.phonetic.isBlank() || it.detail.isBlank() }
            val finalWords = if (needCount > 0) {
                _onlineProgress.value = OnlineFetchProgress(
                    isLoading = true,
                    completed = 0,
                    total = needCount,
                    currentWord = "Đang bổ sung phiên âm & cách dùng..."
                )
                val enriched = OnlineVocabService.enrichMissingPhoneticsAndUsage(words) { done, total, current ->
                    _onlineProgress.value = OnlineFetchProgress(
                        isLoading = true,
                        completed = done,
                        total = total,
                        currentWord = current
                    )
                }
                _onlineProgress.value = OnlineFetchProgress(isLoading = false)
                enriched
            } else {
                words
            }
            val res = withContext(Dispatchers.Default) { repo.upsertWords(finalWords) }
            emitUpsertToast(res.addedCount, res.duplicateCount)
        }
    }

    fun enrichExistingLibrary() {
        if (_onlineProgress.value.isLoading) return
        viewModelScope.launch {
            val current = repo.words.value
            val missing = current.filter { it.phonetic.isBlank() || it.detail.isBlank() }
            if (missing.isEmpty()) {
                _messages.tryEmit("Tất cả từ trong kho đều đã có đủ phiên âm & cách dùng")
                return@launch
            }
            _onlineProgress.value = OnlineFetchProgress(isLoading = true, completed = 0, total = missing.size)
            val enriched = OnlineVocabService.enrichMissingPhoneticsAndUsage(missing) { done, total, word ->
                _onlineProgress.value = OnlineFetchProgress(
                    isLoading = true,
                    completed = done,
                    total = total,
                    currentWord = word
                )
            }
            _onlineProgress.value = OnlineFetchProgress(isLoading = false)
            var updatedCount = 0
            for (item in enriched) {
                val orig = missing.firstOrNull { it.id == item.id }
                if (orig != null && orig != item) {
                    repo.updateWord(item)
                    updatedCount++
                }
            }
            _messages.tryEmit(
                if (updatedCount > 0) "Đã bổ sung phiên âm & cách dùng cho $updatedCount từ"
                else "Không tìm thêm được phiên âm mới (hãy kiểm tra mạng)"
            )
        }
    }

    fun fetchOnlineWords(level: CEFRLevel, count: Int) {
        if (_onlineProgress.value.isLoading) return
        viewModelScope.launch {
            _onlineProgress.value = OnlineFetchProgress(isLoading = true, completed = 0, total = count)
            val existingKeys = repo.words.value.mapTo(HashSet()) { it.normalizedKey }
            try {
                val loaded = OnlineVocabService.fetchOnlineBatch(
                    level = level,
                    count = count,
                    existingKeys = existingKeys
                ) { done, total, current ->
                    _onlineProgress.value = OnlineFetchProgress(
                        isLoading = true,
                        completed = done,
                        total = total,
                        currentWord = current
                    )
                }

                if (loaded.isEmpty()) {
                    _onlineProgress.value = OnlineFetchProgress(
                        isLoading = false,
                        error = "Không tải được từ mới. Hãy kiểm tra kết nối mạng."
                    )
                } else {
                    val res = withContext(Dispatchers.Default) { repo.upsertWords(loaded) }
                    _onlineProgress.value = OnlineFetchProgress(isLoading = false)
                    emitUpsertToast(res.addedCount, res.duplicateCount)
                }
            } catch (e: Exception) {
                _onlineProgress.value = OnlineFetchProgress(
                    isLoading = false,
                    error = e.message ?: "Lỗi kết nối mạng."
                )
            }
        }
    }

    fun lookupSingleWord(query: String, level: CEFRLevel) {
        val trimmed = query.trim()
        if (trimmed.isEmpty() || _isLookingUp.value) return
        viewModelScope.launch {
            _isLookingUp.value = true
            _lookedUpWord.value = null
            val result = OnlineVocabService.lookupWordOnline(trimmed, level = level)
            _lookedUpWord.value = result
            if (result == null) {
                _messages.tryEmit("Không tìm thấy từ \"$trimmed\"")
            }
            _isLookingUp.value = false
        }
    }

    fun clearLookedUpWord() {
        _lookedUpWord.value = null
    }

    fun importFromUri(uri: Uri, level: CEFRLevel) {
        viewModelScope.launch(Dispatchers.IO) {
            val content = runCatching {
                getApplication<Application>().contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use {
                    it.readText()
                }
            }.getOrNull()

            if (content.isNullOrBlank()) {
                _messages.tryEmit("Không đọc được file .txt này")
                return@launch
            }

            val parsed = VocabParser.parse(content, level)
            if (parsed.words.isEmpty()) {
                _messages.tryEmit("Không thấy dòng hợp lệ dạng: Từ vựng (loại từ) : nghĩa")
                return@launch
            }
            val existingKeys = repo.words.value.mapTo(HashSet()) { it.normalizedKey }
            val uniqueIncoming = parsed.words.filter { it.normalizedKey !in existingKeys }
            val enriched = if (uniqueIncoming.any { it.phonetic.isBlank() || it.detail.isBlank() }) {
                _onlineProgress.value = OnlineFetchProgress(isLoading = true, completed = 0, total = uniqueIncoming.size)
                val out = OnlineVocabService.enrichMissingPhoneticsAndUsage(uniqueIncoming) { done, total, w ->
                    _onlineProgress.value = OnlineFetchProgress(isLoading = true, completed = done, total = total, currentWord = w)
                }
                _onlineProgress.value = OnlineFetchProgress(isLoading = false)
                out
            } else uniqueIncoming
            val res = repo.upsertWords(if (enriched.isNotEmpty()) enriched else parsed.words)
            emitUpsertToast(res.addedCount, res.duplicateCount)
        }
    }

    fun importFromUrl(url: String, level: CEFRLevel) {
        viewModelScope.launch {
            try {
                val parsed = OnlineVocabService.fetchFromTxtUrl(url, level)
                if (parsed.words.isEmpty()) {
                    _messages.tryEmit("Link không có dòng đúng định dạng")
                } else {
                    addParsedWords(parsed.words)
                }
            } catch (e: Exception) {
                _messages.tryEmit(e.message ?: "Lỗi tải file từ đường link")
            }
        }
    }

    fun exportToUri(uri: Uri) {
        viewModelScope.launch(Dispatchers.IO) {
            val text = VocabParser.exportToTxt(repo.words.value)
            val ok = runCatching {
                getApplication<Application>().contentResolver.openOutputStream(uri)?.bufferedWriter(Charsets.UTF_8)?.use {
                    it.write(text)
                }
                true
            }.getOrDefault(false)
            _messages.tryEmit(if (ok) "Đã xuất ${repo.words.value.size} từ ra file .txt" else "Không thể lưu file")
        }
    }

    fun nextWordNow() {
        val next = repo.advanceToNextWord()
        _messages.tryEmit("Đã đổi sang: ${next.word}")
    }

    fun pinWordToWidget(word: VocabWord) {
        repo.pinWordToWidget(word.id)
        _messages.tryEmit("Đã đưa \"${word.word}\" lên Widget")
    }

    fun updateWord(word: VocabWord) {
        repo.updateWord(word)
        _messages.tryEmit("Đã lưu \"${word.word}\"")
    }

    fun deleteWord(wordId: String) {
        repo.deleteWord(wordId)
    }

    fun toggleFavorite(wordId: String) {
        repo.toggleFavorite(wordId)
    }

    fun toggleMastered(wordId: String) {
        repo.toggleMastered(wordId)
    }

    fun toggleLevelSelection(level: CEFRLevel) {
        val current = repo.settings.value.selectedLevels
        if (level in current && current.size <= 1) {
            _messages.tryEmit("Cần chọn ít nhất 1 loại từ")
            return
        }
        repo.updateSettings { s ->
            val updated = if (level in s.selectedLevels) {
                s.selectedLevels - level
            } else {
                s.selectedLevels + level
            }
            s.copy(selectedLevels = updated)
        }
    }

    fun updateSettings(transform: (WidgetSettings) -> WidgetSettings) {
        repo.updateSettings(transform)
    }

    fun removeDuplicatesNow() {
        viewModelScope.launch(Dispatchers.Default) {
            val removed = repo.removeDuplicatesNow()
            _messages.tryEmit(
                if (removed > 0) "Đã xoá $removed từ bị trùng lặp"
                else "Kho từ hoàn toàn sạch, không có từ trùng"
            )
        }
    }

    fun clearAllWords() {
        repo.clearAllWords()
        _messages.tryEmit("Đã xoá toàn bộ từ vựng")
    }

    fun refreshWidgetsNow() {
        val ctx = getApplication<Application>()
        WidgetUpdater.updateAll(ctx)
        RotationScheduler.schedule(ctx)
        _messages.tryEmit("Đã làm mới Widget & Màn hình khoá")
    }

    private fun emitUpsertToast(added: Int, duplicates: Int) {
        val msg = when {
            added > 0 && duplicates > 0 -> "Đã thêm $added từ mới (bỏ $duplicates từ trùng)"
            added > 0 -> "Đã thêm $added từ & cập nhật Widget"
            else -> "Các từ này đã tồn tại (đã tự động lọc trùng)"
        }
        _messages.tryEmit(msg)
    }

    override fun onCleared() {
        tts?.stop()
        tts?.shutdown()
        super.onCleared()
    }
}
