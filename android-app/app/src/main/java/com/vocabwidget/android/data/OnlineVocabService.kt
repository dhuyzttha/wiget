package com.vocabwidget.android.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

private data class CandidateSeed(val word: String, val fallbackPOS: String)

/**
 * Expanded online CEFR vocabulary discovery service:
 * - Harvests fresh level-appropriate English words dynamically from Datamuse Corpus API
 *   across 40+ topic domains & 250+ seeds filtered by CEFR word-frequency bands.
 * - Enriches words concurrently (4 workers) via Free Dictionary API + live Vietnamese translation.
 * - Strictly deduplicates before and after lookup.
 */
object OnlineVocabService {

    private val domainTopics = listOf(
        "business", "technology", "science", "health", "education", "environment",
        "psychology", "economy", "society", "culture", "communication", "travel",
        "innovation", "leadership", "media", "law", "finance", "philosophy",
        "ethics", "architecture", "history", "emotion", "strategy", "research",
        "diplomacy", "literature", "climate", "productivity", "creativity",
        "sustainability", "medicine", "politics", "art", "design", "nature",
        "relationships", "career", "sports", "food", "urban", "space"
    )

    private val seedWordBanks: Map<CEFRLevel, List<String>> = mapOf(
        CEFRLevel.B1 to listOf(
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
        ),
        CEFRLevel.B2 to listOf(
            "abstract", "accelerate", "accommodate", "accompany", "accomplish", "accountable", "accumulate", "accustom",
            "adjacent", "adjust", "administer", "adolescent", "adverse", "aesthetic", "affluent", "aggregate",
            "agitate", "align", "allege", "alter", "amend", "ample", "analogy", "anonymous",
            "apparatus", "apparent", "appetite", "applicable", "arbitrary", "archive", "arouse", "assert",
            "assess", "asset", "assign", "assimilate", "attribute", "augment", "autonomous", "avert",
            "benchmark", "bias", "bolster", "breach", "bureaucracy", "caliber", "capacity", "cease",
            "chronological", "cite", "civic", "clarity", "coalition", "coerce", "cognitive", "coincide",
            "collaborate", "commence", "commodity", "comparable", "compatible", "compensate", "compile", "complement",
            "comply", "comprise", "compromise", "conceive", "concur", "condemn", "conducive", "confer"
        ),
        CEFRLevel.C1 to listOf(
            "aberration", "abstain", "acclaim", "accolade", "acerbic", "acquiesce", "adroit", "adversary",
            "affable", "affinity", "altruism", "amalgamate", "ameliorate", "amiable", "anecdote", "animosity",
            "anomaly", "antithesis", "apathy", "appease", "arduous", "artifice", "ascendancy", "ascertain",
            "aspiration", "assuage", "atrophy", "audacious", "auspicious", "austere", "avarice", "avid",
            "banal", "belligerent", "benign", "bequeath", "blatant", "boisterous", "brevity", "buoyant",
            "cajole", "callous", "candor", "capitulate", "catharsis", "caustic", "censure", "cerebral",
            "charlatan", "chasm", "chicanery", "circumspect", "clandestine", "clemency", "coalesce", "cogitate",
            "collusion", "commensurate", "compendium", "concede", "conciliatory", "conflate", "congenial", "conjecture"
        ),
        CEFRLevel.C2 to listOf(
            "abnegation", "abstruse", "acrimonious", "adumbrate", "aggrandize", "anathema", "antediluvian", "apotheosis",
            "approbation", "arcane", "arrant", "ascetic", "aspersions", "avuncular", "axiomatic", "badinage",
            "beguile", "bellicose", "bibliophile", "blandishment", "bombastic", "bowdlerize", "braggadocio", "broach",
            "cacophony", "calumny", "canard", "captious", "carouse", "castigate", "cavil", "celerity",
            "chagrin", "chimera", "churlish", "circumlocution", "clairvoyant", "coda", "complaisant", "compunction",
            "concomitant", "confabulate", "consanguinity", "contumacious", "convivial", "corpulence", "coterie", "craven",
            "crepuscular", "cupidity", "curmudgeon", "debacle", "decry", "defenestrate", "demagogue", "denouement"
        )
    )

    private fun frequencyRange(level: CEFRLevel): ClosedFloatingPointRange<Double> = when (level) {
        CEFRLevel.B1 -> 9.0..95.0
        CEFRLevel.B2 -> 2.0..14.0
        CEFRLevel.C1 -> 0.40..3.2
        CEFRLevel.C2 -> 0.03..0.75
        CEFRLevel.CUSTOM -> 0.5..50.0
    }

    suspend fun lookupWordOnline(
        rawWord: String,
        fallbackPOS: String = "",
        level: CEFRLevel = CEFRLevel.CUSTOM
    ): VocabWord? = withContext(Dispatchers.IO) {
        val word = rawWord.trim()
        if (word.isEmpty()) return@withContext null

        val encoded = URLEncoder.encode(word, "UTF-8").replace("+", "%20")
        var canonical = word
        var pos = fallbackPOS
        var phonetic = ""
        var enDefinition = ""

        val dictJson = httpGet("https://api.dictionaryapi.dev/api/v2/entries/en/$encoded")
        if (!dictJson.isNullOrBlank()) {
            runCatching {
                val arr = JSONArray(dictJson)
                if (arr.length() > 0) {
                    val first = arr.getJSONObject(0)
                    canonical = first.optString("word").ifBlank { word }
                    phonetic = first.optString("phonetic")
                    if (phonetic.isBlank()) {
                        val phonetics = first.optJSONArray("phonetics")
                        if (phonetics != null) {
                            for (i in 0 until phonetics.length()) {
                                val t = phonetics.optJSONObject(i)?.optString("text").orEmpty()
                                if (t.isNotBlank()) {
                                    phonetic = t
                                    break
                                }
                            }
                        }
                    }
                    val meanings = first.optJSONArray("meanings")
                    if (meanings != null && meanings.length() > 0) {
                        val m0 = meanings.getJSONObject(0)
                        pos = abbreviatePOS(m0.optString("partOfSpeech")).ifBlank { fallbackPOS }
                        val defs = m0.optJSONArray("definitions")
                        if (defs != null && defs.length() > 0) {
                            enDefinition = defs.getJSONObject(0).optString("definition")
                        }
                    }
                }
            }
        }

        coroutineScope {
            val meaningDeferred = async { translateToVietnamese(canonical) ?: canonical }
            val detailDeferred = async {
                if (enDefinition.isNotBlank()) translateToVietnamese(enDefinition).orEmpty() else ""
            }
            val viMeaning = capitalizeFirst(meaningDeferred.await())
            val viDetail = capitalizeFirst(detailDeferred.await())

            VocabWord(
                word = capitalizeFirst(canonical.lowercase()),
                partOfSpeech = pos,
                meaning = viMeaning,
                detail = viDetail,
                phonetic = phonetic,
                level = level
            )
        }
    }

    suspend fun fetchOnlineBatch(
        level: CEFRLevel,
        count: Int,
        existingKeys: Set<String>,
        onProgress: (completed: Int, total: Int, currentWord: String) -> Unit
    ): List<VocabWord> = withContext(Dispatchers.IO) {
        val seenKeys = existingKeys.toMutableSet()
        val candidates = mutableListOf<CandidateSeed>()

        val discovered = discoverFromDatamuse(level, targetCount = count * 2, excluding = seenKeys)
        for (item in discovered) {
            val k = item.word.lowercase()
            if (seenKeys.add(k)) {
                candidates.add(item)
            }
        }

        val seeds = seedWordBanks[level].orEmpty().shuffled()
        for (w in seeds) {
            val k = w.lowercase()
            if (seenKeys.add(k)) {
                candidates.add(CandidateSeed(w, ""))
            }
        }

        val selected = candidates.shuffled().take(count)
        if (selected.isEmpty()) return@withContext emptyList()

        val total = selected.size
        val semaphore = Semaphore(4)
        val resolvedKeys = existingKeys.toMutableSet()
        val lock = Any()
        var completed = 0
        val results = mutableListOf<VocabWord>()

        coroutineScope {
            selected.map { seed ->
                async {
                    semaphore.withPermit {
                        val fetched = lookupWordOnline(seed.word, seed.fallbackPOS, level)
                        synchronized(lock) {
                            completed++
                            onProgress(completed.coerceAtMost(total), total, fetched?.word ?: seed.word)
                            if (fetched != null && fetched.meaning.isNotBlank()) {
                                val key = fetched.normalizedKey
                                if (key.isNotEmpty() && resolvedKeys.add(key)) {
                                    results.add(fetched)
                                }
                            }
                        }
                    }
                }
            }.awaitAll()
        }

        results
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

    private suspend fun discoverFromDatamuse(
        level: CEFRLevel,
        targetCount: Int,
        excluding: Set<String>
    ): List<CandidateSeed> = coroutineScope {
        val freqBand = frequencyRange(level)
        val randomSeeds = seedWordBanks[level].orEmpty().shuffled().take(4)
        val randomTopics = domainTopics.shuffled().take(3)

        val urls = buildList {
            for (s in randomSeeds) {
                add("https://api.datamuse.com/words?ml=${URLEncoder.encode(s, "UTF-8")}&md=fp&max=80")
            }
            for (t in randomTopics) {
                add("https://api.datamuse.com/words?topics=${URLEncoder.encode(t, "UTF-8")}&md=fp&max=100")
            }
        }

        val batches = urls.map { url ->
            async(Dispatchers.IO) { httpGet(url) }
        }.awaitAll()

        val localSeen = excluding.toMutableSet()
        val harvested = mutableListOf<CandidateSeed>()

        for (body in batches) {
            if (body.isNullOrBlank()) continue
            runCatching {
                val arr = JSONArray(body)
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    val word = obj.optString("word").trim().lowercase()
                    if (!isCleanEnglishWord(word) || word in localSeen) continue

                    val tagsArr = obj.optJSONArray("tags") ?: continue
                    var isProper = false
                    var freq: Double? = null
                    var pos = ""

                    for (j in 0 until tagsArr.length()) {
                        val tag = tagsArr.optString(j)
                        if (tag == "prop") {
                            isProper = true
                            break
                        } else if (tag.startsWith("f:")) {
                            freq = tag.removePrefix("f:").toDoubleOrNull()
                        } else if (pos.isEmpty()) {
                            pos = when (tag) {
                                "adj" -> "adj."
                                "v" -> "v."
                                "n" -> "n."
                                "adv" -> "adv."
                                else -> ""
                            }
                        }
                    }

                    if (isProper || freq == null || freq !in freqBand || pos.isEmpty()) continue
                    localSeen.add(word)
                    harvested.add(CandidateSeed(word, pos))
                    if (harvested.size >= targetCount) break
                }
            }
        }

        harvested.shuffled()
    }

    private fun translateToVietnamese(text: String): String? {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return null
        val encoded = URLEncoder.encode(trimmed, "UTF-8")

        // Primary: Google Translate lightweight endpoint
        val gtx = httpGet("https://translate.googleapis.com/translate_a/single?client=gtx&sl=en&tl=vi&dt=t&q=$encoded")
        if (!gtx.isNullOrBlank()) {
            runCatching {
                val root = JSONArray(gtx)
                val sentences = root.getJSONArray(0)
                val sb = StringBuilder()
                for (i in 0 until sentences.length()) {
                    val part = sentences.optJSONArray(i)?.optString(0).orEmpty()
                    sb.append(part)
                }
                val out = sb.toString().trim()
                if (out.isNotEmpty()) return out
            }
        }

        // Fallback: MyMemory free translation API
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
                readTimeout = 12000
                setRequestProperty("User-Agent", "VocabWidgetAndroid/1.0")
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

    private fun isCleanEnglishWord(word: String): Boolean {
        if (word.length !in 4..16) return false
        for (c in word) {
            if (c !in 'a'..'z') return false
        }
        return true
    }

    private fun abbreviatePOS(pos: String): String = when (pos.lowercase()) {
        "noun" -> "n."
        "verb" -> "v."
        "adjective" -> "adj."
        "adverb" -> "adv."
        "preposition" -> "prep."
        "conjunction" -> "conj."
        "interjection" -> "interj."
        else -> pos
    }

    private fun capitalizeFirst(s: String): String {
        if (s.isEmpty()) return s
        return s.replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }
    }
}
