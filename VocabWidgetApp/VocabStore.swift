import AVFoundation
import Foundation
import SwiftUI
import WidgetKit

@MainActor
final class VocabStore: ObservableObject {
    @Published var words: [VocabWord] = []
    @Published var settings: WidgetSettings = WidgetSettings()
    @Published private(set) var levelCounts: [CEFRLevel: Int] = [:]
    @Published private(set) var activePoolCount: Int = 0
    @Published private(set) var currentWidgetWord: VocabWord = VocabStorage.placeholderWord
    @Published private(set) var syncStatus: SyncChannelStatus = .syncing
    @Published var highlightedWordID: UUID?
    @Published var toastMessage: String?

    private let speechSynthesizer = AVSpeechSynthesizer()
    private var cloudSyncTask: Task<Void, Never>?

    init() {
        reloadFromStorage()
        scheduleCloudSync(immediate: true)
    }

    func count(for level: CEFRLevel) -> Int {
        levelCounts[level] ?? 0
    }

    private func recomputeCaches() {
        var counts: [CEFRLevel: Int] = [:]
        for w in words {
            counts[w.level, default: 0] += 1
        }
        levelCounts = counts

        let exactPool = VocabStorage.shared.exactFilteredWords(from: words, settings: settings)
        activePoolCount = exactPool.count
        currentWidgetWord = VocabStorage.shared.word(forSlot: 0, settings: settings, words: words)
        syncStatus = VocabStorage.shared.syncStatus
    }

    func reloadFromStorage() {
        words = VocabStorage.shared.loadWords()
        settings = VocabStorage.shared.loadSettings()
        recomputeCaches()
    }

    func saveSettings(syncCloud: Bool = true) {
        recomputeCaches()
        VocabStorage.shared.saveSettings(settings, reloadWidget: VocabStorage.shared.hasLocalSharedChannel)
        if syncCloud {
            scheduleCloudSync(immediate: false)
        }
    }

    func updateSettings(_ mutation: (inout WidgetSettings) -> Void) {
        let prevLevels = settings.selectedLevels
        let prevUnmastered = settings.onlyUnmastered
        let prevFavorites = settings.onlyFavorites

        mutation(&settings)

        if settings.selectedLevels.isEmpty {
            settings.selectedLevels = CEFRLevel.allCases
        }

        let filterChanged = (settings.selectedLevels != prevLevels)
            || (settings.onlyUnmastered != prevUnmastered)
            || (settings.onlyFavorites != prevFavorites)

        if filterChanged {
            let newPool = VocabStorage.shared.exactFilteredWords(from: words, settings: settings)
            if let picked = newPool.first {
                settings.currentWordID = picked.id
                settings.manualSeed &+= 1
                settings.lastRotatedAt = Date()
            } else {
                settings.currentWordID = nil
                showToast("Nhóm đã chọn hiện chưa có từ — hãy thêm từ mới")
            }
        }

        saveSettings()
    }

    func toggleLevelSelection(_ level: CEFRLevel) {
        updateSettings { s in
            if s.selectedLevels.contains(level) {
                if s.selectedLevels.count > 1 {
                    s.selectedLevels.removeAll { $0 == level }
                } else {
                    showToast("Cần chọn ít nhất 1 loại từ")
                }
            } else {
                s.selectedLevels.append(level)
            }
        }
    }

    @discardableResult
    func addWords(_ newWords: [VocabWord], skipDuplicates: Bool = true) -> Int {
        let result = VocabStorage.shared.upsertWords(newWords, skipDuplicates: skipDuplicates)
        reloadFromStorage()
        scheduleCloudSync(immediate: true)

        if result.addedCount > 0 {
            if result.duplicateCount > 0 {
                showToast("Đã thêm \(result.addedCount) từ mới (bỏ \(result.duplicateCount) từ trùng)")
            } else {
                showToast("Đã thêm \(result.addedCount) từ & cập nhật Widget")
            }
        } else {
            showToast("Tất cả từ đã có trong kho (đã lọc trùng)")
        }
        return result.addedCount
    }

    func removeDuplicatesNow() {
        let result = VocabStorage.shared.deduplicateWords(words)
        if result.removedCount > 0 {
            words = result.unique
            VocabStorage.shared.saveWords(words, reloadWidget: VocabStorage.shared.hasLocalSharedChannel)
            recomputeCaches()
            scheduleCloudSync(immediate: true)
            showToast("Đã xoá \(result.removedCount) từ bị trùng lặp")
        } else {
            showToast("Kho từ hoàn toàn sạch, không có từ trùng")
        }
    }

    func enrichExistingMissingWords() async -> Int {
        let missingCount = words.filter { $0.phonetic.isEmpty || $0.detail.isEmpty }.count
        guard missingCount > 0 else {
            showToast("Tất cả từ đã có đầy đủ phiên âm & cách dùng")
            return 0
        }

        let enriched = await OnlineVocabService.shared.enrichMissingPhoneticAndUsage(for: words)
        var updatedCount = 0
        for i in words.indices where i < enriched.count {
            if words[i].phonetic != enriched[i].phonetic || words[i].detail != enriched[i].detail {
                updatedCount += 1
            }
        }

        words = enriched
        VocabStorage.shared.saveWords(words, reloadWidget: VocabStorage.shared.hasLocalSharedChannel)
        recomputeCaches()
        scheduleCloudSync(immediate: true)
        showToast(updatedCount > 0 ? "Đã bổ sung phiên âm & cách dùng cho \(updatedCount) từ" : "Không tìm thấy thêm phiên âm mới")
        return updatedCount
    }

    func updateWord(_ updated: VocabWord) {
        if let idx = words.firstIndex(where: { $0.id == updated.id }) {
            words[idx] = updated
            VocabStorage.shared.saveWords(words, reloadWidget: VocabStorage.shared.hasLocalSharedChannel)
            recomputeCaches()
            scheduleCloudSync(immediate: false)
            showToast("Đã cập nhật \"\(updated.word)\"")
        }
    }

    func deleteWord(_ word: VocabWord) {
        words.removeAll { $0.id == word.id }
        if settings.currentWordID == word.id {
            settings.currentWordID = nil
            VocabStorage.shared.saveSettings(settings, reloadWidget: false)
        }
        VocabStorage.shared.saveWords(words, reloadWidget: VocabStorage.shared.hasLocalSharedChannel)
        recomputeCaches()
        scheduleCloudSync(immediate: false)
    }

    func clearAllWords() {
        words = []
        settings.currentWordID = nil
        VocabStorage.shared.saveSettings(settings, reloadWidget: false)
        VocabStorage.shared.saveWords(words, reloadWidget: VocabStorage.shared.hasLocalSharedChannel)
        recomputeCaches()
        scheduleCloudSync(immediate: true)
        showToast("Đã xoá toàn bộ danh sách từ")
    }

    func toggleFavorite(_ word: VocabWord) {
        if let idx = words.firstIndex(where: { $0.id == word.id }) {
            words[idx].isFavorite.toggle()
            VocabStorage.shared.saveWords(words, reloadWidget: VocabStorage.shared.hasLocalSharedChannel)
            recomputeCaches()
            scheduleCloudSync(immediate: false)
        }
    }

    func toggleMastered(_ word: VocabWord) {
        if let idx = words.firstIndex(where: { $0.id == word.id }) {
            words[idx].isMastered.toggle()
            VocabStorage.shared.saveWords(words, reloadWidget: VocabStorage.shared.hasLocalSharedChannel)
            recomputeCaches()
            scheduleCloudSync(immediate: false)
        }
    }

    func pinToWidget(_ word: VocabWord) {
        settings.currentWordID = word.id
        settings.manualSeed &+= 1
        settings.lastRotatedAt = Date()
        saveSettings()
        showToast("Đã đưa \"\(word.word)\" lên Widget")
    }

    func nextWordNow() {
        let next = VocabStorage.shared.advanceToNextWord()
        reloadFromStorage()
        scheduleCloudSync(immediate: true)
        showToast("Đã đổi sang: \(next.word)")
    }

    func forceSyncWidgetNow() {
        VocabStorage.shared.saveWords(words, reloadWidget: false)
        VocabStorage.shared.saveSettings(settings, reloadWidget: VocabStorage.shared.hasLocalSharedChannel)
        scheduleCloudSync(immediate: true, notifyUser: true)
    }

    /// Pushes compact snapshot via automatic Cloud Relay when native App Group/Keychain isn't present,
    /// then reloads WidgetKit timelines right after upload completes so the Widget updates within ~0.4s.
    private func scheduleCloudSync(immediate: Bool, notifyUser: Bool = false) {
        if VocabStorage.shared.hasLocalSharedChannel {
            VocabStorage.shared.reloadWidgets()
            syncStatus = VocabStorage.shared.syncStatus
            if notifyUser {
                showToast("Đã đồng bộ Widget")
            }
            return
        }

        let currentSettings = settings
        let activePool = VocabStorage.shared.filteredWords(from: words, settings: currentSettings)

        cloudSyncTask?.cancel()
        cloudSyncTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 350_000_000)
                if Task.isCancelled { return }
            }

            let ok = await CloudWidgetSync.shared.pushSnapshot(
                settings: currentSettings,
                activeWords: activePool
            )
            if Task.isCancelled { return }

            VocabStorage.shared.reloadWidgets()
            syncStatus = VocabStorage.shared.syncStatus

            if notifyUser {
                showToast(ok ? "Đã đồng bộ Widget qua Cloud Sync" : "Không có mạng — thử lại khi có Internet")
            }
        }
    }

    func handleAppBecameActive() {
        reloadFromStorage()
        if settings.rotateOnAppOpen {
            let elapsed = Date().timeIntervalSince(settings.lastRotatedAt)
            if elapsed > 3 {
                _ = VocabStorage.shared.advanceToNextWord()
                reloadFromStorage()
                scheduleCloudSync(immediate: true)
                return
            }
        }
        scheduleCloudSync(immediate: true)
    }

    func handleURL(_ url: URL) {
        guard url.scheme == "vocabwidget" else { return }
        if url.host == "next" {
            nextWordNow()
        } else if url.host == "word",
                  let idString = url.pathComponents.dropFirst().first,
                  let uuid = UUID(uuidString: idString) {
            highlightedWordID = uuid
        }
    }

    func speak(_ text: String) {
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.46
        speechSynthesizer.speak(utterance)
    }

    func exportTxtContent() -> String {
        VocabParser.exportToTxt(words: words)
    }

    func showToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_300_000_000)
            if self.toastMessage == message {
                withAnimation(.easeInOut(duration: 0.2)) {
                    self.toastMessage = nil
                }
            }
        }
    }
}
