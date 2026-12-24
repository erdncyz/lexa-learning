import Foundation

/// Kelimenin geçtiği makale. Kartta başlığı ve kelimenin geçtiği yer görünür; dokununca makale açılır.
struct WordArticle: Codable, Hashable, Sendable {
    let title: String
    /// Makaleden, kelimenin geçtiği kısa parça.
    let excerpt: String
    /// Makalenin adresi; sayfa kelimenin geçtiği yerden açılır (`#:~:text=`).
    let url: URL
    /// Kaynağın adı ("Simple English Wikipedia").
    let source: String
}

/// Kelimenin geçtiği bir Wikipedia makalesi bulur (ücretsiz, anahtar gerekmez).
///
/// İngilizcede önce basit bir dille yazılan Simple English Wikipedia'ya bakılır, orada yoksa asıl Wikipedia'ya.
/// İsimlerde adı kelimenin kendisi olan makale ("Giraffe") önceliklidir; o ve arama sonuçları tek istekte gelir.
/// Her kelime bir kez aranır; bulunan makale cihazda saklanır. Wikimedia yavaşlamamızı isterse o süre aranmaz.
actor ArticleService {
    static let shared = ArticleService()

    private struct Entry: Codable {
        var article: WordArticle?
        var date: Date
    }

    private struct Response: Decodable {
        struct Query: Decodable {
            let search: [ArticleHit]?
            let pages: [ArticlePage]?
        }
        let query: Query?
    }

    private enum Failure: Error { case unavailable }

    private let session: URLSession
    private let file: URL?
    private var entries: [String: Entry]
    private var pausedUntil = Date.distantPast

    private static let maxEntries = 400
    /// Makalesi bulunamayan kelime bu süreden sonra yeniden aranır.
    private static let retryMissing: TimeInterval = 30 * 86_400

    init(file: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appending(path: "word-articles.json")) {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        // Wikipedia'nın kimlik çerezi saklanmaz ve geri gönderilmez.
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        session = URLSession(configuration: config)
        self.file = file
        entries = file.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? JSONDecoder().decode([String: Entry].self, from: $0) } ?? [:]
    }

    /// `term`: tanımlıksız kelime (`Word.bareTerm`).
    func article(id: String, term: String, isNoun: Bool, lang: String) async -> WordArticle? {
        if let entry = entries[id], entry.article != nil || entry.date.timeIntervalSinceNow > -Self.retryMissing {
            return entry.article
        }
        guard pausedUntil < Date() else { return nil }
        let picker = ArticlePicker(term: term, isNoun: isNoun)
        // Yalnızca hassas konulu bir makale çıktıysa öbür siteye de bakılır; orada da yoksa bu kullanılır.
        var fallback: WordArticle?
        do {
            for site in ArticleSite.sites(for: lang) {
                let found = try await search(picker, on: site)
                if let article = picker.named(found.page, site: site) {
                    store(Entry(article: article, date: Date()), for: id)
                    return article
                }
                guard let article = picker.best(in: found.hits, site: site) else { continue }
                if picker.isSensitive(title: article.title, text: article.excerpt, lang: site.lang) {
                    fallback = fallback ?? article
                    continue
                }
                store(Entry(article: article, date: Date()), for: id)
                return article
            }
            store(Entry(article: fallback, date: Date()), for: id)
        } catch {
            // Bağlantı yok ya da yavaşlamamız istendi: sonuç saklanmaz, sonra yeniden denenir.
        }
        return fallback
    }

    private func search(_ picker: ArticlePicker, on site: ArticleSite) async throws -> (page: ArticlePage?, hits: [ArticleHit]) {
        var comps = URLComponents(string: "https://\(site.host)/w/api.php")!
        comps.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "list", value: "search"),
            URLQueryItem(name: "srsearch", value: picker.query),
            URLQueryItem(name: "srnamespace", value: "0"),
            URLQueryItem(name: "srlimit", value: "20"),
            URLQueryItem(name: "srprop", value: "snippet|wordcount"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "formatversion", value: "2")
        ]
        if picker.isNoun {
            comps.queryItems? += [
                URLQueryItem(name: "titles", value: picker.term),
                URLQueryItem(name: "redirects", value: "1"),
                URLQueryItem(name: "prop", value: "extracts|pageprops"),
                URLQueryItem(name: "ppprop", value: "disambiguation"),
                URLQueryItem(name: "exintro", value: "1"),
                URLQueryItem(name: "explaintext", value: "1"),
                URLQueryItem(name: "exchars", value: "600")
            ]
        }
        let (data, response) = try await session.data(from: comps.url!)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            if let http = response as? HTTPURLResponse, http.statusCode == 429 || http.statusCode == 503 {
                let wait = http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) ?? 300
                pausedUntil = Date().addingTimeInterval(min(max(wait, 60), 3_600))
            }
            throw Failure.unavailable
        }
        let query = try JSONDecoder().decode(Response.self, from: data).query
        return (query?.pages?.first, query?.search ?? [])
    }

    private func store(_ entry: Entry, for id: String) {
        entries[id] = entry
        if entries.count > Self.maxEntries {
            for old in entries.sorted(by: { $0.value.date < $1.value.date }).prefix(entries.count - Self.maxEntries) {
                entries[old.key] = nil
            }
        }
        guard let file, let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: file, options: .atomic)
    }
}

struct ArticleSite {
    let host: String
    let name: String
    let lang: String

    static func sites(for lang: String) -> [ArticleSite] {
        let main = ArticleSite(host: "\(lang).wikipedia.org", name: "Wikipedia", lang: lang)
        return lang == "en" ? [ArticleSite(host: "simple.wikipedia.org", name: "Simple English Wikipedia", lang: lang), main] : [main]
    }
}

struct ArticleHit: Decodable {
    let title: String
    let snippet: String
    let wordcount: Int?
}

/// Adı aranan kelime olan sayfa ve giriş paragrafı.
struct ArticlePage: Decodable {
    struct Props: Decodable { let disambiguation: String? }

    let title: String
    let extract: String?
    let pageprops: Props?
}

/// Arama sonuçlarından okunmaya değer olanı seçer: kelime metinde gerçekten geçmeli,
/// liste ve anlam ayrımı sayfaları, film/şarkı adları ve ağır konular elenir.
struct ArticlePicker {
    /// Tanımlıksız kelime ("die Reise" → "Reise"; bkz. `Word.bareTerm`).
    let term: String
    let isNoun: Bool

    /// Tırnak: kelime köküyle değil, yazıldığı gibi aransın.
    var query: String { "\"\(term)\"" }

    /// Adı kelimenin kendisi olan makale; tanım cümlesiyle başladığı için en iyi seçimdir.
    /// Başka bir ada yönlenen sayfada ("hurdle" → "Hurdling") kelime girişte geçiyorsa kabul edilir.
    func named(_ page: ArticlePage?, site: ArticleSite) -> WordArticle? {
        guard isNoun, let page, page.pageprops?.disambiguation == nil, let extract = page.extract,
              !Self.isUnsuitable(title: page.title, text: extract) else { return nil }
        let intro = Self.opening(of: extract)
        guard intro.count >= 40, let url = Self.url(host: site.host, title: page.title, term: term),
              page.title.caseInsensitiveCompare(term) == .orderedSame || occurrence(in: intro) != nil else { return nil }
        return WordArticle(title: page.title, excerpt: intro, url: url, source: site.name)
    }

    func best(in hits: [ArticleHit], site: ArticleSite) -> WordArticle? {
        let ranked = hits.enumerated().compactMap { index, hit -> (score: Int, hit: ArticleHit, excerpt: String)? in
            guard !Self.isUnsuitable(title: hit.title, text: hit.snippet), let excerpt = excerpt(from: hit.snippet) else { return nil }
            let words = hit.wordcount ?? 500
            var score = index
            if words < 150 { score += 30 }
            if words > 5_000 { score += 6 }
            // Cümlenin başından başlayan parça daha rahat okunur.
            if excerpt.hasPrefix("…") { score += 4 }
            // Genel konular ("Library") kişi, yer ve ürün adlarından ("Ford Corsair") önce gelir.
            if Self.isProperName(hit.title) { score += 8 }
            if isSensitive(title: hit.title, text: excerpt, lang: site.lang) { score += 20 }
            // Sıfat ya da fiil başlıkta geçiyorsa sayfa çoğu zaman bir eserin adıdır: "Le Petit Grille-pain courageux".
            if !isNoun, hit.title.range(of: whole(term), options: [.regularExpression, .caseInsensitive]) != nil { score += 12 }
            if excerpt.range(of: Self.screenWork, options: [.regularExpression, .caseInsensitive]) != nil { score += 20 }
            if site.lang != "de", Self.isInfobox(excerpt) { score += 15 }
            // Adı doğrudan kelime olan makale en iyisi (ör. "Harvest").
            if isNoun, hit.title.caseInsensitiveCompare(term) == .orderedSame { score -= 100 }
            return (score, hit, excerpt)
        }
        guard let pick = ranked.min(by: { $0.score < $1.score }), let url = Self.url(host: site.host, title: pick.hit.title, term: term) else { return nil }
        return WordArticle(title: pick.hit.title, excerpt: pick.excerpt, url: url, source: site.name)
    }

    /// Kartta görünen parça; kelime parçada kartta yazıldığı gibi (özel ad değil) geçmiyorsa `nil`.
    func excerpt(from snippet: String) -> String? {
        let text = Self.plain(snippet)
        guard let match = occurrence(in: text) else { return nil }
        // Parça çoğu zaman cümle ortasında başlar; varsa kelimenin geçtiği cümlenin başından al.
        let sentenceStart = text[..<match.upperBound].ranges(of: #/[.!?] (?=\p{Lu})/#).last?.upperBound
        var start = sentenceStart ?? text.startIndex
        var isCut = sentenceStart == nil && text.first?.isLowercase == true
        // Uzun cümlede kelime kartın gösterdiği ilk satırlarda kalsın.
        if text.distance(from: start, to: match.lowerBound) > 90 {
            let near = text[text.index(match.lowerBound, offsetBy: -60)...]
            start = near.firstIndex(of: " ").map { text.index(after: $0) } ?? near.startIndex
            isCut = true
        }
        let piece = text[start...].trimmingCharacters(in: .whitespacesAndNewlines)
        let opened = isCut ? "… " + piece : piece
        return piece.last.map { ".!?".contains($0) } == true ? opened : opened + " …"
    }

    /// Kelimenin metinde kartta yazıldığı gibi, tek başına geçtiği yer; cümle başında büyük harfle de olur.
    private func occurrence(in text: String) -> Range<String.Index>? {
        let end = "(?![\\p{L}\\p{M}\\p{N}-])"
        let capitalized = term.prefix(1).uppercased() + term.dropFirst()
        let patterns = [
            "(?<![\\p{L}\\p{N}-])(?<!\\p{L}{3}['’])" + NSRegularExpression.escapedPattern(for: term) + end,
            "(?<=^|[.!?] )" + NSRegularExpression.escapedPattern(for: capitalized) + end
        ]
        return patterns.lazy.compactMap { text.range(of: $0, options: .regularExpression) }.first
    }

    private func whole(_ word: String) -> String {
        "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}\\p{M}\\p{N}])"
    }

    // MARK: - Yardımcılar

    /// Girişin ilk cümlesi; çok kısaysa ikincisiyle birlikte.
    static func opening(of extract: String) -> String {
        var opening = ""
        let text = plain(extract)
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, stop in
            opening += sentence ?? ""
            if opening.count >= 70 { stop = true }
        }
        return opening.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func plain(_ snippet: String) -> String {
        var text = snippet.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (entity, plain) in ["&quot;": "\"", "&#039;": "'", "&lt;": "<", "&gt;": ">", "&nbsp;": " ", "&amp;": "&"] {
            text = text.replacingOccurrences(of: entity, with: plain)
        }
        // Okunuş işaretleri düz metinde boş kalır: "Ein Computer (englisch; deutsche Aussprache []) oder…"
        return text.replacingOccurrences(of: "\\s*\\([^()]*\\[[^\\]]*\\][^()]*\\)|\\s*\\([\\s,;:]*\\)", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "^\\s*Look up .{1,40} in Wiktionary, the free dictionary\\. ?", with: "", options: .regularExpression)
    }

    static func url(host: String, title: String, term: String) -> URL? {
        var path = CharacterSet.urlPathAllowed
        path.remove(charactersIn: "/?#;")
        var fragment = CharacterSet.alphanumerics
        fragment.insert(charactersIn: ".~_")
        guard let page = title.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: path),
              let text = term.addingPercentEncoding(withAllowedCharacters: fragment) else { return nil }
        return URL(string: "https://\(host)/wiki/\(page)#:~:text=\(text)")
    }

    private static let skippedTitle = [
        "^(List|Lists|Liste|Listen|Lista|Anexo|Outline|Timeline|Glossary|Index)\\b", "\\d{3,}",
        "\\([^)]*(disambiguation|Begriffsklärung|desambiguación|homonymie|[Ff]ilm|movie|song|[Aa]lbum|álbum|band|[Ss]erie|série|novel|game|show|episode|comic|manga|anime|company|Unternehmen|empresa|entreprise|surname|Familienname|apellido|Lied|Spiel|spiel|sendung|Roman|roman|canción|película|chanson|jeu|musician|singer|rapper)[^)]*\\)"
    ].joined(separator: "|")

    /// Her yaştan öğrenciye gösterilmeyecek konular (dört dilin kökleri bir arada).
    private static let heavyTopic = "\\b(" + [
        "rap(e|es|ed|ist|ists)", "porn\\w*", "sex\\w*", "suicid\\w*", "genocid\\w*", "génocid\\w*", "massacr\\w*", "masacr\\w*", "terroris\\w*", "terrorist\\w*",
        "nazi\\w*", "hitler", "holocaust\\w*", "murder\\w*", "tortur\\w*", "slurs?", "incest\\w*", "pa?edophil\\w*", "molest\\w*", "erotic\\w*", "prostitut\\w*",
        "vergewaltig\\w*", "(selbst)?mord\\w*", "suizid\\w*", "völkermord\\w*", "folter\\w*", "asesin\\w*", "violación\\w*", "violador\\w*", "meurtr\\w*", "viols?", "violeur\\w*", "assassin\\w*",
        "burn(ed|t) alive", "lebendig(en Leibes)? verbrannt", "quemad[oa]s? viv[oa]s?", "brûlée?s? vi(fs?|ves?)", "stolperstein\\w*", "hingerichtet\\w*"
    ].joined(separator: "|") + ")\\b"

    /// Din, savaş ve siyaset. Elenmez, ama daha gündelik bir konu varsa o seçilir.
    private static let sensitiveTopic: [String: String] = [
        "en": ["bibl(e|ical)", "gospels?", "epistles?", "testament", "qur'?an", "koran", "god'?s?", "jesus", "christian\\w*", "church\\w*", "islam\\w*", "muslims?", "jew(s|ish)", "prophets?", "apostles?",
               "wars?", "battles?", "arm(y|ies)", "troops", "soldiers?", "kill\\w*", "invasion", "bomb\\w*", "weapons?", "destruction", "death", "died",
               "president\\w*", "elections?", "politicians?", "senators?", "democrats?", "republicans?", "parliament\\w*"],
        "de": ["bibel\\w*", "evangeli\\w*", "koran\\w*", "gott(es)?", "jesus", "christ(en|lich\\w*)", "kirche\\w*", "islam\\w*", "muslim\\w*", "juden", "jüdisch\\w*", "propheten?",
               "\\w*krieg\\w*", "schlacht(en)?", "armee\\w*", "truppen", "soldaten?", "getötet\\w*", "waffen?", "bomben?", "tod(es)?", "starb(en)?",
               "\\w*präsident\\w*", "\\w*wahl(en)?", "politiker\\w*", "\\w*partei(en)?", "\\w*parlament\\w*"],
        "es": ["bibli(a|cos?|cas?)", "evangeli\\w*", "corán", "dios(es)?", "jesús", "jesucristo", "cristian\\w*", "iglesias?", "islam\\w*", "musulman\\w*", "jud[ií]\\w*", "profetas?",
               "guerras?", "batallas?", "ejércitos?", "tropas", "soldados?", "mat(ar|ó|aron)", "armas?", "bombas?", "muert(e|es|o|os|a|as)", "murió",
               "president\\w*", "eleccion\\w*", "polític[oa]s?", "parlament\\w*"],
        "fr": ["bibl(e|iques?)", "évangil\\w*", "coran\\w*", "dieux?", "jésus", "chrétien\\w*", "églises?", "islam\\w*", "musulman\\w*", "jui(f|ve)s?", "prophètes?",
               "guerres?", "batailles?", "armées?", "troupes", "soldats?", "tuée?s?", "armes", "bombes?", "morte?s?", "mourut",
               "président\\w*", "élections?", "politicien\\w*", "partis? politiques?", "parlement\\w*"]
    ].mapValues { "(?<![\\p{L}])(" + $0.joined(separator: "|") + ")(?![\\p{L}])" }

    /// Film ve dizi tanıtımları; kelime orada çoğu zaman eserin adında geçer.
    private static let screenWork = "\\b(films?|movies?|sitcom|(tv|television|animated) series|(fernseh|zeichentrick)serie|spielfilm|serie(s)? (de televisión|animada)|película|telenovela|série (télévisée|d'animation)|long métrage)\\b"

    /// Kelimenin kendisi böyle bir konudansa ("church") bütün sonuçlar öyledir; ayrım yapılmaz.
    func isSensitive(title: String, text: String, lang: String) -> Bool {
        guard let topic = Self.sensitiveTopic[lang] else { return false }
        let isMatch = { (text: String) in text.range(of: topic, options: [.regularExpression, .caseInsensitive]) != nil }
        return !isMatch(term) && isMatch(title + " " + text)
    }

    /// Kaynakçadan, bakım notundan ya da taslak uyarısından gelen parça okunmaz.
    private static let boilerplate = [
        "https?:", "www\\.", "\\d{4}-\\d{2}-\\d{2}", "ISBN", "\\b(Retrieved|Archived from|[Aa]bgerufen|Consultado|[Cc]onsulté le)\\b",
        "help Wikipedia", "Wikipedia's guidelines", "help improve", "dead link", "This short article",
        "Fiche technique", "Pour plus de détails", "Para otros usos", "Weitere Bedeutungen"
    ].joined(separator: "|")

    /// Birden çok sözcüklü ve her sözcüğü büyük harfle başlayan başlık: "Dennis Kucinich", "Ford Corsair".
    /// Parantezli açıklama sayılmaz: "Bond (finance)" genel bir konudur.
    static func isProperName(_ title: String) -> Bool {
        let words = title.split(separator: " ").filter { !$0.hasPrefix("(") }
        return words.count > 1 && words.allSatisfy { $0.first.map { $0.isUppercase || $0.isNumber } ?? false }
    }

    /// Bilgi kutusundan gelen, cümle olmayan parça: "Especialidad dermatología Sinónimos Dermatitis alérgica Eccema alérgico".
    /// Almancada isimler büyük harfle yazıldığı için orada ayırt edilemez.
    static func isInfobox(_ excerpt: String) -> Bool {
        let words = excerpt.split(separator: " ").filter { $0.first?.isLetter == true }
        return words.count >= 6 && words.filter { $0.first?.isUppercase == true }.count * 5 >= words.count * 2
    }

    static func isUnsuitable(title: String, text body: String) -> Bool {
        if title.range(of: skippedTitle, options: .regularExpression) != nil { return true }
        let text = title + " " + plain(body)
        if text.range(of: boilerplate, options: .regularExpression) != nil { return true }
        return text.range(of: heavyTopic, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
