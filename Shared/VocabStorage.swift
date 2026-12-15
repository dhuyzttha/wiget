import Foundation
import WidgetKit

private struct SyncEnvelope<T: Codable>: Codable {
    let updatedAt: Date
    let value: T
}

public enum SyncChannelStatus {
    case appGroupAndKeychain
    case appGroupOnly
    case keychainOnly
    case localOnly

    public var isSynced: Bool {
        self != .localOnly
    }

    public var label: String {
        switch self {
        case .appGroupAndKeychain: return "App Group + Keychain"
        case .appGroupOnly: return "App Group"
        case .keychainOnly: return "Shared Keychain"
        case .localOnly: return "Chưa có quyền đồng bộ"
        }
    }
}

public final class VocabStorage {
    public static let shared = VocabStorage()

    public static let widgetKind = "VocabDisplayWidget"

    private let wordsFilename = "vocab_words_v2.json"
    private let settingsFilename = "widget_settings_v2.json"
    private let legacyWordsFilename = "vocab_words.json"
    private let legacySettingsFilename = "widget_settings.json"
    private let wordsKeychainKey = "vocab_words_v2"
    private let settingsKeychainKey = "widget_settings_v2"
    private let seededKeychainKey = "vocab_seeded_v2"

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

    private init() {}

    public var syncStatus: SyncChannelStatus {
        let hasGroup = AppGroupHelper.isAppGroupAvailable
        let hasKeychain = SharedKeychainStorage.shared.isSharedKeychainAvailable
        switch (hasGroup, hasKeychain) {
        case (true, true): return .appGroupAndKeychain
        case (true, false): return .appGroupOnly
        case (false, true): return .keychainOnly
        case (false, false): return .localOnly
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

    // MARK: - Generic Dual-Channel Read / Write

    private func decodeEnvelope<T: Codable>(_ type: T.Type, from data: Data) -> SyncEnvelope<T>? {
        if let env = try? decoder.decode(SyncEnvelope<T>.self, from: data) {
            return env
        }
        if let raw = try? decoder.decode(T.self, from: data) {
            return SyncEnvelope(updatedAt: Date.distantPast, value: raw)
        }
        return nil
    }

    private func loadLatest<T: Codable>(
        _ type: T.Type,
        filename: String,
        legacyFilename: String,
        keychainKey: String
    ) -> T? {
        var candidates: [SyncEnvelope<T>] = []

        if let groupURL = appGroupFileURL(for: filename),
           let data = try? Data(contentsOf: groupURL),
           let env = decodeEnvelope(type, from: data) {
            candidates.append(env)
        } else if let legacyGroupURL = appGroupFileURL(for: legacyFilename),
                  let data = try? Data(contentsOf: legacyGroupURL),
                  let env = decodeEnvelope(type, from: data) {
            candidates.append(env)
        }

        if let kcData = SharedKeychainStorage.shared.read(forKey: keychainKey),
           let env = decodeEnvelope(type, from: kcData) {
            candidates.append(env)
        }

        if let localURL = localFileURL(for: filename),
           let data = try? Data(contentsOf: localURL),
           let env = decodeEnvelope(type, from: data) {
            candidates.append(env)
        } else if let legacyLocalURL = localFileURL(for: legacyFilename),
                  let data = try? Data(contentsOf: legacyLocalURL),
                  let env = decodeEnvelope(type, from: data) {
            candidates.append(env)
        }

        return candidates.max(by: { $0.updatedAt < $1.updatedAt })?.value
    }

    private func saveToAllChannels<T: Codable>(
        _ value: T,
        filename: String,
        keychainKey: String
    ) {
        let envelope = SyncEnvelope(updatedAt: Date(), value: value)
        guard let data = try? encoder.encode(envelope) else { return }

        if let groupURL = appGroupFileURL(for: filename) {
            try? data.write(to: groupURL, options: [.atomic])
        }

        _ = SharedKeychainStorage.shared.write(data: data, forKey: keychainKey)

        if let localURL = localFileURL(for: filename) {
            try? data.write(to: localURL, options: [.atomic])
        }
    }

    // MARK: - Words CRUD

    public func loadWords() -> [VocabWord] {
        if let loaded = loadLatest(
            [VocabWord].self,
            filename: wordsFilename,
            legacyFilename: legacyWordsFilename,
            keychainKey: wordsKeychainKey
        ) {
            return loaded
        }

        if !AppGroupHelper.sharedDefaults.bool(forKey: seededKeychainKey) {
            let starter = loadStarterWords()
            AppGroupHelper.sharedDefaults.set(true, forKey: seededKeychainKey)
            saveWords(starter, reloadWidget: false)
            return starter
        }

        return []
    }

    public func saveWords(_ words: [VocabWord], reloadWidget: Bool = true) {
        saveToAllChannels(words, filename: wordsFilename, keychainKey: wordsKeychainKey)
        AppGroupHelper.sharedDefaults.set(true, forKey: seededKeychainKey)

        if reloadWidget {
            reloadWidgets()
        }
    }

    @discardableResult
    public func upsertWords(_ incoming: [VocabWord], skipDuplicates: Bool = true) -> (addedCount: Int, firstAdded: VocabWord?) {
        var existing = loadWords()
        var existingKeys = Set(existing.map { $0.normalizedKey })
        var addedCount = 0
        var firstAdded: VocabWord?

        for item in incoming {
            let key = item.normalizedKey
            guard !key.isEmpty, !item.meaning.isEmpty else { continue }
            if skipDuplicates && existingKeys.contains(key) {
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

            // Immediately showcase the newly added word on the Widget if it matches the active filter
            var settings = loadSettings()
            let activePool = filteredWords(from: existing, filterMode: settings.filterMode)
            if let newlyAdded = firstAdded, activePool.contains(where: { $0.id == newlyAdded.id }) {
                settings.currentWordID = newlyAdded.id
                settings.manualSeed &+= 1
                settings.lastRotatedAt = Date()
                saveSettings(settings, reloadWidget: true)
            } else {
                reloadWidgets()
            }
        }
        return (addedCount, firstAdded)
    }

    public func toggleFavorite(wordID: UUID) {
        var words = loadWords()
        if let idx = words.firstIndex(where: { $0.id == wordID }) {
            words[idx].isFavorite.toggle()
            saveWords(words)
        }
    }

    public func toggleMastered(wordID: UUID) {
        var words = loadWords()
        if let idx = words.firstIndex(where: { $0.id == wordID }) {
            words[idx].isMastered.toggle()
            saveWords(words)
        }
    }

    // MARK: - Settings

    public func loadSettings() -> WidgetSettings {
        if let loaded = loadLatest(
            WidgetSettings.self,
            filename: settingsFilename,
            legacyFilename: legacySettingsFilename,
            keychainKey: settingsKeychainKey
        ) {
            return loaded
        }
        return WidgetSettings()
    }

    public func saveSettings(_ settings: WidgetSettings, reloadWidget: Bool = true) {
        saveToAllChannels(settings, filename: settingsFilename, keychainKey: settingsKeychainKey)
        if reloadWidget {
            reloadWidgets()
        }
    }

    // MARK: - Filtering & Rotation

    public func exactFilteredWords(from allWords: [VocabWord], filterMode: WidgetFilterMode) -> [VocabWord] {
        switch filterMode {
        case .all:
            return allWords
        case .unmastered:
            return allWords.filter { !$0.isMastered }
        case .favorites:
            return allWords.filter { $0.isFavorite }
        case .b1:
            return allWords.filter { $0.level == .b1 }
        case .b2:
            return allWords.filter { $0.level == .b2 }
        case .c1:
            return allWords.filter { $0.level == .c1 }
        case .c2:
            return allWords.filter { $0.level == .c2 }
        case .custom:
            return allWords.filter { $0.level == .custom }
        }
    }

    public func filteredWords(from allWords: [VocabWord], filterMode: WidgetFilterMode) -> [VocabWord] {
        let filtered = exactFilteredWords(from: allWords, filterMode: filterMode)
        return filtered.isEmpty ? allWords : filtered
    }

    public func word(forSlot slotOffset: Int, settings: WidgetSettings? = nil, words: [VocabWord]? = nil) -> VocabWord {
        let activeSettings = settings ?? loadSettings()
        let pool = filteredWords(from: words ?? loadWords(), filterMode: activeSettings.filterMode)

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
    public func advanceToNextWord() -> VocabWord {
        var settings = loadSettings()
        let allWords = loadWords()
        let pool = filteredWords(from: allWords, filterMode: settings.filterMode)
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
        saveSettings(settings, reloadWidget: true)
        return nextWord
    }

    public func reloadWidgets() {
        WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Bundled CEFR Dataset

    public func loadBundledCEFRWords(level: CEFRLevel? = nil) -> [VocabWord] {
        guard let url = Bundle.main.url(forResource: "cefr_vocab", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let records = try? JSONDecoder().decode([BundledVocabRecord].self, from: data) else {
            return [Self.placeholderWord]
        }

        return records.compactMap { rec in
            let parsedLevel = CEFRLevel(rawValue: rec.level.uppercased()) ?? .b2
            if let targetLevel = level, parsedLevel != targetLevel {
                return nil
            }
            return VocabWord(
                word: rec.word,
                partOfSpeech: rec.partOfSpeech,
                meaning: rec.meaning,
                detail: rec.detail,
                phonetic: rec.phonetic,
                level: parsedLevel
            )
        }
    }

    private func loadStarterWords() -> [VocabWord] {
        let all = loadBundledCEFRWords()
        let starterNames = ["Eloquent", "Resilient", "Ubiquitous", "Pragmatic", "Achieve", "Adapt", "Equanimity", "Serendipity"]
        let picked = starterNames.compactMap { name in
            all.first(where: { $0.word.caseInsensitiveCompare(name) == .orderedSame })
        }
        if !picked.isEmpty {
            return picked
        }
        return Array(all.prefix(8))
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
