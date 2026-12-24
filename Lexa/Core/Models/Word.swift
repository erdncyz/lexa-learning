import Foundation

/// Bir kelime kartı. Hem uygulamayla gelen veriler hem de kullanıcının oluşturduğu kartlar bu modeli kullanır.
struct Word: Codable, Identifiable, Hashable, Sendable {
    let id: String
    var lang: LearningLanguage
    var term: String
    var ipa: String?
    var pos: String?
    var level: Level?
    /// Açıklama dilindeki anlam. Veri setinde Türkçedir; İngilizce açıklama seçildiyse ve
    /// `meaningEn` varsa `explained(in:)` bunu İngilizceyle değiştirir.
    var meaning: String
    var example: String?
    /// Örnek cümlenin açıklama dilindeki çevirisi (veri setinde Türkçe).
    var exampleTr: String?
    var usage: String?
    /// İngilizce açıklamalar (isteğe bağlı; veri setinde olmayabilir).
    var meaningEn: String?
    var exampleEn: String?
    var usageEn: String?
    /// İngilizce açıklama istendi ama bu kelimede yok: Türkçe gösteriliyor. Kaydedilmez.
    var explanationMissing = false
    var synonyms: [String]
    /// Zıt anlamlılar; ilki en yakın karşıttır.
    var antonyms: [String]
    var topics: [String]
    var exams: [String]
    /// Kullanıcı tarafından oluşturulan kart mı?
    var isCustom: Bool
    /// Kelimeyi anlatan fotoğraf (her kelimede yoktur).
    var picture: WordPicture?

    init(
        id: String? = nil,
        lang: LearningLanguage,
        term: String,
        ipa: String? = nil,
        pos: String? = nil,
        level: Level? = nil,
        meaning: String,
        example: String? = nil,
        exampleTr: String? = nil,
        usage: String? = nil,
        synonyms: [String] = [],
        antonyms: [String] = [],
        topics: [String] = [],
        exams: [String] = [],
        isCustom: Bool = false,
        meaningEn: String? = nil,
        exampleEn: String? = nil,
        usageEn: String? = nil,
        picture: WordPicture? = nil
    ) {
        self.id = id ?? "\(lang.rawValue):\(term.lowercased())"
        self.lang = lang
        self.term = term
        self.ipa = ipa
        self.pos = pos
        self.level = level
        self.meaning = meaning
        self.example = example
        self.exampleTr = exampleTr
        self.usage = usage
        self.synonyms = synonyms
        self.antonyms = antonyms
        self.topics = topics
        self.exams = exams
        self.isCustom = isCustom
        self.meaningEn = meaningEn
        self.exampleEn = exampleEn
        self.usageEn = usageEn
        self.picture = picture
    }

    enum CodingKeys: String, CodingKey {
        case id, lang, term, ipa, pos, level, meaning, example, exampleTr, usage, synonyms, antonyms, topics, exams, isCustom
        case meaningEn, exampleEn, usageEn, picture
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let lang = try c.decode(LearningLanguage.self, forKey: .lang)
        let term = try c.decode(String.self, forKey: .term)
        self.init(
            id: try c.decodeIfPresent(String.self, forKey: .id),
            lang: lang,
            term: term,
            ipa: try c.decodeIfPresent(String.self, forKey: .ipa),
            pos: try c.decodeIfPresent(String.self, forKey: .pos),
            level: try c.decodeIfPresent(Level.self, forKey: .level),
            meaning: try c.decode(String.self, forKey: .meaning),
            example: try c.decodeIfPresent(String.self, forKey: .example),
            exampleTr: try c.decodeIfPresent(String.self, forKey: .exampleTr),
            usage: try c.decodeIfPresent(String.self, forKey: .usage),
            synonyms: try c.decodeIfPresent([String].self, forKey: .synonyms) ?? [],
            antonyms: try c.decodeIfPresent([String].self, forKey: .antonyms) ?? [],
            topics: try c.decodeIfPresent([String].self, forKey: .topics) ?? [],
            exams: try c.decodeIfPresent([String].self, forKey: .exams) ?? [],
            isCustom: try c.decodeIfPresent(Bool.self, forKey: .isCustom) ?? false,
            meaningEn: try c.decodeIfPresent(String.self, forKey: .meaningEn),
            exampleEn: try c.decodeIfPresent(String.self, forKey: .exampleEn),
            usageEn: try c.decodeIfPresent(String.self, forKey: .usageEn),
            // Fotoğrafı olmayan ya da biçimi tanınmayan resim yok sayılır; kelime yine de okunur.
            picture: try? c.decodeIfPresent(WordPicture.self, forKey: .picture)
        )
    }
}

extension Word {
    /// Kelimeyi seçilen açıklama diline çevirir. Görünümler hep `meaning` / `exampleTr` / `usage`
    /// okur; dil seçimi yalnızca burada uygulanır (bkz. `WordRepository.explained(in:)`).
    /// İngilizce açıklaması olmayan kelime Türkçe kalır ve `explanationMissing` işaretlenir.
    func explained(in language: ExplanationLanguage) -> Word {
        guard language == .en, language.isAvailable(for: lang), !isCustom else { return self }
        var copy = self
        copy.pos = pos.map(Self.englishPartOfSpeech)
        guard let english = meaningEn?.trimmingCharacters(in: .whitespacesAndNewlines), !english.isEmpty else {
            copy.explanationMissing = true
            return copy
        }
        copy.meaning = english
        copy.exampleTr = exampleEn
        copy.usage = usageEn
        return copy
    }

    /// Terimin tanımlıksız hali: "die Reise" → "Reise", "l'ami" → "ami", "sich erinnern" → "erinnern".
    var bareTerm: String { Self.bareTerm(term, lang: lang) }

    static func bareTerm(_ term: String, lang: LearningLanguage) -> String {
        let lowered = term.lowercased()
        guard let lead = leads[lang.rawValue]?.first(where: lowered.hasPrefix), term.count > lead.count else { return term }
        return String(term.dropFirst(lead.count))
    }

    /// "sich erinnern", "se laver", "s'asseoir".
    static func isReflexive(_ term: String, lang: LearningLanguage) -> Bool {
        let lowered = term.lowercased()
        return switch lang.rawValue {
        case "de": lowered.hasPrefix("sich ")
        case "fr": ["se ", "s’", "s'"].contains(where: lowered.hasPrefix)
        default: false
        }
    }

    private static let leads: [String: [String]] = [
        "en": ["to ", "a ", "an ", "the "],
        "de": ["der/die ", "der ", "die ", "das ", "ein ", "eine ", "sich "],
        "es": ["el/la ", "el ", "la ", "los ", "las ", "un ", "una "],
        "fr": ["le/la ", "le ", "la ", "les ", "l’", "l'", "un ", "une ", "des ", "se ", "s’", "s'"]
    ]

    /// Açıklama dili İngilizceyken tür de İngilizce yazılır; iki yazım da tanınır.
    var isNoun: Bool { pos == "isim" || pos == "noun" }

    static func englishPartOfSpeech(_ pos: String) -> String {
        switch pos {
        case "isim": "noun"
        case "fiil": "verb"
        case "sıfat": "adjective"
        case "zarf": "adverb"
        case "zamir": "pronoun"
        case "edat": "preposition"
        case "bağlaç": "conjunction"
        case "ünlem": "interjection"
        case "ifade": "phrase"
        default: pos
        }
    }

    func widgetEntry(start: Date? = nil) -> WidgetSnapshot.Entry {
        WidgetSnapshot.Entry(word: term, ipa: ipa, meaning: meaning, level: level?.rawValue, id: id, start: start,
                             example: example?.trimmingCharacters(in: .whitespacesAndNewlines),
                             exampleTr: exampleTr?.trimmingCharacters(in: .whitespacesAndNewlines),
                             speechCode: lang.speechCode)
    }

    static let preview = Word(
        lang: .en, term: "cozy", ipa: "/ˈkoʊzi/", pos: "sıfat", level: .b1,
        meaning: "rahat, sıcacık",
        example: "We found a cozy café near the station.",
        exampleTr: "İstasyonun yakınında sıcacık bir kafe bulduk.",
        synonyms: ["snug", "comfortable"], antonyms: ["uncomfortable"]
    )
}
