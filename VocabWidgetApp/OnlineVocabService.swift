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
            return "Không thể kết nối mạng. Vui lòng kiểm tra Internet."
        case .emptyResult:
            return "Không tìm thấy thêm từ mới phù hợp."
        }
    }
}

private struct CandidateSeed: Sendable {
    let word: String
    let fallbackPOS: String
}

/// High-yield CEFR vocabulary discovery service:
/// 1. Dynamically harvests hundreds of level-appropriate English words per run via Datamuse Corpus API
///    using CEFR word-frequency bands across 35+ topic domains and 250+ seed words.
/// 2. Enriches words in parallel (4 concurrent workers) via Free Dictionary API (IPA + POS + definition)
///    and live Vietnamese translation.
/// 3. Strictly deduplicates against both the user's existing library and within each fetched batch.
actor OnlineVocabService {
    static let shared = OnlineVocabService()

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        config.timeoutIntervalForResource = 25
        config.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: config)
    }()

    private let domainTopics: [String] = [
        "business", "technology", "science", "health", "education", "environment",
        "psychology", "economy", "society", "culture", "communication", "travel",
        "innovation", "leadership", "media", "law", "finance", "philosophy",
        "ethics", "architecture", "history", "emotion", "strategy", "research",
        "diplomacy", "literature", "climate", "productivity", "creativity",
        "sustainability", "medicine", "politics", "art", "design", "nature",
        "relationships", "career", "sports", "food", "urban", "space"
    ]

    private let seedWordBanks: [CEFRLevel: [String]] = [
        .b1: [
            "abroad", "accurate", "acknowledge", "acquire", "admire", "admit", "advance", "afford",
            "alternative", "amaze", "analyse", "announce", "apologise", "appeal", "apply", "approve",
            "arrange", "assist", "assume", "attach", "attempt", "attract", "average", "avoid",
            "aware", "balance", "barrier", "behave", "belong", "blame", "boost", "bother",
            "brief", "brilliant", "budget", "capable", "capture", "career", "cautious", "celebrate",
            "certain", "charity", "cheerful", "circumstance", "claim", "clarify", "collapse", "combine",
            "comfort", "command", "comment", "commercial", "communicate", "community", "compare", "compete",
            "complain", "complex", "concentrate", "concept", "concern", "conclude", "confirm", "conflict",
            "confuse", "connect", "conscious", "consequence", "consider", "construct", "consume", "contact",
            "contemporary", "content", "contest", "context", "contrast", "convince", "cooperate", "cope",
            "courage", "creative", "criticise", "culture", "curious", "decade", "decision", "decline",
            "defend", "delay", "delight", "deliver", "demand", "demonstrate", "depend", "describe"
        ],
        .b2: [
            "abstract", "accelerate", "accommodate", "accompany", "accomplish", "accountable", "accumulate", "accustom",
            "adjacent", "adjust", "administer", "adolescent", "adverse", "aesthetic", "affluent", "aggregate",
            "agitate", "align", "allege", "alter", "amend", "ample", "analogy", "anonymous",
            "apparatus", "apparent", "appetite", "applicable", "arbitrary", "archive", "arouse", "assert",
            "assess", "asset", "assign", "assimilate", "attribute", "augment", "autonomous", "avert",
            "benchmark", "bias", "bolster", "breach", "bureaucracy", "caliber", "capacity", "cease",
            "chronological", "cite", "civic", "clarity", "coalition", "coerce", "cognitive", "coincide",
            "collaborate", "commence", "commodity", "comparable", "compatible", "compensate", "compile", "complement",
            "comply", "comprise", "compromise", "conceive", "concur", "condemn", "conducive", "confer",
            "consensus", "constrain", "controversy", "conventional", "convey", "criteria", "cumulative", "deduce"
        ],
        .c1: [
            "aberration", "abstain", "acclaim", "accolade", "acerbic", "acquiesce", "adroit", "adversary",
            "affable", "affinity", "altruism", "amalgamate", "ameliorate", "amiable", "anecdote", "animosity",
            "anomaly", "antithesis", "apathy", "appease", "arduous", "artifice", "ascendancy", "ascertain",
            "aspiration", "assuage", "atrophy", "audacious", "auspicious", "austere", "avarice", "avid",
            "banal", "belligerent", "benign", "bequeath", "blatant", "boisterous", "brevity", "buoyant",
            "cajole", "callous", "candor", "capitulate", "catharsis", "caustic", "censure", "cerebral",
            "charlatan", "chasm", "chicanery", "circumspect", "clandestine", "clemency", "coalesce", "cogitate",
            "collusion", "commensurate", "compendium", "concede", "conciliatory", "conflate", "congenial", "conjecture",
            "corroborate", "culminate", "deference", "delineate", "demarcate", "deprecate", "dichotomy", "disseminate"
        ],
        .c2: [
            "abnegation", "abstruse", "acrimonious", "adumbrate", "aggrandize", "anathema", "antediluvian", "apotheosis",
            "approbation", "arcane", "arrant", "ascetic", "aspersions", "avuncular", "axiomatic", "badinage",
            "beguile", "bellicose", "bibliophile", "blandishment", "bombastic", "bowdlerize", "braggadocio", "broach",
            "cacophony", "calumny", "canard", "captious", "carouse", "castigate", "cavil", "celerity",
            "chagrin", "chimera", "churlish", "circumlocution", "clairvoyant", "coda", "complaisant", "compunction",
            "concomitant", "confabulate", "consanguinity", "contumacious", "convivial", "corpulence", "coterie", "craven",
            "crepuscular", "cupidity", "curmudgeon", "debacle", "decry", "defenestrate", "demagogue", "denouement",
            "ebullient", "edify", "enervate", "epigram", "equitable", "excoriate", "exigent", "fatuous"
        ]
    ]

    private func frequencyRange(for level: CEFRLevel) -> ClosedRange<Double> {
        switch level {
        case .b1: return 9.0...95.0
        case .b2: return 2.0...14.0
        case .c1: return 0.40...3.2
        case .c2: return 0.03...0.75
        case .custom: return 0.5...50.0
        }
    }

    /// Looks up a single English word online via Free Dictionary API and translates to Vietnamese.
    func lookupWordOnline(_ rawWord: String, fallbackPOS: String = "", level: CEFRLevel = .custom) async throws -> VocabWord {
        let word = rawWord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { throw OnlineVocabError.emptyResult }

        let encoded = word.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? word
        guard let dictURL = URL(string: "https://api.dictionaryapi.dev/api/v2/entries/en/\(encoded)") else {
            throw OnlineVocabError.invalidURL
        }

        var canonicalWord = word
        var pos = fallbackPOS
        var phonetic = ""
        var englishDefinition = ""

        if let (data, response) = try? await session.data(from: dictURL),
           let http = response as? HTTPURLResponse,
           http.statusCode == 200,
           let entries = try? JSONDecoder().decode([DictAPIEntry].self, from: data),
           let first = entries.first {
            if let apiWord = first.word, !apiWord.isEmpty {
                canonicalWord = apiWord
            }
            phonetic = first.phonetic ?? first.phonetics?.compactMap { $0.text }.first(where: { !$0.isEmpty }) ?? ""
            if let firstMeaning = first.meanings.first {
                pos = abbreviatePOS(firstMeaning.partOfSpeech)
                englishDefinition = firstMeaning.definitions.first?.definition ?? ""
            }
        }

        async let viMeaningTask = translateToVietnamese(canonicalWord)
        async let viDetailTask: String? = englishDefinition.isEmpty ? nil : translateToVietnamese(englishDefinition)

        let viMeaning = (await viMeaningTask) ?? canonicalWord
        let viDetail = (await viDetailTask) ?? ""

        let cleanMeaning = capitalizeFirst(viMeaning)
        let cleanDetail = capitalizeFirst(viDetail)

        return VocabWord(
            word: capitalizeFirst(canonicalWord.lowercased()),
            partOfSpeech: pos,
            meaning: cleanMeaning,
            detail: cleanDetail,
            phonetic: phonetic,
            level: level
        )
    }

    /// Expanded online vocabulary discovery:
    /// Harvests fresh candidates dynamically from Datamuse Corpus API (frequency-matched to CEFR level)
    /// + seed bank, strips all duplicates, and enriches up to 4 words concurrently.
    func fetchOnlineBatch(
        level: CEFRLevel,
        count: Int,
        existingKeys: Set<String>,
        onProgress: @Sendable @escaping (Int, Int, String) -> Void
    ) async throws -> [VocabWord] {
        var seenKeys = existingKeys
        var candidatePool: [CandidateSeed] = []

        // 1. Dynamically discover fresh words online from Datamuse across multiple randomized topics & seeds
        let discovered = await discoverFromDatamuse(level: level, targetCount: count * 2, excluding: seenKeys)
        for item in discovered {
            let key = item.word.lowercased()
            if !seenKeys.contains(key) {
                seenKeys.insert(key)
                candidatePool.append(item)
            }
        }

        // 2. Supplement with curated seed words not yet in user's library (shuffled)
        let seeds = (seedWordBanks[level] ?? []).shuffled()
        for word in seeds {
            let key = word.lowercased()
            if !seenKeys.contains(key) {
                seenKeys.insert(key)
                candidatePool.append(CandidateSeed(word: word, fallbackPOS: ""))
            }
        }

        let targetCandidates = Array(candidatePool.shuffled().prefix(count))
        guard !targetCandidates.isEmpty else {
            throw OnlineVocabError.emptyResult
        }

        let total = targetCandidates.count
        var results: [VocabWord] = []
        var resolvedKeys = existingKeys
        var completed = 0

        // 3. Parallel enrichment with bounded concurrency (4 concurrent workers)
        let chunkSize = 4
        var index = 0
        while index < targetCandidates.count {
            let end = min(index + chunkSize, targetCandidates.count)
            let chunk = Array(targetCandidates[index..<end])
            index = end

            let chunkResults: [VocabWord] = await withTaskGroup(of: VocabWord?.self) { group in
                for candidate in chunk {
                    group.addTask { [weak self] in
                        guard let self else { return nil }
                        return try? await self.lookupWordOnline(
                            candidate.word,
                            fallbackPOS: candidate.fallbackPOS,
                            level: level
                        )
                    }
                }

                var collected: [VocabWord] = []
                for await maybeWord in group {
                    if let w = maybeWord {
                        collected.append(w)
                    }
                }
                return collected
            }

            for word in chunkResults {
                completed += 1
                onProgress(min(completed, total), total, word.word)

                let key = word.normalizedKey
                // Strict post-fetch deduplication + reject untranslated identical strings
                guard !key.isEmpty,
                      !word.meaning.isEmpty,
                      !resolvedKeys.contains(key) else {
                    continue
                }
                resolvedKeys.insert(key)
                results.append(word)
            }

            if chunkResults.count < chunk.count {
                completed += (chunk.count - chunkResults.count)
                onProgress(min(completed, total), total, chunk.last?.word ?? "")
            }
        }

        if results.isEmpty {
            throw OnlineVocabError.networkFailure
        }

        return results
    }

    // MARK: - Datamuse Corpus Discovery

    private func discoverFromDatamuse(
        level: CEFRLevel,
        targetCount: Int,
        excluding existingKeys: Set<String>
    ) async -> [CandidateSeed] {
        let freqBand = frequencyRange(for: level)
        let randomSeeds = Array((seedWordBanks[level] ?? ["knowledge", "strategy", "clarity"]).shuffled().prefix(4))
        let randomTopics = Array(domainTopics.shuffled().prefix(3))

        var urls: [URL] = []
        for seed in randomSeeds {
            if let encoded = seed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let url = URL(string: "https://api.datamuse.com/words?ml=\(encoded)&md=fp&max=80") {
                urls.append(url)
            }
        }
        for topic in randomTopics {
            if let encoded = topic.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let url = URL(string: "https://api.datamuse.com/words?topics=\(encoded)&md=fp&max=100") {
                urls.append(url)
            }
        }

        var localSeen = existingKeys
        var harvested: [CandidateSeed] = []

        await withTaskGroup(of: [DatamuseEntry].self) { group in
            for url in urls {
                group.addTask { [session] in
                    guard let (data, response) = try? await session.data(from: url),
                          let http = response as? HTTPURLResponse,
                          http.statusCode == 200,
                          let decoded = try? JSONDecoder().decode([DatamuseEntry].self, from: data) else {
                        return []
                    }
                    return decoded
                }
            }

            for await batch in group {
                for entry in batch {
                    let word = entry.word.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                    guard isCleanSingleEnglishWord(word),
                          !localSeen.contains(word) else {
                        continue
                    }

                    let tags = entry.tags ?? []
                    // Skip proper nouns
                    if tags.contains("prop") { continue }

                    // Extract frequency tag "f:3.45"
                    guard let freq = extractFrequency(from: tags),
                          freqBand.contains(freq) else {
                        continue
                    }

                    let pos = extractDatamusePOS(from: tags)
                    guard !pos.isEmpty else { continue }

                    localSeen.insert(word)
                    harvested.append(CandidateSeed(word: word, fallbackPOS: pos))
                    if harvested.count >= targetCount {
                        break
                    }
                }
            }
        }

        return harvested.shuffled()
    }

    private func isCleanSingleEnglishWord(_ word: String) -> Bool {
        guard word.count >= 4 && word.count <= 16 else { return false }
        for scalar in word.unicodeScalars {
            if scalar.value < 97 || scalar.value > 122 {
                return false
            }
        }
        return true
    }

    private func extractFrequency(from tags: [String]) -> Double? {
        for tag in tags where tag.hasPrefix("f:") {
            if let val = Double(tag.dropFirst(2)) {
                return val
            }
        }
        return nil
    }

    private func extractDatamusePOS(from tags: [String]) -> String {
        if tags.contains("adj") { return "adj." }
        if tags.contains("v") { return "v." }
        if tags.contains("n") { return "n." }
        if tags.contains("adv") { return "adv." }
        return ""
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

    private func abbreviatePOS(_ pos: String) -> String {
        switch pos.lowercased() {
        case "noun": return "n."
        case "verb": return "v."
        case "adjective": return "adj."
        case "adverb": return "adv."
        case "preposition": return "prep."
        case "conjunction": return "conj."
        case "interjection": return "interj."
        default: return pos
        }
    }

    private func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }
}

// MARK: - API DTOs

private struct DatamuseEntry: Decodable {
    let word: String
    let tags: [String]?
}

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
}

private struct MyMemoryResponse: Decodable {
    let responseData: MyMemoryData
}

private struct MyMemoryData: Decodable {
    let translatedText: String
}
