import Foundation
import WidgetKit

public final class VocabStorage {
    public static let shared = VocabStorage()

    private let wordsFilename = "vocab_words.json"
    private let settingsFilename = "widget_settings.json"
    private let wordsDefaultsKey = "vocab_words_fallback_v1"
    private let settingsDefaultsKey = "widget_settings_fallback_v1"
    private let seededFlagKey = "vocab_has_seeded_starter_v1"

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

    // MARK: - Persistence URLs

    private func fileURL(for filename: String) -> URL? {
        if let groupURL = AppGroupHelper.containerURL {
            return groupURL.appendingPathComponent(filename)
        }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?
            .appendingPathComponent(filename)
    }

    // MARK: - Words CRUD

    public func loadWords() -> [VocabWord] {
        if let url = fileURL(for: wordsFilename),
           let data = try? Data(contentsOf: url),
           let decoded = try? decoder.decode([VocabWord].self, from: data) {
            return decoded
        }

        if let data = AppGroupHelper.sharedDefaults.data(forKey: wordsDefaultsKey),
           let decoded = try? decoder.decode([VocabWord].self, from: data) {
            return decoded
        }

        // First launch: seed a small curated starter pack so widgets display immediately
        if !AppGroupHelper.sharedDefaults.bool(forKey: seededFlagKey) {
            let starter = loadStarterWords()
            AppGroupHelper.sharedDefaults.set(true, forKey: seededFlagKey)
            saveWords(starter, reloadWidget: false)
            return starter
        }

        return []
    }

    public func saveWords(_ words: [VocabWord], reloadWidget: Bool = true) {
        guard let data = try? encoder.encode(words) else { return }

        if let url = fileURL(for: wordsFilename) {
            try? data.write(to: url, options: [.atomic])
        }
        AppGroupHelper.sharedDefaults.set(data, forKey: wordsDefaultsKey)
        AppGroupHelper.sharedDefaults.set(true, forKey: seededFlagKey)

        if reloadWidget {
            reloadWidgets()
        }
    }

    @discardableResult
    public func upsertWords(_ incoming: [VocabWord], skipDuplicates: Bool = true) -> Int {
        var existing = loadWords()
        var existingKeys = Set(existing.map { $0.normalizedKey })
        var addedCount = 0

        for item in incoming {
            let key = item.normalizedKey
            guard !key.isEmpty, !item.meaning.isEmpty else { continue }
            if skipDuplicates && existingKeys.contains(key) {
                continue
            }
            existing.insert(item, at: 0)
            existingKeys.insert(key)
            addedCount += 1
        }

        if addedCount > 0 {
            saveWords(existing)
        }
        return addedCount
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
        if let url = fileURL(for: settingsFilename),
           let data = try? Data(contentsOf: url),
           let decoded = try? decoder.decode(WidgetSettings.self, from: data) {
            return decoded
        }

        if let data = AppGroupHelper.sharedDefaults.data(forKey: settingsDefaultsKey),
           let decoded = try? decoder.decode(WidgetSettings.self, from: data) {
            return decoded
        }

        return WidgetSettings()
    }

    public func saveSettings(_ settings: WidgetSettings, reloadWidget: Bool = true) {
        guard let data = try? encoder.encode(settings) else { return }

        if let url = fileURL(for: settingsFilename) {
            try? data.write(to: url, options: [.atomic])
        }
        AppGroupHelper.sharedDefaults.set(data, forKey: settingsDefaultsKey)

        if reloadWidget {
            reloadWidgets()
        }
    }

    // MARK: - Rotation Logic

    public func filteredWords(from allWords: [VocabWord], filterMode: WidgetFilterMode) -> [VocabWord] {
        let filtered: [VocabWord]
        switch filterMode {
        case .all:
            filtered = allWords
        case .unmastered:
            filtered = allWords.filter { !$0.isMastered }
        case .favorites:
            filtered = allWords.filter { $0.isFavorite }
        case .b1:
            filtered = allWords.filter { $0.level == .b1 }
        case .b2:
            filtered = allWords.filter { $0.level == .b2 }
        case .c1:
            filtered = allWords.filter { $0.level == .c1 }
        case .c2:
            filtered = allWords.filter { $0.level == .c2 }
        case .custom:
            filtered = allWords.filter { $0.level == .custom }
        }
        return filtered.isEmpty ? allWords : filtered
    }

    /// Deterministically selects a word for a given timeline slot index so widgets stay consistent
    /// across Home Screen and Lock Screen at the exact same moment in time.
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
                baseIndex = abs(activeSettings.manualSeed) % count
            }
            let targetIndex = (baseIndex + slotOffset) % count
            return pool[targetIndex]

        case .random:
            // Deterministic hash per (manualSeed + time bucket + slotOffset) so Home & Lock widgets match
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
                nextWord = pool[(abs(settings.manualSeed) + 1) % pool.count]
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
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Bundled CEFR Dataset

    public func loadBundledCEFRWords(level: CEFRLevel? = nil) -> [VocabWord] {
        guard let url = Bundle.main.url(forResource: "cefr_vocab", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let records = try? JSONDecoder().decode([BundledVocabRecord].self, from: data) else {
            return [Self.placeholderWord]
        }

        let mapped: [VocabWord] = records.compactMap { rec in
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
        return mapped
    }

    private func loadStarterWords() -> [VocabWord] {
        let all = loadBundledCEFRWords()
        let starterNames = ["Eloquent", "Resilient", "Ubiquitous", "Pragmatic", "Meticulous", "Benevolent", "Candid", "Ephemeral"]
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
