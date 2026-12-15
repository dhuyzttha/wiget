import Foundation

public struct VocabParseResult {
    public let words: [VocabWord]
    public let skippedLines: [String]
}

/// Parses manual input or .txt files following:
///   Từ vựng ( loại từ ) : nghĩa của từ
/// Optional detail/example after `-` or `|`:
///   Eloquent (adj.) : Hùng biện - Diễn đạt lưu loát, cuốn hút và đầy sức thuyết phục.
/// Also accepts lines without part of speech:
///   Eloquent : Hùng biện
public enum VocabParser {
    public static func parse(text: String, defaultLevel: CEFRLevel = .custom) -> VocabParseResult {
        let cleanedText = text
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var parsed: [VocabWord] = []
        var skipped: [String] = []

        for rawLine in cleanedText.components(separatedBy: "\n") {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix("//") {
                continue
            }

            // Strip optional list numbering like "1. " or "12) " or "- "
            let line = stripLeadingListMarker(trimmed)

            if let vocab = parseSingleLine(line, level: defaultLevel) {
                parsed.append(vocab)
            } else {
                skipped.append(trimmed)
            }
        }

        return VocabParseResult(words: parsed, skippedLines: skipped)
    }

    public static func parseSingleLine(_ line: String, level: CEFRLevel = .custom) -> VocabWord? {
        // Split on the first colon (":" or full-width "：")
        let colonIndex = line.firstIndex(where: { $0 == ":" || $0 == "：" })
        guard let splitIdx = colonIndex else { return nil }

        let leftPart = String(line[..<splitIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
        let rightPart = String(line[line.index(after: splitIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)

        guard !leftPart.isEmpty, !rightPart.isEmpty else { return nil }

        // Extract optional (part of speech) and optional /phonetic/ from leftPart
        var wordText = leftPart
        var posText = ""
        var phoneticText = ""

        if let slashRange = extractPhonetic(from: wordText) {
            phoneticText = slashRange.phonetic
            wordText = slashRange.remaining
        }

        if let openParen = wordText.lastIndex(of: "("),
           let closeParen = wordText.lastIndex(of: ")"),
           openParen < closeParen {
            posText = String(wordText[wordText.index(after: openParen)..<closeParen])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            wordText = String(wordText[..<openParen])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        guard !wordText.isEmpty else { return nil }

        // Split rightPart into meaning + optional detail using " | " or " - " or " — "
        var meaningText = rightPart
        var detailText = ""

        for separator in [" | ", "|", " — ", " – ", " - "] {
            if let range = rightPart.range(of: separator) {
                meaningText = String(rightPart[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                detailText = String(rightPart[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }

        guard !meaningText.isEmpty else { return nil }

        return VocabWord(
            word: wordText,
            partOfSpeech: normalizePartOfSpeech(posText),
            meaning: meaningText,
            detail: detailText,
            phonetic: phoneticText,
            level: level
        )
    }

    public static func exportToTxt(words: [VocabWord]) -> String {
        words.map { item in
            let head: String
            if item.partOfSpeech.isEmpty {
                head = item.word
            } else {
                head = "\(item.word) (\(item.partOfSpeech))"
            }
            if item.detail.isEmpty {
                return "\(head) : \(item.meaning)"
            } else {
                return "\(head) : \(item.meaning) - \(item.detail)"
            }
        }.joined(separator: "\n")
    }

    private static func stripLeadingListMarker(_ line: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"^(?:\d+[\.\)]\s+|[-•*]\s+)"#) else {
            return line
        }
        let range = NSRange(line.startIndex..., in: line)
        return regex.stringByReplacingMatches(in: line, range: range, withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractPhonetic(from text: String) -> (phonetic: String, remaining: String)? {
        guard let regex = try? NSRegularExpression(pattern: #"/[^/]+/"#) else { return nil }
        let nsRange = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: nsRange),
              let range = Range(match.range, in: text) else {
            return nil
        }
        let phonetic = String(text[range])
        var remaining = text
        remaining.removeSubrange(range)
        return (phonetic, remaining.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func normalizePartOfSpeech(_ raw: String) -> String {
        let lower = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        switch lower {
        case "n", "n.", "noun", "danh từ": return "n."
        case "v", "v.", "verb", "động từ": return "v."
        case "adj", "adj.", "adjective", "tính từ": return "adj."
        case "adv", "adv.", "adverb", "trạng từ": return "adv."
        case "prep", "prep.", "preposition": return "prep."
        case "conj", "conj.", "conjunction": return "conj."
        case "idiom", "thành ngữ": return "idiom"
        case "phr.v", "phrasal verb", "cụm động từ": return "phr.v"
        default: return raw
        }
    }
}
