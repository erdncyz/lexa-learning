import Foundation

/// Kelime veri seti. Asıl kaynak Firebase Hosting'deki `words/v1.json` (bkz. `WordSync`);
/// en son indirilen kopya cihazda tutulur. Hiç indirilmediyse uygulamadaki yedek
/// (`Resources/words.json`) kullanılır. Böylece Bugün, Pratik ve Widget internetsiz de çalışır.
final class WordRepository: Sendable {
    let all: [Word]
    private let byId: [String: Word]
    /// `all` içindeki anlamların dili.
    let explanation: ExplanationLanguage

    /// Cihazdaki son kopya → yoksa uygulamadaki yedek.
    convenience init(bundle: Bundle = .main) {
        self.init(words: WordSync.cachedWords() ?? Self.bundled(bundle))
    }

    init(words: [Word], explanation: ExplanationLanguage = .tr) {
        self.explanation = explanation
        all = words
        byId = Dictionary(words.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    private static func bundled(_ bundle: Bundle) -> [Word] {
        guard let url = bundle.url(forResource: "words", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Word].self, from: data)) ?? []
    }

    /// Aynı kelimeler, anlam ve açıklamaları seçilen dilde (yalnızca Türkçe kaynaktan çağrılır).
    func explained(in language: ExplanationLanguage) -> WordRepository {
        guard language != explanation else { return self }
        return WordRepository(words: all.map { $0.explained(in: language) }, explanation: language)
    }

    func word(id: String, custom: [Word] = []) -> Word? {
        byId[id] ?? custom.first { $0.id == id }
    }

    /// Bugün kartı ve widget için: seçilen dil ve seviyedeki zengin içerikli kelimeler.
    /// Sınav hedefi varsa o sınavın seviyeye yakın kelimeleri öncelikli gelir.
    /// Seviyede kelime kalmazsa bir alt / üst seviyelere genişler.
    func todayPool(lang: LearningLanguage, level: Level, exam: Exam? = nil) -> [Word] {
        if let exam {
            let examRich = examWords(lang: lang, exam: exam, near: level).filter { $0.example != nil }
            if examRich.count >= Self.minimumExamWords { return examRich }
        }
        let rich = all.filter { $0.lang == lang && $0.example != nil }
        let exact = rich.filter { $0.level == level }
        if exact.count >= 3 { return exact }
        return rich.sorted { abs(($0.level?.index ?? 0) - level.index) < abs(($1.level?.index ?? 0) - level.index) }
    }

    /// Seviye ilerlemesinde sayılan kelimeler: dildeki, tam olarak bu seviyedeki zengin içerikli kelimeler.
    func levelWords(lang: LearningLanguage, level: Level) -> [Word] {
        all.filter { $0.lang == lang && $0.level == level && $0.example != nil }
    }

    /// Pratik ve alıştırma kelimeleri: kullanıcının seçtiği seviye. O seviyede `minimum`'dan az
    /// kelime varsa en yakın seviyeler sırayla eklenir (eşit uzaklıkta önce kolay olan).
    /// Örn. İngilizce C2 (3 kelime) → C2 + C1 + B2 + B1.
    /// Sınav hedefi varsa o sınavın seviyeye yakın kelimeleri havuza dönüşümlü olarak karışır.
    func levelPool(lang: LearningLanguage, level: Level, exam: Exam? = nil, minimum: Int = 15) -> [Word] {
        let base = basePool(lang: lang, level: level, minimum: minimum)
        guard let exam else { return base }
        let examPool = examWords(lang: lang, exam: exam, near: level)
        guard examPool.count >= Self.minimumExamWords else { return base }
        // Sınav ve seviye kelimeleri sırayla karışır (alıştırma adımları ikisinden de yeni kelime getirir).
        var mixed: [Word] = []
        var seen = Set<String>()
        for i in 0..<max(examPool.count, base.count) {
            for word in [examPool[safe: i], base[safe: i]].compactMap({ $0 }) where seen.insert(word.id).inserted {
                mixed.append(word)
            }
        }
        return mixed
    }

    /// Sınav kelimelerinin anlamlı bir set oluşturması için gereken en az sayı.
    static let minimumExamWords = 5

    /// Sınavla etiketli kelimeler; kullanıcının seviyesinin en fazla bir altı/üstü.
    func examWords(lang: LearningLanguage, exam: Exam, near level: Level) -> [Word] {
        all.filter { word in
            word.lang == lang
                && word.exams.contains { $0.uppercased() == exam.tag }
                && abs((word.level ?? .a1).index - level.index) <= 1
        }
    }

    private func basePool(lang: LearningLanguage, level: Level, minimum: Int) -> [Word] {
        let inLang = all.filter { $0.lang == lang }
        let byDistance = Level.allCases.sorted {
            let d0 = abs($0.index - level.index), d1 = abs($1.index - level.index)
            return d0 == d1 ? $0.index < $1.index : d0 < d1
        }
        var pool: [Word] = []
        for candidate in byDistance {
            if pool.count >= minimum { break }
            pool += inLang.filter { ($0.level ?? .a1) == candidate }
        }
        return pool
    }

    /// Yerel arama: yabancı terimi kendi dil kuralıyla, Türkçe anlamı Türkçe kuralıyla karşılaştırır.
    /// Tam eşleşme en üstte, ardından önek eşleşmesi ve diğer eşleşmeler gelir.
    func search(_ query: String, lang: LearningLanguage, custom: [Word]) -> [Word] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let termLocale = lang.locale
        let trLocale = Locale(identifier: "tr")
        let termQuery = trimmed.lowercased(with: termLocale)

        var ranked: [(rank: Int, word: Word)] = []
        for word in all + custom where word.lang == lang {
            let loweredTerm = word.term.lowercased(with: termLocale)
            if loweredTerm == termQuery {
                ranked.append((0, word))
            } else if loweredTerm.hasPrefix(termQuery) {
                ranked.append((1, word))
            } else if loweredTerm.contains(termQuery) {
                ranked.append((2, word))
            } else if Self.meaning(of: word, in: explanation, trLocale: trLocale, contains: trimmed) {
                ranked.append((3, word))
            }
        }
        ranked.sort { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            return lhs.word.term.count < rhs.word.term.count
        }
        return ranked.map(\.word)
    }
}

private extension WordRepository {
    /// Anlam araması: anlam İngilizceyse İngilizce, Türkçeyse (özel kartlar ve çevirisi
    /// olmayan kelimeler dahil) Türkçe büyük/küçük harf kuralıyla karşılaştırılır.
    static func meaning(of word: Word, in explanation: ExplanationLanguage, trLocale: Locale, contains query: String) -> Bool {
        let english = explanation == .en && !word.isCustom && !word.explanationMissing
        let locale = english ? ExplanationLanguage.en.locale : trLocale
        return word.meaning.lowercased(with: locale).contains(query.lowercased(with: locale))
    }
}

/// Kelime setini Firebase Hosting'den indirir ve cihaza kaydeder.
/// ETag ile yalnızca dosya değiştiyse indirilir (değişmediyse sunucu 304 döner).
enum WordSync {
    /// Şema değişirse yeni sürüm (v2…) yayınlanır; eski uygulamalar v1'i okumaya devam eder.
    static let url = URL(string: "https://lexa-learning.web.app/words/v1.json")!

    private static let etagKey = "lexa.words.etag"

    private static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("lexa-words-v1.json")
    }

    static func cachedWords() -> [Word]? {
        guard let data = try? Data(contentsOf: cacheURL),
              let words = try? JSONDecoder().decode([Word].self, from: data),
              !words.isEmpty else { return nil }
        return words
    }

    /// Yeni bir set indirildiyse onu döner; değişiklik yoksa ya da hata olursa nil.
    static func refresh() async -> [Word]? {
        #if DEBUG
        // QA: cihazdaki kelime dosyasını (ör. deneme verisi) indirilen setle ezme.
        if UserDefaults.standard.bool(forKey: "lexaOfflineWords") { return nil }
        #endif
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        if cachedWords() != nil, let etag = UserDefaults.standard.string(forKey: etagKey) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let words = try? JSONDecoder().decode([Word].self, from: data),
              !words.isEmpty else { return nil }
        try? data.write(to: cacheURL, options: .atomic)
        UserDefaults.standard.set(http.value(forHTTPHeaderField: "ETag"), forKey: etagKey)
        return words
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
