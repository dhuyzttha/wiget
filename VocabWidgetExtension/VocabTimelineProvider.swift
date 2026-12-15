import Foundation
import WidgetKit

struct VocabWidgetEntry: TimelineEntry {
    let date: Date
    let word: VocabWord
    let settings: WidgetSettings
    let poolCount: Int
}

struct VocabTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> VocabWidgetEntry {
        VocabWidgetEntry(
            date: Date(),
            word: VocabStorage.placeholderWord,
            settings: WidgetSettings(),
            poolCount: 30
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (VocabWidgetEntry) -> Void) {
        let storage = VocabStorage.shared
        let settings = storage.loadSettings()
        let words = storage.loadWords()
        let pool = storage.filteredWords(from: words, settings: settings)
        let word = storage.word(forSlot: 0, settings: settings, words: words)

        completion(
            VocabWidgetEntry(
                date: Date(),
                word: word,
                settings: settings,
                poolCount: pool.count
            )
        )
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VocabWidgetEntry>) -> Void) {
        let storage = VocabStorage.shared

        // If native local sharing (App Group or Keychain) is available, build timeline immediately.
        // Otherwise (e.g., Free Apple ID Sideloadly), pull the latest snapshot from automatic Cloud Relay first.
        if storage.hasLocalSharedChannel {
            completion(buildTimeline(storage: storage))
            return
        }

        Task {
            if let remote = await CloudWidgetSync.shared.pullLatestSnapshot() {
                storage.applyRemoteSnapshotIfNewer(remote)
            }
            completion(buildTimeline(storage: storage))
        }
    }

    private func buildTimeline(storage: VocabStorage) -> Timeline<VocabWidgetEntry> {
        let settings = storage.loadSettings()
        let words = storage.loadWords()
        let pool = storage.filteredWords(from: words, settings: settings)

        let now = Date()
        let stepMinutes = max(5, settings.intervalMinutes)
        let entryCount = 24
        var entries: [VocabWidgetEntry] = []

        for slot in 0..<entryCount {
            let entryDate = Calendar.current.date(byAdding: .minute, value: slot * stepMinutes, to: now) ?? now
            let selectedWord = storage.word(forSlot: slot, settings: settings, words: words)
            entries.append(
                VocabWidgetEntry(
                    date: entryDate,
                    word: selectedWord,
                    settings: settings,
                    poolCount: pool.count
                )
            )
        }

        return Timeline(entries: entries, policy: .atEnd)
    }
}
