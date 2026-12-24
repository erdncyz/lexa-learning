import Foundation

/// Çevrim içi sözlük araması.
///
/// Seçilen ücretsiz API'ler (anahtar gerektirmez):
/// - **Free Dictionary API** (dictionaryapi.dev): İngilizce okunuş (IPA), kelime türü, örnek cümle, eş ve zıt anlamlılar.
/// - **MyMemory** (api.mymemory.translated.net): EN/DE/ES → TR çeviri. Anonim kota: günde ~5.000 karakter.
///
/// İki istek `async let` ile paralel atılır, sonuçlar bellekte önbelleğe alınır.
protocol DictionaryServicing: Sendable {
    /// `explanation` İngilizceyse Almanca/İspanyolca kelimede İngilizce çeviri döner.
    /// İngilizce kelimede açıklama her zaman Türkçedir (açıklama dili öğrenilen dille aynı olamaz).
    /// `words`: Türkçe karşılığın türünü tanımak için kelime kartları (bkz. `WordRepository.partOfSpeech(ofMeaning:)`).
    func lookup(_ term: String, lang: LearningLanguage, explanation: ExplanationLanguage, words: WordRepository) async throws -> Word
}

enum DictionaryError: LocalizedError {
    case notFound
    case network

    var errorDescription: String? {
        switch self {
        case .notFound: L10n.text("Bu kelime için sonuç bulunamadı.")
        case .network: L10n.text("Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.")
        }
    }
}

actor DictionaryService: DictionaryServicing {
    private let session: URLSession
    private var cache: [String: Word] = [:]

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 6
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.urlCache = URLCache(memoryCapacity: 2_000_000, diskCapacity: 20_000_000)
        session = URLSession(configuration: config)
    }

    func lookup(_ rawTerm: String, lang: LearningLanguage, explanation requested: ExplanationLanguage, words: WordRepository) async throws -> Word {
        let explanation: ExplanationLanguage = requested.isAvailable(for: lang) ? requested : .tr
        let term = rawTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: lang.locale)
        guard !term.isEmpty else { throw DictionaryError.notFound }
        let key = "\(lang.rawValue):\(term)"
        let cacheKey = "\(key)|\(explanation.rawValue)"
        if let hit = cache[cacheKey] { return hit }

        async let translation = translate(term, from: lang, to: explanation)
        async let entry: FreeDictionaryEntry? = lang == .en ? (try? define(term)) : nil

        let meaning = try await translation
        let dict = await entry

        guard let meaning, meaning.lowercased() != term else { throw DictionaryError.notFound }

        // Tür, örnek, açıklama ve eş/zıt anlamlılar Türkçe karşılığın anlattığı gruptan gelir.
        let group = dict.flatMap { Self.group(in: $0.meanings, for: meaning, words: words) }
        let definitions = group?.definitions ?? []
        let word = Word(
            id: key,
            lang: lang,
            term: term,
            ipa: dict?.phonetic ?? dict?.phonetics.compactMap(\.text).first,
            pos: group.map { explanation == .en ? $0.partOfSpeech : Self.turkishPartOfSpeech($0.partOfSpeech) },
            level: nil,
            meaning: meaning,
            example: definitions.compactMap(\.example).first,
            exampleTr: nil,
            usage: definitions.first?.definition,
            synonyms: Self.related(definitions.map(\.synonyms) + [group?.synonyms], to: term, limit: 4),
            antonyms: Self.related(definitions.map(\.antonyms) + [group?.antonyms], to: term, limit: 3)
        )
        cache[cacheKey] = word
        return word
    }

    /// Sözlük bir kelimeyi türlerine göre gruplar ve çoğu zaman ismi başa koyar: "wane" için ilk grup
    /// "a gradual diminution" (isim) olsa da "azalmak" karşılığını fiil grubu anlatır.
    private static func group(in meanings: [FreeDictionaryEntry.Meaning], for translation: String, words: WordRepository) -> FreeDictionaryEntry.Meaning? {
        if isTurkishInfinitive(translation) { return meanings.first { $0.partOfSpeech == "verb" } }
        let expected = words.partOfSpeech(ofMeaning: translation) ?? suffixPartOfSpeech(translation)
        return meanings.first { turkishPartOfSpeech($0.partOfSpeech) == expected }
            ?? meanings.first { $0.partOfSpeech != "verb" }
            ?? meanings.first
    }

    /// Kartlarda geçmeyen bir karşılığın türü ekinden: "dayanıksız" → sıfat, "sessizce" → zarf.
    private static func suffixPartOfSpeech(_ text: String) -> String? {
        if text.hasSuffix(" olarak") || text.hasSuffix(" şekilde") { return "zarf" }
        guard let last = text.split(separator: " ").last, last.count > 4 else { return nil }
        if ["sızca", "sizce", "suzca", "süzce"].contains(where: last.hasSuffix) { return "zarf" }
        return ["sız", "siz", "suz", "süz", "sal", "sel"].contains(where: last.hasSuffix) ? "sıfat" : nil
    }

    /// "azalmak", "pes etmek"; "yemek", "parmak" gibi isimler değil.
    private static func isTurkishInfinitive(_ text: String) -> Bool {
        guard let last = text.split(separator: " ").last, last.count > 3 else { return false }
        let nouns: Set<String> = ["yemek", "ekmek", "çakmak", "parmak", "ırmak", "kaymak", "basamak", "damak", "tokmak", "yumak", "emek"]
        return (last.hasSuffix("mak") || last.hasSuffix("mek")) && !nouns.contains(String(last))
    }

    /// Tanımların ve grubun eş/zıt anlamlıları, sırayla ve tekrarsız.
    private static func related(_ lists: [[String]?], to term: String, limit: Int) -> [String] {
        var seen: Set<String> = [term]
        return Array(lists.compactMap(\.self).joined().filter { seen.insert($0.lowercased()).inserted }.prefix(limit))
    }

    // MARK: - MyMemory

    private struct MyMemoryResponse: Decodable {
        struct Data: Decodable { let translatedText: String }
        struct Match: Decodable {
            let segment: String
            let translation: String
            let createdBy: String?

            enum CodingKeys: String, CodingKey { case segment, translation, createdBy = "created-by" }
        }

        let responseData: Data
        let responseStatus: Int
        let matches: [Match]

        enum CodingKeys: CodingKey { case responseData, responseStatus, matches }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            responseData = try c.decode(Data.self, forKey: .responseData)
            responseStatus = try c.decode(Int.self, forKey: .responseStatus)
            // Eşleşme yoksa liste yerine boş metin gelebiliyor.
            matches = (try? c.decode([Match].self, forKey: .matches)) ?? []
        }
    }

    private func translate(_ term: String, from lang: LearningLanguage, to target: ExplanationLanguage) async throws -> String? {
        var comps = URLComponents(string: "https://api.mymemory.translated.net/get")!
        comps.queryItems = [
            URLQueryItem(name: "q", value: term),
            URLQueryItem(name: "langpair", value: "\(lang.rawValue)|\(target.rawValue)")
        ]
        do {
            let (data, response) = try await session.data(from: comps.url!)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw DictionaryError.network }
            let decoded = try JSONDecoder().decode(MyMemoryResponse.self, from: data)
            guard decoded.responseStatus == 200 else { return nil }
            // Kelimenin makine çevirisi sözlük karşılığı gibidir. Yanıtın başındaki metin ise kullanıcıların
            // çeviri belleğinden gelir ve alakasız olabilir ("grumble" → "S-300").
            let machine = decoded.matches.first { $0.createdBy == "MT!" && $0.segment.lowercased() == term.lowercased() }
            return [machine?.translation, decoded.responseData.translatedText].lazy
                .compactMap(\.self)
                .compactMap { Self.gloss(from: $0, for: term) }
                .first?.lowercased(with: target.locale)
        } catch is DecodingError {
            return nil
        } catch {
            throw DictionaryError.network
        }
    }

    /// Çeviriyi kart anlamına indirger; cümle gibi uzun ya da boş metin anlam olarak kullanılmaz.
    private static func gloss(from text: String, for term: String) -> String? {
        var plain = text
        for (entity, character) in ["&quot;": "\"", "&#39;": "'", "&lt;": "<", "&gt;": ">", "&amp;": "&"] {
            plain = plain.replacingOccurrences(of: entity, with: character)
        }
        plain = plain.replacingOccurrences(of: "&#\\d+;", with: " ", options: .regularExpression)
        let words = plain.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty, words.count <= term.split(separator: " ").count + 4 else { return nil }
        return words.joined(separator: " ")
    }

    // MARK: - Free Dictionary API

    private struct FreeDictionaryEntry: Decodable {
        struct Phonetic: Decodable { let text: String? }
        struct Meaning: Decodable {
            struct Definition: Decodable {
                let definition: String
                let example: String?
                let synonyms: [String]?
                let antonyms: [String]?
            }
            let partOfSpeech: String
            let definitions: [Definition]
            let synonyms: [String]?
            let antonyms: [String]?
        }
        let phonetic: String?
        let phonetics: [Phonetic]
        var meanings: [Meaning]
    }

    private func define(_ term: String) async throws -> FreeDictionaryEntry? {
        let escaped = term.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? term
        let url = URL(string: "https://api.dictionaryapi.dev/api/v2/entries/en/\(escaped)")!
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        // Yazımı aynı, kökeni farklı kelimeler ayrı kayıt olarak gelir; anlamları tek listede toplanır.
        let entries = try JSONDecoder().decode([FreeDictionaryEntry].self, from: data)
        var entry = entries.first
        entry?.meanings = entries.flatMap(\.meanings)
        return entry
    }

    private static func turkishPartOfSpeech(_ pos: String) -> String {
        switch pos {
        case "noun": "isim"
        case "verb": "fiil"
        case "adjective": "sıfat"
        case "adverb": "zarf"
        case "pronoun": "zamir"
        case "preposition": "edat"
        case "conjunction": "bağlaç"
        case "interjection": "ünlem"
        default: pos
        }
    }
}
