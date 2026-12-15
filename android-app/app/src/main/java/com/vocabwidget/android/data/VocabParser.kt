package com.vocabwidget.android.data

data class VocabParseResult(
    val words: List<VocabWord>,
    val skippedLines: List<String>
)

/**
 * Parses manual input or .txt files following:
 *   Từ vựng ( loại từ ) : nghĩa của từ
 * Optional detail/example after `-` or `|`:
 *   Eloquent (adj.) : Hùng biện - Diễn đạt lưu loát, cuốn hút và đầy sức thuyết phục.
 */
object VocabParser {
    private val leadingMarkerRegex = Regex("""^(?:\d+[.)]\s+|[-•*]\s+)""")
    private val phoneticRegex = Regex("""/[^/]+/""")
    private val detailSeparators = listOf(" | ", "|", " — ", " – ", " - ")

    fun parse(text: String, defaultLevel: CEFRLevel = CEFRLevel.CUSTOM): VocabParseResult {
        val normalized = text
            .removePrefix("\uFEFF")
            .replace("\r\n", "\n")
            .replace("\r", "\n")

        val parsed = mutableListOf<VocabWord>()
        val skipped = mutableListOf<String>()

        for (rawLine in normalized.split("\n")) {
            val trimmed = rawLine.trim()
            if (trimmed.isEmpty() || trimmed.startsWith("#") || trimmed.startsWith("//")) {
                continue
            }
            val cleaned = leadingMarkerRegex.replace(trimmed, "").trim()
            val vocab = parseSingleLine(cleaned, defaultLevel)
            if (vocab != null) {
                parsed.add(vocab)
            } else {
                skipped.add(trimmed)
            }
        }

        return VocabParseResult(parsed, skipped)
    }

    fun parseSingleLine(line: String, level: CEFRLevel = CEFRLevel.CUSTOM): VocabWord? {
        val colonIdx = line.indexOfFirst { it == ':' || it == '：' }
        if (colonIdx <= 0) return null

        var leftPart = line.substring(0, colonIdx).trim()
        val rightPart = line.substring(colonIdx + 1).trim()
        if (leftPart.isEmpty() || rightPart.isEmpty()) return null

        var phonetic = ""
        val phoneticMatch = phoneticRegex.find(leftPart)
        if (phoneticMatch != null) {
            phonetic = phoneticMatch.value
            leftPart = leftPart.removeRange(phoneticMatch.range).trim()
        }

        var pos = ""
        val openIdx = leftPart.lastIndexOf('(')
        val closeIdx = leftPart.lastIndexOf(')')
        if (openIdx >= 0 && closeIdx > openIdx) {
            pos = leftPart.substring(openIdx + 1, closeIdx).trim()
            leftPart = leftPart.substring(0, openIdx).trim()
        }

        if (leftPart.isEmpty()) return null

        var meaning = rightPart
        var detail = ""
        for (sep in detailSeparators) {
            val idx = rightPart.indexOf(sep)
            if (idx > 0) {
                meaning = rightPart.substring(0, idx).trim()
                detail = rightPart.substring(idx + sep.length).trim()
                break
            }
        }

        if (meaning.isEmpty()) return null

        return VocabWord(
            word = leftPart,
            partOfSpeech = normalizePartOfSpeech(pos),
            meaning = meaning,
            detail = detail,
            phonetic = phonetic,
            level = level
        )
    }

    fun exportToTxt(words: List<VocabWord>): String {
        return words.joinToString("\n") { item ->
            val head = if (item.partOfSpeech.isBlank()) item.word else "${item.word} (${item.partOfSpeech})"
            if (item.detail.isBlank()) {
                "$head : ${item.meaning}"
            } else {
                "$head : ${item.meaning} - ${item.detail}"
            }
        }
    }

    private fun normalizePartOfSpeech(raw: String): String {
        return when (raw.trim().lowercase()) {
            "n", "n.", "noun", "danh từ" -> "n."
            "v", "v.", "verb", "động từ" -> "v."
            "adj", "adj.", "adjective", "tính từ" -> "adj."
            "adv", "adv.", "adverb", "trạng từ" -> "adv."
            "prep", "prep.", "preposition" -> "prep."
            "conj", "conj.", "conjunction" -> "conj."
            "idiom", "thành ngữ" -> "idiom"
            "phr.v", "phrasal verb", "cụm động từ" -> "phr.v"
            else -> raw.trim()
        }
    }
}
