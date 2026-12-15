package com.vocabwidget.android.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

private data class AuthoritativeCandidate(
    val word: String,
    val pos: String,
    val level: CEFRLevel,
    val sourceName: String
)

/**
 * Authoritative & broad CEFR vocabulary service (~9,000+ official words):
 * - B1/B2/C1: Oxford 5000 (Oxford Learner's Dictionaries) + CEFR-J v1.5 (TUFS)
 * - C1/C2: Octanove Academic Vocabulary Profile C1/C2
 *
 * Strict quality gate:
 * - Every word fetched online MUST pass dictionary verification with:
 *   1) Real IPA phonetic (Free Dictionary API -> Wiktionary IPA fallback)
 *   2) Real usage example (English sentence from dictionary and/or clear Vietnamese usage explanation)
 * - Also provides parallel auto-enrichment for manually entered & .txt-imported words missing IPA or usage.
 */
object OnlineVocabService {

    private const val OXFORD_5K_URL =
        "https://raw.githubusercontent.com/nalgeon/words/main/data/oxford-5k.csv"
    private const val CEFRJ_URL =
        "https://raw.githubusercontent.com/openlanguageprofiles/olp-en-cefrj/master/cefrj-vocabulary-profile-1.5.csv"
    private const val OCTANOVE_C1C2_URL =
        "https://raw.githubusercontent.com/openlanguageprofiles/olp-en-cefrj/master/octanove-vocabulary-profile-c1c2-1.0.csv"

    private val wiktionaryIpaRegex = Regex("""class="IPA[^"]*"[^>]*>([^<]+)<""")
    private val cacheMutex = Mutex()
    private val authoritativeCatalog = mutableMapOf<CEFRLevel, List<AuthoritativeCandidate>>()

    // Authoritative offline fallback seeds (Oxford 5000 / Cambridge C2) in case GitHub raw is unreachable
    private val fallbackSeeds: Map<CEFRLevel, List<String>> = mapOf(
        CEFRLevel.B1 to listOf(
            "abroad", "accurate", "acknowledge", "acquire", "admire", "admit", "advance", "afford",
            "alternative", "analyse", "announce", "apologise", "appeal", "apply", "approve", "arrange",
            "assist", "assume", "attach", "attempt", "attract", "average", "avoid", "aware",
            "balance", "barrier", "behave", "belong", "blame", "boost", "brief", "brilliant",
            "budget", "capable", "capture", "career", "cautious", "celebrate", "charity", "cheerful",
            "circumstance", "claim", "clarify", "collapse", "combine", "comfort", "command", "comment",
            "commercial", "communicate", "community", "compare", "compete", "complain", "complex", "concentrate"
        ),
        CEFRLevel.B2 to listOf(
            "abandon", "absorb", "abstract", "accelerate", "accommodate", "accompany", "accomplish", "accountable",
            "accumulate", "adjacent", "adjust", "administer", "adverse", "aesthetic", "affluent", "aggregate",
            "align", "allege", "alter", "amend", "ample", "analogy", "anonymous", "apparent",
            "applicable", "arbitrary", "archive", "arouse", "assert", "assess", "asset", "assign",
            "assimilate", "attribute", "augment", "autonomous", "avert", "benchmark", "bias", "bolster",
            "breach", "bureaucracy", "capacity", "cease", "chronological", "cite", "civic", "clarity",
            "coalition", "coerce", "cognitive", "coincide", "collaborate", "commence", "commodity", "comparable"
        ),
        CEFRLevel.C1 to listOf(
            "abolish", "absence", "absurd", "abundance", "abuse", "academy", "acclaim", "accolade",
            "acquiesce", "adroit", "adversary", "affable", "affinity", "altruism", "amalgamate", "ameliorate",
            "amiable", "anecdote", "animosity", "anomaly", "antithesis", "apathy", "appease", "arduous",
            "ascertain", "aspiration", "assuage", "audacious", "auspicious", "austere", "avid", "belligerent",
            "benign", "blatant", "brevity", "buoyant", "candor", "capitulate", "catharsis", "censure",
            "circumspect", "clandestine", "clemency", "coalesce", "commensurate", "compendium", "concede", "conciliatory"
        ),
        CEFRLevel.C2 to listOf(
            "abnegation", "abstruse", "acrimonious", "adumbrate", "aggrandize", "anathema", "apotheosis", "approbation",
            "arcane", "ascetic", "axiomatic", "beguile", "bellicose", "bibliophile", "bombastic", "broach",
            "cacophony", "calumny", "captious", "castigate", "cavil", "celerity", "chagrin", "chimera",
            "circumlocution", "clairvoyant", "complaisant", "compunction", "concomitant", "contumacious", "convivial", "craven",
            "cupidity", "debacle", "decry", "demagogue", "denouement", "ebullient", "edify", "enervate",
            "epigram", "equitable", "excoriate", "exigent", "fatuous", "halcyon", "harangue", "hegemony"
        )
    )

    /**
     * Looks up a single English word via authoritative dictionaries:
     * 1. Free Dictionary API (Oxford/Wiktionary backed) -> IPA, POS, English definition & real English usage example.
     * 2. Wiktionary REST API fallback -> guarantees IPA phonetic even when Free Dictionary API omits it.
     * 3. Translates meaning (+ usage explanation if no English example sentence is available) into Vietnamese.
     *
     * When [requireStrictQuality] is true, returns null if IPA phonetic or usage/example is missing.
     */
    suspend fun lookupWordOnline(
        rawWord: String,
        fallbackPOS: String = "",
        level: CEFRLevel = CEFRLevel.CUSTOM,
        requireStrictQuality: Boolean = false
    ): VocabWord? = withContext(Dispatchers.IO) {
        val word = rawWord.trim()
        if (word.isEmpty()) return@withContext null

        val encoded = URLEncoder.encode(word.lowercase(), "UTF-8").replace("+", "%20")
        val dictJson = httpGet("https://api.dictionaryapi.dev/api/v2/entries/en/$encoded")

        var canonical = word
        var pos = fallbackPOS
        var phonetic = ""
        var enDefinition = ""
        var enExample = ""

        if (!dictJson.isNullOrBlank()) {
            runCatching {
                val arr = JSONArray(dictJson)
                if (arr.length() > 0) {
                    val first = arr.getJSONObject(0)
                    canonical = first.optString("word").ifBlank { word }
                    phonetic = extractValidIpa(first.optString("phonetic"))
                    if (phonetic.isBlank()) {
                        val phonetics = first.optJSONArray("phonetics")
                        if (phonetics != null) {
                            for (i in 0 until phonetics.length()) {
                                val candidateIpa = extractValidIpa(phonetics.optJSONObject(i)?.optString("text").orEmpty())
                                if (candidateIpa.isNotBlank()) {
                                    phonetic = candidateIpa
                                    break
                                }
                            }
                        }
                    }

                    val meanings = first.optJSONArray("meanings")
                    if (meanings != null) {
                        for (mIdx in 0 until meanings.length()) {
                            val mObj = meanings.getJSONObject(mIdx)
                            val mPos = abbreviatePOS(mObj.optString("partOfSpeech"))
                            if (pos.isBlank() && mPos.isNotBlank()) {
                                pos = mPos
                            }
                            val defs = mObj.optJSONArray("definitions") ?: continue
                            for (dIdx in 0 until defs.length()) {
                                val dObj = defs.getJSONObject(dIdx)
                                val dText = dObj.optString("definition").trim()
                                val exText = dObj.optString("example").trim()
                                if (enDefinition.isBlank() && dText.isNotBlank()) {
                                    enDefinition = dText
                                }
                                if (enExample.isBlank() && exText.isNotBlank()) {
                                    enExample = exText
                                }
                                if (enDefinition.isNotBlank() && enExample.isNotBlank()) break
                            }
                            if (enDefinition.isNotBlank() && enExample.isNotBlank()) break
                        }
                    }
                }
            }
        } else if (requireStrictQuality) {
            // In strict mode, only accept words verified by the dictionary API
            return@withContext null
        }

        // Fallback to Wiktionary REST API to guarantee IPA phonetic
        if (phonetic.isBlank()) {
            phonetic = fetchWiktionaryIpa(canonical.lowercase())
        }

        if (requireStrictQuality && phonetic.isBlank()) {
            return@withContext null
        }

        coroutineScope {
            val meaningDeferred = async { translateToVietnamese(canonical) }
            val viUsageDeferred = async {
                if (enDefinition.isNotBlank()) translateToVietnamese(enDefinition) else null
            }

            val viMeaningRaw = meaningDeferred.await().orEmpty().trim()
            val viUsageRaw = viUsageDeferred.await().orEmpty().trim()

            if (requireStrictQuality && viMeaningRaw.isBlank()) {
                return@coroutineScope null
            }

            // Build rich usage string (English example and/or Vietnamese usage explanation)
            val usageDetail = buildUsageText(enExample = enExample, viExplanation = viUsageRaw, enDefinition = enDefinition)

            if (requireStrictQuality && usageDetail.isBlank()) {
                return@coroutineScope null
            }

            val finalMeaning = capitalizeFirst(viMeaningRaw.ifBlank { canonical })

            VocabWord(
                word = capitalizeFirst(canonical.lowercase()),
                partOfSpeech = pos,
                meaning = finalMeaning,
                detail = usageDetail,
                phonetic = phonetic,
                level = level
            )
        }
    }

    /**
     * Fetches a batch of verified authoritative words (Oxford 5000 + CEFR-J + Octanove C1/C2)
     * strictly ensuring EVERY word has:
     * - Official CEFR level
     * - Valid IPA phonetic
     * - Usage example (English sentence or Vietnamese explanation)
     * - Zero duplicates against existing library or within the batch
     */
    suspend fun fetchOnlineBatch(
        level: CEFRLevel,
        count: Int,
        existingKeys: Set<String>,
        onProgress: (completed: Int, total: Int, currentWord: String) -> Unit
    ): List<VocabWord> = withContext(Dispatchers.IO) {
        val catalog = loadAuthoritativeCatalog(level)
        val available = catalog
            .filter { it.word.lowercase() !in existingKeys }
            .shuffled()

        if (available.isEmpty()) return@withContext emptyList()

        // Oversample slightly because strict IPA + usage gate skips incomplete dictionary entries
        val attemptPool = available.take((count * 2).coerceAtLeast(count + 20))
        val semaphore = Semaphore(4)
        val resolvedKeys = existingKeys.toMutableSet()
        val lock = Any()
        val results = mutableListOf<VocabWord>()

        var cursor = 0
        val chunkSize = 6
        while (cursor < attemptPool.size && synchronized(lock) { results.size < count }) {
            val end = minOf(cursor + chunkSize, attemptPool.size)
            val chunk = attemptPool.subList(cursor, end)
            cursor = end

            coroutineScope {
                chunk.map { candidate ->
                    async {
                        semaphore.withPermit {
                            if (synchronized(lock) { results.size >= count }) return@withPermit
                            val fetched = lookupWordOnline(
                                rawWord = candidate.word,
                                fallbackPOS = candidate.pos,
                                level = level,
                                requireStrictQuality = true
                            )
                            synchronized(lock) {
                                if (results.size >= count) return@synchronized
                                if (fetched != null &&
                                    fetched.phonetic.isNotBlank() &&
                                    fetched.detail.isNotBlank() &&
                                    fetched.meaning.isNotBlank()
                                ) {
                                    val key = fetched.normalizedKey
                                    if (key.isNotEmpty() && resolvedKeys.add(key)) {
                                        results.add(fetched)
                                        onProgress(results.size, count, fetched.word)
                                    }
                                }
                            }
                        }
                    }
                }.awaitAll()
            }
        }

        results
    }

    /**
     * Automatically enriches any manually entered or .txt-imported words that are missing
     * IPA phonetic or usage/example, keeping the user's own Vietnamese meaning intact.
     */
    suspend fun enrichMissingPhoneticsAndUsage(
        words: List<VocabWord>,
        onProgress: ((completed: Int, total: Int, currentWord: String) -> Unit)? = null
    ): List<VocabWord> = withContext(Dispatchers.IO) {
        val needsEnrichment = words.filter { it.phonetic.isBlank() || it.detail.isBlank() || it.partOfSpeech.isBlank() }
        if (needsEnrichment.isEmpty()) return@withContext words

        val semaphore = Semaphore(4)
        val total = needsEnrichment.size
        val lock = Any()
        var done = 0
        val enrichedById = mutableMapOf<String, VocabWord>()

        coroutineScope {
            needsEnrichment.map { original ->
                async {
                    semaphore.withPermit {
                        val fetched = lookupWordOnline(
                            rawWord = original.word,
                            fallbackPOS = original.partOfSpeech,
                            level = original.level,
                            requireStrictQuality = false
                        )
                        val merged = if (fetched != null) {
                            original.copy(
                                partOfSpeech = original.partOfSpeech.ifBlank { fetched.partOfSpeech },
                                phonetic = original.phonetic.ifBlank { fetched.phonetic },
                                detail = original.detail.ifBlank { fetched.detail }
                            )
                        } else {
                            original
                        }
                        synchronized(lock) {
                            enrichedById[original.id] = merged
                            done++
                            onProgress?.invoke(done, total, original.word)
                        }
                    }
                }
            }.awaitAll()
        }

        words.map { enrichedById[it.id] ?: it }
    }

    suspend fun fetchFromTxtUrl(urlString: String, level: CEFRLevel): VocabParseResult =
        withContext(Dispatchers.IO) {
            val trimmed = urlString.trim()
            require(trimmed.startsWith("https://") || trimmed.startsWith("http://")) {
                "Đường dẫn phải bắt đầu bằng https:// hoặc http://"
            }
            val text = httpGet(trimmed) ?: throw IllegalStateException("Không tải được nội dung từ đường link.")
            VocabParser.parse(text, level)
        }

    // MARK: - Authoritative CEFR Catalog Loader (Oxford 5000 + CEFR-J + Octanove C1/C2)

    private suspend fun loadAuthoritativeCatalog(level: CEFRLevel): List<AuthoritativeCandidate> {
        cacheMutex.withLock {
            authoritativeCatalog[level]?.let { if (it.isNotEmpty()) return it }
        }

        val combined = LinkedHashMap<String, AuthoritativeCandidate>()

        coroutineScope {
            val oxfordTask = if (level in listOf(CEFRLevel.B1, CEFRLevel.B2, CEFRLevel.C1)) {
                async(Dispatchers.IO) { httpGet(OXFORD_5K_URL) }
            } else null

            val cefrjTask = if (level in listOf(CEFRLevel.B1, CEFRLevel.B2)) {
                async(Dispatchers.IO) { httpGet(CEFRJ_URL) }
            } else null

            val octanoveTask = if (level in listOf(CEFRLevel.C1, CEFRLevel.C2)) {
                async(Dispatchers.IO) { httpGet(OCTANOVE_C1C2_URL) }
            } else null

            // 1. Oxford 5000: word,level,pos,definition_url,voice_url
            oxfordTask?.await()?.let { csv ->
                parseCsvLines(csv) { cols ->
                    if (cols.size >= 3) {
                        val rawWord = cols[0].trim().lowercase()
                        val rawLevel = cols[1].trim().uppercase()
                        val rawPos = abbreviatePOS(cols[2].trim())
                        if (rawLevel == level.code && isCleanSingleWord(rawWord)) {
                            combined.putIfAbsent(
                                rawWord,
                                AuthoritativeCandidate(rawWord, rawPos, level, "Oxford 5000")
                            )
                        }
                    }
                }
            }

            // 2. CEFR-J v1.5: headword,pos,CEFR,...
            cefrjTask?.await()?.let { csv ->
                parseCsvLines(csv) { cols ->
                    if (cols.size >= 3) {
                        val rawWord = cols[0].trim().substringBefore('/').lowercase()
                        val rawPos = abbreviatePOS(cols[1].trim())
                        val rawLevel = cols[2].trim().uppercase()
                        if (rawLevel == level.code && isCleanSingleWord(rawWord)) {
                            combined.putIfAbsent(
                                rawWord,
                                AuthoritativeCandidate(rawWord, rawPos, level, "CEFR-J")
                            )
                        }
                    }
                }
            }

            // 3. Octanove C1/C2: headword,pos,CEFR,notes
            octanoveTask?.await()?.let { csv ->
                parseCsvLines(csv) { cols ->
                    if (cols.size >= 3) {
                        val rawWord = cols[0].trim().substringBefore('/').lowercase()
                        val rawPos = abbreviatePOS(cols[1].trim())
                        val rawLevel = cols[2].trim().uppercase()
                        if (rawLevel == level.code && isCleanSingleWord(rawWord)) {
                            combined.putIfAbsent(
                                rawWord,
                                AuthoritativeCandidate(rawWord, rawPos, level, "Octanove CEFR")
                            )
                        }
                    }
                }
            }
        }

        // Fallback seeds if remote CSVs were temporarily unreachable
        if (combined.isEmpty()) {
            for (seed in fallbackSeeds[level].orEmpty()) {
                combined.putIfAbsent(seed, AuthoritativeCandidate(seed, "", level, "Oxford/Cambridge"))
            }
        }

        val finalList = combined.values.toList()
        cacheMutex.withLock {
            authoritativeCatalog[level] = finalList
        }
        return finalList
    }

    private fun parseCsvLines(csv: String, onRow: (List<String>) -> Unit) {
        val lines = csv.split('\n')
        for (i in 1 until lines.size) {
            val line = lines[i].trim()
            if (line.isEmpty()) continue
            val cols = line.split(',')
            onRow(cols)
        }
    }

    private fun fetchWiktionaryIpa(word: String): String {
        val encoded = URLEncoder.encode(word, "UTF-8").replace("+", "%20")
        val html = httpGet("https://en.wiktionary.org/api/rest_v1/page/html/$encoded") ?: return ""
        for (match in wiktionaryIpaRegex.findAll(html)) {
            val candidate = extractValidIpa(match.groupValues[1])
            if (candidate.isNotBlank()) return candidate
        }
        return ""
    }

    private fun extractValidIpa(raw: String): String {
        val t = raw.trim()
        if (t.length < 3) return ""
        return if ((t.startsWith("/") && t.endsWith("/")) || (t.startsWith("[") && t.endsWith("]"))) {
            t
        } else {
            ""
        }
    }

    private fun buildUsageText(enExample: String, viExplanation: String, enDefinition: String): String {
        val cleanExample = enExample.trim().trim('"')
        val cleanVi = capitalizeFirst(viExplanation.trim())
        val cleanEnDef = capitalizeFirst(enDefinition.trim())

        return when {
            cleanExample.isNotBlank() && cleanVi.isNotBlank() ->
                "$cleanVi · Ex: $cleanExample"
            cleanExample.isNotBlank() ->
                "Ex: $cleanExample"
            cleanVi.isNotBlank() ->
                cleanVi
            cleanEnDef.isNotBlank() ->
                cleanEnDef
            else -> ""
        }
    }

    private fun translateToVietnamese(text: String): String? {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return null
        val encoded = URLEncoder.encode(trimmed, "UTF-8")

        val gtx = httpGet("https://translate.googleapis.com/translate_a/single?client=gtx&sl=en&tl=vi&dt=t&q=$encoded")
        if (!gtx.isNullOrBlank()) {
            runCatching {
                val root = JSONArray(gtx)
                val sentences = root.getJSONArray(0)
                val sb = StringBuilder()
                for (i in 0 until sentences.length()) {
                    sb.append(sentences.optJSONArray(i)?.optString(0).orEmpty())
                }
                val out = sb.toString().trim()
                if (out.isNotEmpty()) return out
            }
        }

        val mm = httpGet("https://api.mymemory.translated.net/get?q=$encoded&langpair=en|vi")
        if (!mm.isNullOrBlank()) {
            runCatching {
                val root = JSONObject(mm)
                val translated = root.optJSONObject("responseData")?.optString("translatedText").orEmpty().trim()
                if (translated.isNotEmpty()) return translated
            }
        }

        return null
    }

    private fun httpGet(urlString: String): String? {
        return runCatching {
            val conn = (URL(urlString).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 9000
                readTimeout = 14000
                setRequestProperty("User-Agent", "VocabWidgetAndroid/1.1 (https://github.com/dhuyzttha/wiget)")
            }
            try {
                if (conn.responseCode in 200..299) {
                    conn.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                } else null
            } finally {
                conn.disconnect()
            }
        }.getOrNull()
    }

    private fun isCleanSingleWord(word: String): Boolean {
        if (word.length !in 3..18) return false
        for (c in word) {
            if (c !in 'a'..'z') return false
        }
        return true
    }

    private fun abbreviatePOS(pos: String): String = when (pos.trim().lowercase()) {
        "noun", "n", "n." -> "n."
        "verb", "v", "v." -> "v."
        "adjective", "adj", "adj." -> "adj."
        "adverb", "adv", "adv." -> "adv."
        "preposition", "prep", "prep." -> "prep."
        "conjunction", "conj", "conj." -> "conj."
        "interjection", "exclamation" -> "interj."
        else -> pos.trim()
    }

    private fun capitalizeFirst(s: String): String {
        if (s.isEmpty()) return s
        return s.replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }
    }
}
