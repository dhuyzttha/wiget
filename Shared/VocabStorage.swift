import Foundation
import WidgetKit

private struct SyncEnvelope<T: Codable>: Codable {
    let updatedAt: Date
    let value: T
}

public enum SyncChannelStatus: Equatable {
    case appGroupAndKeychain
    case appGroupOnly
    case keychainOnly
    case cloudRelay
    case syncing

    public var isSynced: Bool {
        self != .syncing
    }

    public var label: String {
        switch self {
        case .appGroupAndKeychain: return "App Group + Keychain"
        case .appGroupOnly: return "App Group"
        case .keychainOnly: return "Shared Keychain"
        case .cloudRelay: return "Cloud Sync tự động"
        case .syncing: return "Đang kết nối Cloud Sync..."
        }
    }
}

public final class VocabStorage {
    public static let shared = VocabStorage()

    public static let widgetKind = "VocabDisplayWidget"

    private let wordsFilename = "vocab_words_v3.json"
    private let settingsFilename = "widget_settings_v3.json"
    private let legacyWordsFilenames = ["vocab_words_v2.json", "vocab_words.json"]
    private let legacySettingsFilenames = ["widget_settings_v2.json", "widget_settings.json"]
    private let wordsKeychainKey = "vocab_words_v3"
    private let settingsKeychainKey = "widget_settings_v3"
    private let seededFlagKey = "vocab_seeded_v3"
    private let lastRemoteApplyKey = "vocab_last_remote_apply_v3"
    private let localWidgetInteractionKey = "vocab_local_widget_tap_v4"

    private let ioQueue = DispatchQueue(label: "com.vocabwidget.storage.io", qos: .userInitiated)

    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()

    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    private lazy var cachedBundledWords: [VocabWord] = {
        guard let url = Bundle.main.url(forResource: "cefr_vocab", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let records = try? JSONDecoder().decode([BundledVocabRecord].self, from: data) else {
            return [Self.placeholderWord]
        }

        return records.map { rec in
            VocabWord(
                word: rec.word,
                partOfSpeech: rec.partOfSpeech,
                meaning: rec.meaning,
                detail: rec.detail,
                phonetic: rec.phonetic,
                level: CEFRLevel(rawValue: rec.level.uppercased()) ?? .b2
            )
        }
    }()

    private init() {}

    public var hasLocalSharedChannel: Bool {
        AppGroupHelper.isAppGroupAvailable || SharedKeychainStorage.shared.isSharedKeychainAvailable
    }

    public var syncStatus: SyncChannelStatus {
        let hasGroup = AppGroupHelper.isAppGroupAvailable
        let hasKeychain = SharedKeychainStorage.shared.isSharedKeychainAvailable
        switch (hasGroup, hasKeychain) {
        case (true, true): return .appGroupAndKeychain
        case (true, false): return .appGroupOnly
        case (false, true): return .keychainOnly
        case (false, false):
            return CloudWidgetSync.shared.hasSyncedSuccessfully ? .cloudRelay : .syncing
        }
    }

    // MARK: - Storage URLs

    private func appGroupFileURL(for filename: String) -> URL? {
        AppGroupHelper.containerURL?.appendingPathComponent(filename)
    }

    private func localFileURL(for filename: String) -> URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(filename)
    }

    // MARK: - Envelope Read / Write

    private func decodeEnvelope<T: Codable>(_ type: T.Type, from data: Data) -> SyncEnvelope<T>? {
        if let env = try? decoder.decode(SyncEnvelope<T>.self, from: data) {
            return env
        }
        if let raw = try? decoder.decode(T.self, from: data) {
            return SyncEnvelope(updatedAt: Date.distantPast, value: raw)
        }
        return nil
    }

    private func loadLatestEnvelope<T: Codable>(
        _ type: T.Type,
        filename: String,
        legacyFilenames: [String],
        keychainKey: String
    ) -> SyncEnvelope<T>? {
        var candidates: [SyncEnvelope<T>] = []

        func appendFrom(url: URL?) {
            guard let url, let data = try? Data(contentsOf: url),
                  let env = decodeEnvelope(type, from: data) else { return }
            candidates.append(env)
        }

        appendFrom(url: appGroupFileURL(for: filename))
        if candidates.isEmpty {
            for legacy in legacyFilenames {
                appendFrom(url: appGroupFileURL(for: legacy))
            }
        }

        if let kcData = SharedKeychainStorage.shared.read(forKey: keychainKey),
           let env = decodeEnvelope(type, from: kcData) {
            candidates.append(env)
        }

        appendFrom(url: localFileURL(for: filename))
        if candidates.isEmpty {
            for legacy in legacyFilenames {
                appendFrom(url: localFileURL(for: legacy))
            }
        }

        return candidates.max(by: { $0.updatedAt < $1.updatedAt })
    }

    private func saveToAllLocalChannels<T: Codable>(
        _ value: T,
        updatedAt: Date = Date(),
        filename: String,
        keychainKey: String,
        synchronous: Bool = false
    ) {
        let envelope = SyncEnvelope(updatedAt: updatedAt, value: value)
        guard let data = try? encoder.encode(envelope) else { return }

        let work = { [weak self] in
            guard let self else { return }
            if let groupURL = self.appGroupFileURL(for: filename) {
                try? data.write(to: groupURL, options: [.atomic])
            }
            if SharedKeychainStorage.shared.isSharedKeychainAvailable {
                _ = SharedKeychainStorage.shared.write(data: data, forKey: keychainKey)
            }
            if let localURL = self.localFileURL(for: filename) {
                try? data.write(to: localURL, options: [.atomic])
            }
        }

        if synchronous {
            ioQueue.sync(execute: work)
        } else {
            ioQueue.async(execute: work)
        }
    }

    // MARK: - Deduplication

    /// Removes duplicate words (case-insensitive trimmed word), preserving the richest entry
    /// (preferring favorite, mastered, phonetic, and detailed description).
    public func deduplicateWords(_ words: [VocabWord]) -> (unique: [VocabWord], removedCount: Int) {
        var bestByKey: [String: (index: Int, word: VocabWord)] = [:]
        var removedCount = 0

        for word in words {
            let key = word.normalizedKey
            guard !key.isEmpty, !word.meaning.isEmpty else {
                removedCount += 1
                continue
            }

            if let existing = bestByKey[key] {
                removedCount += 1
                if richnessScore(word) > richnessScore(existing.word) {
                    var merged = word
                    merged.isFavorite = existing.word.isFavorite || word.isFavorite
                    merged.isMastered = existing.word.isMastered || word.isMastered
                    bestByKey[key] = (existing.index, merged)
                } else {
                    var kept = existing.word
                    kept.isFavorite = existing.word.isFavorite || word.isFavorite
                    kept.isMastered = existing.word.isMastered || word.isMastered
                    bestByKey[key] = (existing.index, kept)
                }
            } else {
                bestByKey[key] = (bestByKey.count, word)
            }
        }

        let ordered = bestByKey.values
            .sorted(by: { $0.index < $1.index })
            .map { $0.word }
        return (ordered, removedCount)
    }

    private func richnessScore(_ w: VocabWord) -> Int {
        var score = 0
        if !w.detail.isEmpty { score += 4 }
        if !w.phonetic.isEmpty { score += 2 }
        if !w.partOfSpeech.isEmpty { score += 2 }
        if w.isFavorite { score += 3 }
        if w.isMastered { score += 1 }
        return score
    }

    // MARK: - Words CRUD

    public func loadWords() -> [VocabWord] {
        if let env = loadLatestEnvelope(
            [VocabWord].self,
            filename: wordsFilename,
            legacyFilenames: legacyWordsFilenames,
            keychainKey: wordsKeychainKey
        ) {
            let deduped = deduplicateWords(env.value)
            if deduped.removedCount > 0 {
                saveWords(deduped.unique, reloadWidget: false)
            }
            return deduped.unique
        }

        if !AppGroupHelper.sharedDefaults.bool(forKey: seededFlagKey) {
            let starter = loadStarterWords()
            AppGroupHelper.sharedDefaults.set(true, forKey: seededFlagKey)
            saveWords(starter, reloadWidget: false, synchronous: true)
            return starter
        }

        return []
    }

    public func saveWords(_ words: [VocabWord], reloadWidget: Bool = true, synchronous: Bool = false) {
        saveToAllLocalChannels(
            words,
            filename: wordsFilename,
            keychainKey: wordsKeychainKey,
            synchronous: synchronous
        )
        AppGroupHelper.sharedDefaults.set(true, forKey: seededFlagKey)

        if reloadWidget {
            reloadWidgets()
        }
    }

    @discardableResult
    public func upsertWords(_ incoming: [VocabWord], skipDuplicates: Bool = true) -> (addedCount: Int, duplicateCount: Int, firstAdded: VocabWord?) {
        var existing = loadWords()
        let cleanedIncoming = deduplicateWords(incoming)
        var existingKeys = Set(existing.map { $0.normalizedKey })

        var addedCount = 0
        var duplicateCount = cleanedIncoming.removedCount
        var firstAdded: VocabWord?

        for item in cleanedIncoming.unique {
            let key = item.normalizedKey
            guard !key.isEmpty, !item.meaning.isEmpty else { continue }
            if skipDuplicates && existingKeys.contains(key) {
                duplicateCount += 1
                continue
            }
            existing.insert(item, at: 0)
            existingKeys.insert(key)
            if firstAdded == nil {
                firstAdded = item
            }
            addedCount += 1
        }

        if addedCount > 0 {
            saveWords(existing, reloadWidget: false)

            var settings = loadSettings()
            let activePool = filteredWords(from: existing, settings: settings)
            if let newlyAdded = firstAdded, activePool.contains(where: { $0.id == newlyAdded.id }) {
                settings.currentWordID = newlyAdded.id
                settings.manualSeed &+= 1
                settings.lastRotatedAt = Date()
                saveSettings(settings, reloadWidget: true)
            } else {
                reloadWidgets()
            }
        }
        return (addedCount, duplicateCount, firstAdded)
    }

    public func toggleFavorite(wordID: UUID, reloadWidget: Bool = true) {
        var words = loadWords()
        if let idx = words.firstIndex(where: { $0.id == wordID }) {
            words[idx].isFavorite.toggle()
            saveWords(words, reloadWidget: reloadWidget, synchronous: true)
        }
    }

    public func markLocalWidgetInteraction() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: localWidgetInteractionKey)
    }

    public func wasLocalWidgetInteractionRecent(within seconds: TimeInterval) -> Bool {
        let ts = UserDefaults.standard.double(forKey: localWidgetInteractionKey)
        guard ts > 0 else { return false }
        return abs(Date().timeIntervalSince1970 - ts) <= seconds
    }

    public func toggleMastered(wordID: UUID) {
        var words = loadWords()
        if let idx = words.firstIndex(where: { $0.id == wordID }) {
            words[idx].isMastered.toggle()
            saveWords(words, reloadWidget: true, synchronous: true)
        }
    }

    // MARK: - Settings

    public func loadSettings() -> WidgetSettings {
        if let env = loadLatestEnvelope(
            WidgetSettings.self,
            filename: settingsFilename,
            legacyFilenames: legacySettingsFilenames,
            keychainKey: settingsKeychainKey
        ) {
            return env.value
        }
        return WidgetSettings()
    }

    public func saveSettings(_ settings: WidgetSettings, reloadWidget: Bool = true, synchronous: Bool = false) {
        saveToAllLocalChannels(
            settings,
            filename: settingsFilename,
            keychainKey: settingsKeychainKey,
            synchronous: synchronous
        )
        if reloadWidget {
            reloadWidgets()
        }
    }

    /// Applies a Cloud Sync snapshot pulled by the Widget Extension if it is newer than local storage.
    public func applyRemoteSnapshotIfNewer(_ snapshot: CloudSyncSnapshot) {
        let localSettingsDate = loadLatestEnvelope(
            WidgetSettings.self,
            filename: settingsFilename,
            legacyFilenames: legacySettingsFilenames,
            keychainKey: settingsKeychainKey
        )?.updatedAt ?? Date.distantPast

        guard snapshot.updatedAt >= localSettingsDate else { return }

        if !snapshot.words.isEmpty {
            saveToAllLocalChannels(
                snapshot.words,
                updatedAt: snapshot.updatedAt,
                filename: wordsFilename,
                keychainKey: wordsKeychainKey,
                synchronous: true
            )
            AppGroupHelper.sharedDefaults.set(true, forKey: seededFlagKey)
        }

        saveToAllLocalChannels(
            snapshot.settings,
            updatedAt: snapshot.updatedAt,
            filename: settingsFilename,
            keychainKey: settingsKeychainKey,
            synchronous: true
        )
        UserDefaults.standard.set(snapshot.updatedAt, forKey: lastRemoteApplyKey)
    }

    // MARK: - Multi-Level Filtering & Rotation

    public func exactFilteredWords(from allWords: [VocabWord], settings: WidgetSettings) -> [VocabWord] {
        let allowedLevels = Set(settings.selectedLevels.isEmpty ? CEFRLevel.allCases : settings.selectedLevels)
        return allWords.filter { word in
            guard allowedLevels.contains(word.level) else { return false }
            if settings.onlyUnmastered && word.isMastered { return false }
            if settings.onlyFavorites && !word.isFavorite { return false }
            return true
        }
    }

    public func filteredWords(from allWords: [VocabWord], settings: WidgetSettings) -> [VocabWord] {
        let filtered = exactFilteredWords(from: allWords, settings: settings)
        return filtered.isEmpty ? allWords : filtered
    }

    public func word(forSlot slotOffset: Int, settings: WidgetSettings? = nil, words: [VocabWord]? = nil) -> VocabWord {
        let activeSettings = settings ?? loadSettings()
        let pool = filteredWords(from: words ?? loadWords(), settings: activeSettings)

        guard !pool.isEmpty else {
            return Self.placeholderWord
        }

        if slotOffset == 0,
           let pinnedID = activeSettings.currentWordID,
           let match = pool.first(where: { $0.id == pinnedID }) {
            return match
        }

        let count = pool.count
        switch activeSettings.rotationOrder {
        case .sequential:
            let baseIndex: Int
            if let pinnedID = activeSettings.currentWordID,
               let idx = pool.firstIndex(where: { $0.id == pinnedID }) {
                baseIndex = idx
            } else {
                baseIndex = Int(UInt(bitPattern: activeSettings.manualSeed) % UInt(count))
            }
            let targetIndex = (baseIndex + slotOffset) % count
            return pool[targetIndex]

        case .random:
            let intervalSeconds = max(60, activeSettings.intervalMinutes * 60)
            let bucket = UInt(max(0, Int(Date().timeIntervalSince1970) / intervalSeconds))
            let seed = UInt(bitPattern: activeSettings.manualSeed &+ slotOffset)
            let rawHash = (bucket &* 2654435761) ^ (seed &* 40503)
            let index = Int(rawHash % UInt(count))
            return pool[index]
        }
    }

    @discardableResult
    public func advanceToNextWord(reloadWidget: Bool = true) -> VocabWord {
        var settings = loadSettings()
        let allWords = loadWords()
        let pool = filteredWords(from: allWords, settings: settings)
        guard !pool.isEmpty else { return Self.placeholderWord }

        let nextWord: VocabWord
        switch settings.rotationOrder {
        case .sequential:
            if let currentID = settings.currentWordID,
               let currentIdx = pool.firstIndex(where: { $0.id == currentID }) {
                nextWord = pool[(currentIdx + 1) % pool.count]
            } else {
                let idx = Int(UInt(bitPattern: settings.manualSeed &+ 1) % UInt(pool.count))
                nextWord = pool[idx]
            }
        case .random:
            if pool.count == 1 {
                nextWord = pool[0]
            } else {
                let candidates = pool.filter { $0.id != settings.currentWordID }
                nextWord = candidates.randomElement() ?? pool[0]
            }
        }

        settings.manualSeed &+= 1
        settings.currentWordID = nextWord.id
        settings.lastRotatedAt = Date()
        saveSettings(settings, reloadWidget: reloadWidget, synchronous: true)
        return nextWord
    }

    public func reloadWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Bundled CEFR Dataset (Cached in RAM for zero UI lag)

    public func loadBundledCEFRWords(level: CEFRLevel? = nil) -> [VocabWord] {
        guard let targetLevel = level else {
            return cachedBundledWords
        }
        return cachedBundledWords.filter { $0.level == targetLevel }
    }

    private func loadStarterWords() -> [VocabWord] {
        let all = cachedBundledWords
        let starterNames = ["Eloquent", "Resilient", "Ubiquitous", "Pragmatic", "Achieve", "Adapt", "Equanimity", "Serendipity"]
        let picked = starterNames.compactMap { name in
            all.first(where: { $0.word.caseInsensitiveCompare(name) == .orderedSame })
        }
        return picked.isEmpty ? Array(all.prefix(8)) : picked
    }

    public static let placeholderWord = VocabWord(
        word: "Eloquent",
        partOfSpeech: "adj.",
        meaning: "Hùng biện",
        detail: "Diễn đạt lưu loát, cuốn hút và đầy sức thuyết phục.",
        phonetic: "/ˈel.ə.kwənt/",
        level: .c1
    )
}
