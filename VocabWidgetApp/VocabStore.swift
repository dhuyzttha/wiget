import AVFoundation
import Foundation
import SwiftUI
import WidgetKit

@MainActor
final class VocabStore: ObservableObject {
    @Published var words: [VocabWord] = []
    @Published var settings: WidgetSettings = WidgetSettings()
    @Published var highlightedWordID: UUID?
    @Published var toastMessage: String?

    private let speechSynthesizer = AVSpeechSynthesizer()

    init() {
        reloadFromStorage()
    }

    var currentWidgetWord: VocabWord {
        VocabStorage.shared.word(forSlot: 0, settings: settings, words: words)
    }

    var activePoolCount: Int {
        VocabStorage.shared.exactFilteredWords(from: words, filterMode: settings.filterMode).count
    }

    var syncStatus: SyncChannelStatus {
        VocabStorage.shared.syncStatus
    }

    func count(for filterMode: WidgetFilterMode) -> Int {
        VocabStorage.shared.exactFilteredWords(from: words, filterMode: filterMode).count
    }

    func reloadFromStorage() {
        words = VocabStorage.shared.loadWords()
        settings = VocabStorage.shared.loadSettings()
    }

    func saveSettings() {
        VocabStorage.shared.saveSettings(settings, reloadWidget: true)
    }

    func updateSettings(_ mutation: (inout WidgetSettings) -> Void) {
        let previousFilter = settings.filterMode
        mutation(&settings)

        // When user changes the Widget filter mode, immediately pick a word from the new filter pool
        if settings.filterMode != previousFilter {
            let newPool = VocabStorage.shared.exactFilteredWords(from: words, filterMode: settings.filterMode)
            if let picked = newPool.first {
                settings.currentWordID = picked.id
                settings.manualSeed &+= 1
                settings.lastRotatedAt = Date()
            } else {
                settings.currentWordID = nil
                showToast("Chưa có từ thuộc nhóm \"\(settings.filterMode.title)\" — hãy nạp thêm")
            }
        }

        saveSettings()
    }

    @discardableResult
    func addWords(_ newWords: [VocabWord], skipDuplicates: Bool = true) -> Int {
        let result = VocabStorage.shared.upsertWords(newWords, skipDuplicates: skipDuplicates)
        reloadFromStorage()
        if result.addedCount > 0 {
            showToast("Đã thêm \(result.addedCount) từ & cập nhật Widget")
        } else {
            showToast("Các từ này đã tồn tại trong danh sách")
        }
        return result.addedCount
    }

    func updateWord(_ updated: VocabWord) {
        if let idx = words.firstIndex(where: { $0.id == updated.id }) {
            words[idx] = updated
            VocabStorage.shared.saveWords(words)
            showToast("Đã cập nhật \"\(updated.word)\"")
        }
    }

    func deleteWord(_ word: VocabWord) {
        words.removeAll { $0.id == word.id }
        if settings.currentWordID == word.id {
            settings.currentWordID = nil
            VocabStorage.shared.saveSettings(settings, reloadWidget: false)
        }
        VocabStorage.shared.saveWords(words)
    }

    func clearAllWords() {
        words = []
        settings.currentWordID = nil
        VocabStorage.shared.saveSettings(settings, reloadWidget: false)
        VocabStorage.shared.saveWords(words)
        showToast("Đã xoá toàn bộ danh sách từ")
    }

    func toggleFavorite(_ word: VocabWord) {
        VocabStorage.shared.toggleFavorite(wordID: word.id)
        reloadFromStorage()
    }

    func toggleMastered(_ word: VocabWord) {
        VocabStorage.shared.toggleMastered(wordID: word.id)
        reloadFromStorage()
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
        showToast("Đã đổi sang: \(next.word)")
    }

    func forceSyncWidgetNow() {
        VocabStorage.shared.saveWords(words, reloadWidget: false)
        VocabStorage.shared.saveSettings(settings, reloadWidget: true)
        showToast("Đã đồng bộ lại Widget")
    }

    func handleAppBecameActive() {
        reloadFromStorage()
        if settings.rotateOnAppOpen {
            let elapsed = Date().timeIntervalSince(settings.lastRotatedAt)
            if elapsed > 3 {
                _ = VocabStorage.shared.advanceToNextWord()
                reloadFromStorage()
            }
        } else {
            VocabStorage.shared.reloadWidgets()
        }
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
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if self.toastMessage == message {
                withAnimation(.easeInOut(duration: 0.2)) {
                    self.toastMessage = nil
                }
            }
        }
    }
}
