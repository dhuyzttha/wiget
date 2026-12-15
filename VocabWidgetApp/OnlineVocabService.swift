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
            return "Không tìm thấy từ vựng phù hợp."
        }
    }
}

/// Fetches CEFR (B1, B2, C1, C2) vocabulary online using Free Dictionary API + live Vietnamese translation,
/// and supports direct raw .txt URL imports.
actor OnlineVocabService {
    static let shared = OnlineVocabService()

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 30
        return URLSession(configuration: config)
    }()

    // Extended authentic Oxford/IELTS CEFR word pools beyond the bundled starter dataset
    // so users can pull fresh words online, enrich them with IPA + live definitions + Vietnamese meanings.
    private let onlineCEFRWordBanks: [CEFRLevel: [String]] = [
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
            "contemporary", "content", "contest", "context", "contrast", "convince", "cooperate", "cope"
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
            "comply", "comprise", "compromise", "conceive", "concur", "condemn", "conducive", "confer"
        ],
        .c1: [
            "aberration", "abstain", "acclaim", "accolade", "acerbic", "acquiesce", "adroit", "adversary",
            "affable", "affinity", "altruism", "amalgamate", "ameliorate", "amiable", "anecdote", "animosity",
            "anomaly", "antithesis", "apathy", "appease", "arduous", "artifice", "ascendancy", "ascertain",
            "aspiration", "assuage", "atrophy", "audacious", "auspicious", "austere", "avarice", "avid",
            "banal", "belligerent", "benign", "bequeath", "blatant", "boisterous", "brevity", "buoyant",
            "cajole", "callous", "candor", "capitulate", "catharsis", "caustic", "censure", "cerebral",
            "charlatan", "chasm", "chicanery", "circumspect", "clandestine", "clemency", "coalesce", "cogitate",
            "collusion", "commensurate", "compendium", "concede", "conciliatory", "conflate", "congenial", "conjecture"
        ],
        .c2: [
            "abnegation", "abstruse", "acrimonious", "adumbrate", "aggrandize", "anathema", "antediluvian", "apotheosis",
            "approbation", "arcane", "arrant", "ascetic", "aspersions", "avuncular", "axiomatic", "badinage",
            "beguile", "bellicose", "bibliophile", "blandishment", "bombastic", "bowdlerize", "braggadocio", "broach",
            "cacophony", "calumny", "canard", "captious", "carouse", "castigate", "cavil", "celerity",
            "chagrin", "chimera", "churlish", "circumlocution", "clairvoyant", "coda", "complaisant", "compunction",
            "concomitant", "confabulate", "consanguinity", "contumacious", "convivial", "corpulence", "coterie", "craven",
            "crepuscular", "cupidity", "curmudgeon", "debacle", "decry", "defenestrate", "demagogue", "denouement"
        ]
    ]

    /// Looks up a single English word online via Free Dictionary API and translates to Vietnamese.
    func lookupWordOnline(_ rawWord: String, level: CEFRLevel = .custom) async throws -> VocabWord {
        let word = rawWord.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else { throw OnlineVocabError.emptyResult }

        let encoded = word.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? word
        guard let dictURL = URL(string: "https://api.dictionaryapi.dev/api/v2/entries/en/\(encoded)") else {
            throw OnlineVocabError.invalidURL
        }

        var pos = ""
        var phonetic = ""
        var englishDefinition = ""

        if let (data, response) = try? await session.data(from: dictURL),
           let http = response as? HTTPURLResponse,
           http.statusCode == 200,
           let entries = try? JSONDecoder().decode([DictAPIEntry].self, from: data),
           let first = entries.first {
            phonetic = first.phonetic ?? first.phonetics?.compactMap { $0.text }.first(where: { !$0.isEmpty }) ?? ""
            if let firstMeaning = first.meanings.first {
                pos = abbreviatePOS(firstMeaning.partOfSpeech)
                englishDefinition = firstMeaning.definitions.first?.definition ?? ""
            }
        }

        let viMeaning = await translateToVietnamese(word) ?? word
        let viDetail: String
        if !englishDefinition.isEmpty {
            viDetail = await translateToVietnamese(englishDefinition) ?? englishDefinition
        } else {
            viDetail = ""
        }

        return VocabWord(
            word: word.prefix(1).uppercased() + word.dropFirst().lowercased(),
            partOfSpeech: pos,
            meaning: capitalizeFirst(viMeaning),
            detail: capitalizeFirst(viDetail),
            phonetic: phonetic,
            level: level
        )
    }

    /// Fetches a batch of fresh words for the chosen CEFR level (B1/B2/C1/C2) directly from the internet,
    /// skipping words already in the user's library, and streams progress back to the UI.
    func fetchOnlineBatch(
        level: CEFRLevel,
        count: Int,
        existingKeys: Set<String>,
        onProgress: @Sendable @escaping (Int, Int, String) -> Void
    ) async throws -> [VocabWord] {
        let pool = (onlineCEFRWordBanks[level] ?? []).shuffled()
        let candidates = pool.filter { !existingKeys.contains($0.lowercased()) }
        let targetWords = Array(candidates.prefix(count))

        guard !targetWords.isEmpty else {
            throw OnlineVocabError.emptyResult
        }

        var results: [VocabWord] = []
        let total = targetWords.count

        for (index, word) in targetWords.enumerated() {
            onProgress(index + 1, total, word)
            if let fetched = try? await lookupWordOnline(word, level: level),
               !fetched.meaning.isEmpty {
                results.append(fetched)
            }
        }

        if results.isEmpty {
            throw OnlineVocabError.networkFailure
        }

        return results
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

        // Primary: Google Translate lightweight endpoint (accurate Vietnamese)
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

        // Fallback: MyMemory free translation API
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
