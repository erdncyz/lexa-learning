import Foundation

/// Kelime veri seti. Asıl kaynak Firebase Hosting'deki dil başına dosyalar (`words/v2/<dil>.json`,
/// yolu katalogda; bkz. `WordSync`); en son indirilen kopyalar cihazda tutulur. Hiç indirilmediyse
/// uygulamadaki yedek (`Resources/words.json`) kullanılır. Böylece Bugün, Pratik ve Widget internetsiz de çalışır.
final class WordRepository: Sendable {
    let all: [Word]
    private let byId: [String: Word]
    /// Kelimesi bulunan diller.
    let languages: Set<LearningLanguage>
    /// `all` içindeki anlamların dili.
    let explanation: ExplanationLanguage

    /// Cihazdaki son kopyalar → yoksa uygulamadaki yedek.
    convenience init(bundle: Bundle = .main) {
        self.init(words: WordSync.localWords(bundle: bundle))
    }

    init(words: [Word], explanation: ExplanationLanguage = .tr) {
        self.explanation = explanation
        all = words
        byId = Dictionary(words.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        languages = Set(words.map(\.lang))
    }

    /// Bu dilde gösterilebilecek kelime var mı (yeni eklenen dil henüz indirilmemiş olabilir).
    func hasWords(for lang: LearningLanguage) -> Bool { languages.contains(lang) }

    /// Aynı kelimeler, anlam ve açıklamaları seçilen dilde (yalnızca Türkçe kaynaktan çağrılır).
    func explained(in language: ExplanationLanguage) -> WordRepository {
        guard language != explanation else { return self }
        return WordRepository(words: all.map { $0.explained(in: language) }, explanation: language)
    }

    func word(id: String, custom: [Word] = []) -> Word? {
        byId[id] ?? custom.first { $0.id == id }
    }

    /// Türkçe bir karşılığın kartlarda en sık kullanıldığı tür: "hızlı" → "sıfat". Hiçbir kartta geçmiyorsa `nil`.
    func partOfSpeech(ofMeaning meaning: String) -> String? {
        var counts: [String: Int] = [:]
        for word in all where word.meaning.contains(meaning) {
            guard let pos = word.pos, QuizBuilder.meaningTokens(word.meaning).contains(meaning) else { continue }
            counts[pos, default: 0] += 1
        }
        return counts.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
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
        // Sözlükten kaydedilmiş bir kelime sonradan kelime setine eklendiyse yalnızca setteki kartı gösterilir.
        for word in all + custom.filter({ byId[$0.id] == nil }) where word.lang == lang {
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
/// Her dil ayrı dosyadır; ETag ile yalnızca dosya değiştiyse indirilir (değişmediyse sunucu 304 döner).
/// `words/v1.json` (tüm diller tek dosya) yalnızca eski sürümler için yayında kalır.
enum WordSync {
    static var host: URL {
        #if DEBUG
        // QA: `-lexaWordsHost http://localhost:8000/` kelime dosyalarını oradan indirir.
        if let text = UserDefaults.standard.string(forKey: "lexaWordsHost"), let custom = URL(string: text) { return custom }
        #endif
        return URL(string: "https://lexa-learning.web.app/")!
    }

    private static let legacyEtagKey = "lexa.words.etag"
    /// Etiket yalnızca cihazdaki dosya sunucudakinin birebir kopyasıysa vardır. 1.0.6 ve öncesi dosyayı kendi bildiği
    /// alanlarla yeniden yazıyor, etiketi `lexa.words.v2.etag.*` altında tutuyordu. Fotoğraf ve zıt anlamlıları eksik kalan
    /// o kopyalar, bu anahtarda etiketleri olmadığı için bir kez yeniden indirilir.
    private static func etagKey(_ lang: LearningLanguage) -> String { "lexa.words.v2.copy.etag.\(lang.rawValue)" }

    private static var supportDir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Önceki sürümlerin indirdiği tek dosyalık set (yedekten yeni olabilir).
    private static var legacyCacheURL: URL { supportDir.appendingPathComponent("lexa-words-v1.json") }

    private static var cacheDir: URL {
        let dir = supportDir.appendingPathComponent("lexa-words-v2", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func cacheURL(_ lang: LearningLanguage) -> URL {
        // Kod dosya adına güvenli hâle getirilir (katalogdan gelir).
        let safe = lang.rawValue.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return cacheDir.appendingPathComponent("\(safe.isEmpty ? "x" : safe).json")
    }

    static func decode(_ data: Data) -> [Word] {
        (try? JSONDecoder().decode(Lossy<Word>.self, from: data).items) ?? []
    }

    private static func bundled(_ bundle: Bundle) -> [Word] {
        guard let url = bundle.url(forResource: "words", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return decode(data)
    }

    /// İndirilmiş dil dosyaları (dil koduna göre).
    private static func cachedLanguages() -> [LearningLanguage: [Word]] {
        let files = (try? FileManager.default.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil)) ?? []
        var result: [LearningLanguage: [Word]] = [:]
        for file in files where file.pathExtension == "json" {
            guard let lang = LearningLanguage(rawValue: file.deletingPathExtension().lastPathComponent),
                  let data = try? Data(contentsOf: file) else { continue }
            let words = decode(data).filter { $0.lang == lang }
            if !words.isEmpty { result[lang] = words }
        }
        return result
    }

    /// Cihazdaki en güncel set: yedek (ya da eski tek dosya) + indirilen dil dosyaları.
    static func localWords(bundle: Bundle = .main) -> [Word] {
        let legacy = (try? Data(contentsOf: legacyCacheURL)).map(decode) ?? []
        var words = legacy.isEmpty ? bundled(bundle) : legacy
        let downloaded = cachedLanguages()
        if !downloaded.isEmpty {
            words.removeAll { downloaded[$0.lang] != nil }
            for lang in downloaded.keys.sorted(by: { $0.rawValue < $1.rawValue }) {
                words += downloaded[lang] ?? []
            }
        }
        return words
    }

    /// Daha önce indirilmiş diller (açılışta onlar da tazelenir).
    static func downloadedLanguages() -> [LearningLanguage] {
        cachedLanguages().keys.sorted { $0.rawValue < $1.rawValue }
    }

    /// Verilen dillerin dosyalarını tazeler. En az biri değiştiyse cihazdaki güncel seti döner;
    /// değişiklik yoksa ya da hata olursa nil.
    static func refresh(_ languages: [LearningLanguage]) async -> [Word]? {
        #if DEBUG
        // QA: cihazdaki kelime dosyasını (ör. deneme verisi) indirilen setle ezme.
        if UserDefaults.standard.bool(forKey: "lexaOfflineWords") { return nil }
        #endif
        var changed = false
        var seen = Set<LearningLanguage>()
        for lang in languages where seen.insert(lang).inserted {
            if await download(lang) == .updated { changed = true }
        }
        return changed ? localWords() : nil
    }

    enum Outcome { case updated, unchanged, failed }

    /// Tek dilin dosyasını indirir. Katalogda dosya yolu yoksa `.unchanged`.
    @discardableResult
    static func download(_ lang: LearningLanguage) async -> Outcome {
        guard let path = lang.wordsPath?.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")), !path.isEmpty,
              let url = URL(string: path, relativeTo: host)?.absoluteURL,
              url.host == host.host else { return .unchanged }
        let file = cacheURL(lang)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        if FileManager.default.fileExists(atPath: file.path), let etag = UserDefaults.standard.string(forKey: etagKey(lang)) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return .failed }
        if http.statusCode == 304 { return .unchanged }
        guard http.statusCode == 200 else { return .failed }
        // Boş, okunamayan ya da bu dilin kelimesini içermeyen dosya cihazdakini ezmez.
        guard decode(data).contains(where: { $0.lang == lang }) else { return .failed }
        do {
            // Olduğu gibi saklanır: yeniden yazılsa bu sürümün bilmediği alanlar kaybolur, uygulama güncellenince de
            // sunucudaki dosya değişmediği için bir daha gelmezdi.
            try data.write(to: file, options: .atomic)
        } catch {
            return .failed
        }
        UserDefaults.standard.set(http.value(forHTTPHeaderField: "ETag"), forKey: etagKey(lang))
        return .updated
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
