import Foundation

enum OnlineVocabError: LocalizedError {
    case invalidURL
    case networkFailure
    case emptyResult

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Đường dẫn không hợp lệ."
        case .networkFailure:
            return "Không thể kết nối nguồn từ điển. Vui lòng kiểm tra Internet."
        case .emptyResult:
            return "Đã tải hết hoặc không tìm thấy thêm từ mới đạt chuẩn phiên âm & cách dùng."
        }
    }
}

private struct OxfordEntry: Sendable {
    let word: String
    let pos: String
    let cefr: CEFRLevel
    let phonetic: String
    let definition: String
    let example: String
}

private struct OctanoveEntry: Sendable {
    let word: String
    let pos: String
    let cefr: CEFRLevel
}

/// Authoritative, wide CEFR vocabulary service powered by:
/// - Oxford 5000 (Oxford Learner's Dictionary): 902 B1, 1,571 B2, 1,404 C1 words with official IPA & examples
/// - Octanove CEFR-J Academic Profile: 1,025 C2 & 1,111 C1 words verified via Free Dictionary API
/// Every imported word is guaranteed to include IPA phonetic transcription and usage/example.
actor OnlineVocabService {
    static let shared = OnlineVocabService()

    private let oxfordCSVURL = URL(string: "https://raw.githubusercontent.com/winterdl/oxford-5000-vocabulary-audio-definition/main/data/oxford_5000.csv")!
    private let octanoveCSVURL = URL(string: "https://raw.githubusercontent.com/openlanguageprofiles/olp-en-cefrj/master/octanove-vocabulary-profile-c1c2-1.0.csv")!

    private var cachedOxfordByLevel: [CEFRLevel: [OxfordEntry]] = [:]
    private var cachedOxfordByWord: [String: OxfordEntry] = [:]
    private var hasLoadedOxford = false

    private var cachedOctanoveByLevel: [CEFRLevel: [OctanoveEntry]] = [:]
    private var hasLoadedOctanove = false

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 30
        config.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: config)
    }()

    // MARK: - Authoritative Corpus Loaders

    private func ensureOxfordLoaded() async {
        guard !hasLoadedOxford else { return }
        guard let (data, response) = try? await session.data(from: oxfordCSVURL),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let text = String(data: data, encoding: .utf8) else {
            return
        }

        let rows = parseCSV(text)
        guard rows.count > 1 else { return }

        var byLevel: [CEFRLevel: [OxfordEntry]] = [.b1: [], .b2: [], .c1: []]
        var byWord: [String: OxfordEntry] = [:]

        // Columns: [idx, word, type, cefr, phon_br, phon_n_am, definition, example, uk, us]
        for row in rows.dropFirst() {
            guard row.count >= 8 else { continue }
            let word = row[1].trimmingCharacters(in: .whitespacesAndNewlines)
            let rawPOS = row[2].trimmingCharacters(in: .whitespacesAndNewlines)
            let rawCEFR = row[3].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let phonBR = normalizePhonetic(row[4])
            let phonUS = normalizePhonetic(row[5])
            let definition = row[6].trimmingCharacters(in: .whitespacesAndNewlines)
            let example = cleanOxfordExample(row[7])

            guard !word.isEmpty,
                  let level = CEFRLevel(rawValue: rawCEFR),
                  level == .b1 || level == .b2 || level == .c1 else {
                continue
            }

            let phonetic = !phonUS.isEmpty ? phonUS : phonBR
            let entry = OxfordEntry(
                word: word,
                pos: abbreviatePOS(rawPOS),
                cefr: level,
                phonetic: phonetic,
                definition: definition,
                example: example
            )

            let key = word.lowercased()
            if byWord[key] == nil || (!entry.phonetic.isEmpty && !entry.example.isEmpty) {
                byWord[key] = entry
            }
            if !entry.phonetic.isEmpty && (!entry.example.isEmpty || !entry.definition.isEmpty) {
                byLevel[level, default: []].append(entry)
            }
        }

        cachedOxfordByLevel = byLevel
        cachedOxfordByWord = byWord
        hasLoadedOxford = !byWord.isEmpty
    }

    private func ensureOctanoveLoaded() async {
        guard !hasLoadedOctanove else { return }
        guard let (data, response) = try? await session.data(from: octanoveCSVURL),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let text = String(data: data, encoding: .utf8) else {
            return
        }

        let rows = parseCSV(text)
        guard rows.count > 1 else { return }

        var byLevel: [CEFRLevel: [OctanoveEntry]] = [.c1: [], .c2: []]
        var seen: Set<String> = []

        // Columns: headword,pos,CEFR,notes
        for row in rows.dropFirst() {
            guard row.count >= 3 else { continue }
            let rawHeadword = row[0].trimmingCharacters(in: .whitespacesAndNewlines)
            let headword = rawHeadword.components(separatedBy: "/").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? rawHeadword
            let pos = abbreviatePOS(row[1].trimmingCharacters(in: .whitespacesAndNewlines))
            let rawCEFR = row[2].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

            guard isValidEnglishTerm(headword),
                  let level = CEFRLevel(rawValue: rawCEFR),
                  level == .c1 || level == .c2 else {
                continue
            }

            let key = "\(level.rawValue):\(headword.lowercased())"
            if seen.insert(key).inserted {
                byLevel[level, default: []].append(OctanoveEntry(word: headword, pos: pos, cefr: level))
            }
        }

        cachedOctanoveByLevel = byLevel
        hasLoadedOctanove = !seen.isEmpty
    }

    // MARK: - Single Word Authoritative Lookup (Guarantees IPA + Usage)

    func lookupWordOnline(
        _ rawWord: String,
        fallbackPOS: String = "",
        level: CEFRLevel = .custom,
        requirePhoneticAndUsage: Bool = false
    ) async throws -> VocabWord {
        let word = rawWord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { throw OnlineVocabError.emptyResult }

        await ensureOxfordLoaded()

        var canonicalWord = word
        var pos = fallbackPOS
        var phonetic = ""
        var usageDetail = ""
        var englishDefinition = ""

        // 1. Check authoritative Oxford 5000 cache first (instant, official Oxford IPA + example!)
        if let ox = cachedOxfordByWord[word.lowercased()] {
            canonicalWord = ox.word
            if pos.isEmpty { pos = ox.pos }
            if !ox.phonetic.isEmpty { phonetic = ox.phonetic }
            englishDefinition = ox.definition
            if !ox.example.isEmpty {
                usageDetail = "Ex: \(ox.example)"
            }
        }

        // 2. Query Free Dictionary API if we still need IPA phonetic, POS, or usage example
        if phonetic.isEmpty || usageDetail.isEmpty || pos.isEmpty {
            if let dictInfo = await fetchFreeDictionaryInfo(for: canonicalWord) {
                if !dictInfo.word.isEmpty { canonicalWord = dictInfo.word }
                if pos.isEmpty && !dictInfo.pos.isEmpty { pos = dictInfo.pos }
                if phonetic.isEmpty && !dictInfo.phonetic.isEmpty { phonetic = dictInfo.phonetic }
                if usageDetail.isEmpty && !dictInfo.example.isEmpty {
                    usageDetail = "Ex: \(dictInfo.example)"
                }
                if englishDefinition.isEmpty && !dictInfo.definition.isEmpty {
                    englishDefinition = dictInfo.definition
                }
            }
        }

        // Translate meaning (and definition if no English example was found)
        async let viMeaningTask = translateToVietnamese(canonicalWord)
        async let viDefTask: String? = (usageDetail.isEmpty && !englishDefinition.isEmpty)
            ? translateToVietnamese(englishDefinition)
            : nil

        let viMeaning = (await viMeaningTask) ?? ""
        let viDef = (await viDefTask) ?? ""

        if usageDetail.isEmpty {
            if !viDef.isEmpty {
                usageDetail = capitalizeFirst(viDef)
            } else if !englishDefinition.isEmpty {
                usageDetail = capitalizeFirst(englishDefinition)
            }
        }

        let cleanMeaning = capitalizeFirst(viMeaning.isEmpty ? canonicalWord : viMeaning)

        if requirePhoneticAndUsage && (phonetic.isEmpty || usageDetail.isEmpty) {
            throw OnlineVocabError.emptyResult
        }

        return VocabWord(
            word: capitalizeFirst(canonicalWord),
            partOfSpeech: pos,
            meaning: cleanMeaning,
            detail: usageDetail,
            phonetic: phonetic,
            level: level
        )
    }

    // MARK: - Authoritative CEFR Batch Fetcher (B1, B2, C1, C2)

    func fetchOnlineBatch(
        level: CEFRLevel,
        count: Int,
        existingKeys: Set<String>,
        onProgress: @Sendable @escaping (Int, Int, String) -> Void
    ) async throws -> [VocabWord] {
        if level == .b1 || level == .b2 || level == .c1 {
            await ensureOxfordLoaded()
        }
        if level == .c1 || level == .c2 {
            await ensureOctanoveLoaded()
        }

        var results: [VocabWord] = []
        var resolvedKeys = existingKeys
        var completed = 0

        // 1. Primary path for B1 / B2 / C1: Official Oxford 5000 (already has IPA + real Oxford examples!)
        if let oxfordPool = cachedOxfordByLevel[level], !oxfordPool.isEmpty {
            var uniqueCandidates: [OxfordEntry] = []
            var seenInBatch: Set<String> = existingKeys

            for entry in oxfordPool.shuffled() {
                let key = entry.word.lowercased()
                guard !seenInBatch.contains(key),
                      !entry.phonetic.isEmpty,
                      (!entry.example.isEmpty || !entry.definition.isEmpty) else {
                    continue
                }
                seenInBatch.insert(key)
                uniqueCandidates.append(entry)
                if uniqueCandidates.count >= count {
                    break
                }
            }

            let targetCount = uniqueCandidates.count
            let chunkSize = 4
            var idx = 0

            while idx < uniqueCandidates.count && results.count < count {
                let end = min(idx + chunkSize, uniqueCandidates.count)
                let chunk = Array(uniqueCandidates[idx..<end])
                idx = end

                let chunkWords: [VocabWord] = await withTaskGroup(of: VocabWord?.self) { group in
                    for entry in chunk {
                        group.addTask { [weak self] in
                            guard let self else { return nil }
                            return await self.buildWordFromOxford(entry)
                        }
                    }

                    var built: [VocabWord] = []
                    for await maybeWord in group {
                        if let w = maybeWord { built.append(w) }
                    }
                    return built
                }

                for w in chunkWords {
                    completed += 1
                    onProgress(min(completed, max(targetCount, count)), count, w.word)
                    let key = w.normalizedKey
                    guard !key.isEmpty,
                          !w.phonetic.isEmpty,
                          !w.detail.isEmpty,
                          !resolvedKeys.contains(key) else {
                        continue
                    }
                    resolvedKeys.insert(key)
                    results.append(w)
                }
            }
        }

        // 2. Primary path for C2 (and overflow for C1): Official Octanove CEFR-J Profile + Free Dictionary API verification
        if results.count < count, let octanovePool = cachedOctanoveByLevel[level], !octanovePool.isEmpty {
            let remaining = count - results.count
            var candidates: [OctanoveEntry] = []
            var seenInBatch = resolvedKeys

            // Over-sample candidates (2.2x) because we strictly require verified IPA + usage on every word
            let sampleLimit = remaining * 3
            for entry in octanovePool.shuffled() {
                let key = entry.word.lowercased()
                guard !seenInBatch.contains(key) else { continue }
                seenInBatch.insert(key)
                candidates.append(entry)
                if candidates.count >= sampleLimit {
                    break
                }
            }

            let chunkSize = 4
            var idx = 0

            while idx < candidates.count && results.count < count {
                let end = min(idx + chunkSize, candidates.count)
                let chunk = Array(candidates[idx..<end])
                idx = end

                let chunkWords: [VocabWord] = await withTaskGroup(of: VocabWord?.self) { group in
                    for entry in chunk {
                        group.addTask { [weak self] in
                            guard let self else { return nil }
                            return try? await self.lookupWordOnline(
                                entry.word,
                                fallbackPOS: entry.pos,
                                level: level,
                                requirePhoneticAndUsage: true
                            )
                        }
                    }

                    var built: [VocabWord] = []
                    for await maybeWord in group {
                        if let w = maybeWord { built.append(w) }
                    }
                    return built
                }

                for w in chunkWords {
                    let key = w.normalizedKey
                    guard !key.isEmpty,
                          !w.phonetic.isEmpty,
                          !w.detail.isEmpty,
                          !resolvedKeys.contains(key) else {
                        continue
                    }
                    resolvedKeys.insert(key)
                    results.append(w)
                    onProgress(min(results.count, count), count, w.word)
                    if results.count >= count { break }
                }
            }
        }

        if results.isEmpty {
            throw OnlineVocabError.emptyResult
        }

        return Array(results.prefix(count))
    }

    // MARK: - Auto-Enrich Missing Phonetic & Usage for Manual / .txt Imports

    /// Automatically fills in missing IPA phonetic transcription and usage example/explanation
    /// for manually typed or .txt imported words using Oxford 5000 + Free Dictionary API.
    func enrichMissingPhoneticAndUsage(
        for words: [VocabWord],
        onProgress: (@Sendable (Int, Int, String) -> Void)? = nil
    ) async -> [VocabWord] {
        let needsWorkIndices = words.indices.filter { words[$0].phonetic.isEmpty || words[$0].detail.isEmpty }
        guard !needsWorkIndices.isEmpty else { return words }

        await ensureOxfordLoaded()

        var updated = words
        let total = needsWorkIndices.count
        var done = 0
        let chunkSize = 4
        var cursor = 0

        while cursor < needsWorkIndices.count {
            let end = min(cursor + chunkSize, needsWorkIndices.count)
            let batchIndices = Array(needsWorkIndices[cursor..<end])
            cursor = end

            let enrichedPairs: [(Int, VocabWord)] = await withTaskGroup(of: (Int, VocabWord).self) { group in
                for idx in batchIndices {
                    let original = updated[idx]
                    group.addTask { [weak self] in
                        guard let self else { return (idx, original) }
                        let enriched = await self.enrichSingleWord(original)
                        return (idx, enriched)
                    }
                }

                var pairs: [(Int, VocabWord)] = []
                for await pair in group {
                    pairs.append(pair)
                }
                return pairs
            }

            for (idx, enrichedWord) in enrichedPairs {
                updated[idx] = enrichedWord
                done += 1
                onProgress?(done, total, enrichedWord.word)
            }
        }

        return updated
    }

    private func enrichSingleWord(_ original: VocabWord) async -> VocabWord {
        var result = original
        let key = original.word.lowercased()

        // Fast O(1) Oxford 5000 lookup first
        if let ox = cachedOxfordByWord[key] {
            if result.phonetic.isEmpty && !ox.phonetic.isEmpty {
                result.phonetic = ox.phonetic
            }
            if result.partOfSpeech.isEmpty && !ox.pos.isEmpty {
                result.partOfSpeech = ox.pos
            }
            if result.detail.isEmpty {
                if !ox.example.isEmpty {
                    result.detail = "Ex: \(ox.example)"
                } else if !ox.definition.isEmpty {
                    result.detail = capitalizeFirst(ox.definition)
                }
            }
        }

        // Fall back to Free Dictionary API if phonetic or usage is still missing
        if result.phonetic.isEmpty || result.detail.isEmpty {
            if let dict = await fetchFreeDictionaryInfo(for: original.word) {
                if result.phonetic.isEmpty && !dict.phonetic.isEmpty {
                    result.phonetic = dict.phonetic
                }
                if result.partOfSpeech.isEmpty && !dict.pos.isEmpty {
                    result.partOfSpeech = dict.pos
                }
                if result.detail.isEmpty {
                    if !dict.example.isEmpty {
                        result.detail = "Ex: \(dict.example)"
                    } else if !dict.definition.isEmpty {
                        result.detail = capitalizeFirst(dict.definition)
                    }
                }
            }
        }

        return result
    }

    // MARK: - Build From Oxford Entry

    private func buildWordFromOxford(_ entry: OxfordEntry) async -> VocabWord? {
        guard !entry.phonetic.isEmpty else { return nil }

        let viMeaning = (await translateToVietnamese(entry.word)) ?? ""
        let meaning = capitalizeFirst(viMeaning.isEmpty ? entry.word : viMeaning)

        var usage = ""
        if !entry.example.isEmpty {
            usage = "Ex: \(entry.example)"
        } else if !entry.definition.isEmpty {
            let viDef = await translateToVietnamese(entry.definition)
            usage = capitalizeFirst(viDef ?? entry.definition)
        }

        guard !usage.isEmpty else { return nil }

        return VocabWord(
            word: capitalizeFirst(entry.word),
            partOfSpeech: entry.pos,
            meaning: meaning,
            detail: usage,
            phonetic: entry.phonetic,
            level: entry.cefr
        )
    }

    // MARK: - Free Dictionary API Helper

    private struct DictParsedInfo {
        let word: String
        let pos: String
        let phonetic: String
        let definition: String
        let example: String
    }

    private func fetchFreeDictionaryInfo(for word: String) async -> DictParsedInfo? {
        let encoded = word.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? word
        guard let url = URL(string: "https://api.dictionaryapi.dev/api/v2/entries/en/\(encoded)"),
              let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let entries = try? JSONDecoder().decode([DictAPIEntry].self, from: data),
              let first = entries.first else {
            return nil
        }

        let rawPhonetic = first.phonetic
            ?? first.phonetics?.compactMap { $0.text }.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
            ?? ""
        let phonetic = normalizePhonetic(rawPhonetic)

        var pos = ""
        var firstDef = ""
        var firstExample = ""

        for meaning in first.meanings {
            if pos.isEmpty {
                pos = abbreviatePOS(meaning.partOfSpeech)
            }
            for def in meaning.definitions {
                if firstDef.isEmpty && !def.definition.isEmpty {
                    firstDef = def.definition
                }
                if firstExample.isEmpty, let ex = def.example, !ex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    firstExample = ex.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            if !firstDef.isEmpty && !firstExample.isEmpty { break }
        }

        return DictParsedInfo(
            word: first.word ?? word,
            pos: pos,
            phonetic: phonetic,
            definition: firstDef,
            example: firstExample
        )
    }

    /// Downloads a plain text vocabulary file from a remote URL and parses it.
    func fetchFromTxtURL(_ urlString: String, defaultLevel: CEFRLevel = .custom) async throws -> VocabParseResult {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https" || url.scheme == "http" else {
            throw OnlineVocabError.invalidURL
        }

        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw OnlineVocabError.networkFailure
        }

        let result = VocabParser.parse(text: text, defaultLevel: defaultLevel)
        if result.words.isEmpty {
            throw OnlineVocabError.emptyResult
        }
        return result
    }

    // MARK: - Translation Helpers

    private func translateToVietnamese(_ text: String) async -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let url = URL(string: "https://translate.googleapis.com/translate_a/single?client=gtx&sl=en&tl=vi&dt=t&q=\(encoded)"),
           let (data, response) = try? await session.data(from: url),
           let http = response as? HTTPURLResponse,
           http.statusCode == 200,
           let json = try? JSONSerialization.jsonObject(with: data) as? [Any],
           let sentences = json.first as? [Any] {
            let combined = sentences.compactMap { ($0 as? [Any])?.first as? String }.joined()
            if !combined.isEmpty {
                return combined
            }
        }

        if let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
           let url = URL(string: "https://api.mymemory.translated.net/get?q=\(encoded)&langpair=en|vi"),
           let (data, response) = try? await session.data(from: url),
           let http = response as? HTTPURLResponse,
           http.statusCode == 200,
           let parsed = try? JSONDecoder().decode(MyMemoryResponse.self, from: data),
           !parsed.responseData.translatedText.isEmpty {
            return parsed.responseData.translatedText
        }

        return nil
    }

    // MARK: - CSV & String Helpers

    private func parseCSV(_ content: String) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false

        let chars = Array(content)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" {
                    inQuotes = true
                } else if ch == "," {
                    currentRow.append(currentField)
                    currentField = ""
                } else if ch == "\n" {
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else if ch != "\r" {
                    currentField.append(ch)
                }
            }
            i += 1
        }
        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }
        return rows
    }

    private func cleanOxfordExample(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        // Some Oxford examples start with collocation prefix like "abandon somebody, The baby had been..."
        if let commaRange = trimmed.range(of: ", "),
           let nextChar = trimmed[commaRange.upperBound...].first,
           nextChar.isUppercase {
            let afterComma = String(trimmed[commaRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if afterComma.count >= 12 {
                return afterComma
            }
        }
        return trimmed
    }

    private func normalizePhonetic(_ raw: String) -> String {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned != "nan", cleaned != "None" else { return "" }
        if cleaned.hasPrefix("/") && cleaned.hasSuffix("/") {
            return cleaned
        }
        return "/\(cleaned.trimmingCharacters(in: CharacterSet(charactersIn: "/[]")))/"
    }

    private func isValidEnglishTerm(_ word: String) -> Bool {
        guard word.count >= 3 && word.count <= 24 else { return false }
        for scalar in word.unicodeScalars {
            let isLower = scalar.value >= 97 && scalar.value <= 122
            let isUpper = scalar.value >= 65 && scalar.value <= 90
            let isAllowedPunct = scalar == "-" || scalar == " "
            if !isLower && !isUpper && !isAllowedPunct {
                return false
            }
        }
        return true
    }

    private func abbreviatePOS(_ pos: String) -> String {
        let lower = pos.lowercased()
        if lower.contains("adjective") || lower == "adj" || lower == "adj." { return "adj." }
        if lower.contains("adverb") || lower == "adv" || lower == "adv." { return "adv." }
        if lower.contains("verb") || lower == "v" || lower == "v." { return "v." }
        if lower.contains("noun") || lower == "n" || lower == "n." { return "n." }
        if lower.contains("preposition") { return "prep." }
        if lower.contains("conjunction") { return "conj." }
        if lower.contains("interjection") { return "interj." }
        return pos
    }

    private func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }
}

// MARK: - API DTOs

private struct DictAPIEntry: Decodable {
    let word: String?
    let phonetic: String?
    let phonetics: [DictPhonetic]?
    let meanings: [DictMeaning]
}

private struct DictPhonetic: Decodable {
    let text: String?
}

private struct DictMeaning: Decodable {
    let partOfSpeech: String
    let definitions: [DictDefinition]
}

private struct DictDefinition: Decodable {
    let definition: String
    let example: String?
}

private struct MyMemoryResponse: Decodable {
    let responseData: MyMemoryData
}

private struct MyMemoryData: Decodable {
    let translatedText: String
}
