import Foundation

/// İki kelime arasındaki ilişki.
enum WordRelation: String, CaseIterable, Sendable {
    case synonym, antonym

    var opposite: WordRelation { self == .synonym ? .antonym : .synonym }

    var title: String {
        switch self {
        case .synonym: L10n.text("Eş anlamlı")
        case .antonym: L10n.text("Zıt anlamlı")
        }
    }

    /// Dört seçenekli sorunun yönergesi.
    var question: String {
        switch self {
        case .synonym: L10n.text("Eş anlamlısı hangisi?")
        case .antonym: L10n.text("Zıt anlamlısı hangisi?")
        }
    }

    var symbol: String {
        switch self {
        case .synonym: "equal.circle.fill"
        case .antonym: "arrow.left.arrow.right.circle.fill"
        }
    }
}

extension Word {
    func related(by relation: WordRelation) -> [String] {
        relation == .synonym ? synonyms : antonyms
    }
}

/// Eş ve zıt anlam soruları: "wane" kelimesinin eş anlamlısı decline, borrow, arrange, improve kelimelerinden hangisi?
///
/// Dört seçenek de öğrenilen dildedir; anlamları cevaptan sonra gösterilir. Yanlış seçenekler soruyla aynı türden
/// seçilir; soruya ya da cevaba anlamca yakın bir kelime yanlış seçenek olmaz, böylece tek doğru cevap kalır.
struct RelationQuiz {
    /// Bir turdaki soru sayısı.
    static let roundCount = 10

    private struct Option {
        let label: String
        /// Seçeneğin kelime kartı; listedeki her eş/zıt anlamlının kartı yoktur.
        var card: Word?
        /// Cevaptan sonra kartın anlamı yazılsın mı?
        var showsMeaning = true
    }

    private let lang: LearningLanguage
    /// Türkçe anlamlı kartlar: seçeneklerin birbirine karışmaması bunlarla denetlenir.
    private let source: WordRepository
    /// Açıklama dilindeki kartlar: cevaptan sonra gösterilen anlamlar.
    private let shown: WordRepository
    private let words: [Word]
    private let cards: [String: [Word]]
    private let synonyms: [String: Set<String>]
    private let antonyms: [String: Set<String>]

    init(lang: LearningLanguage, source: WordRepository, shown: WordRepository) {
        self.lang = lang
        self.source = source
        self.shown = shown
        words = source.all.filter { $0.lang == lang }
        var cards: [String: [Word]] = [:]
        var links: [WordRelation: [String: Set<String>]] = [.synonym: [:], .antonym: [:]]
        for word in words {
            let key = Self.key(word.term, lang)
            cards[key, default: []].append(word)
            for relation in WordRelation.allCases {
                for term in word.related(by: relation) {
                    let other = Self.key(term, lang)
                    links[relation]?[key, default: []].insert(other)
                    links[relation]?[other, default: []].insert(key)
                }
            }
        }
        self.cards = cards
        synonyms = links[.synonym] ?? [:]
        antonyms = links[.antonym] ?? [:]
    }

    /// Dilde bu ilişkiden turlar çıkaracak kadar veri var mı? (Yeni eklenen bir dilde olmayabilir.)
    static func isOffered(_ relation: WordRelation, lang: LearningLanguage, in words: WordRepository) -> Bool {
        let enough = roundCount * 3
        return words.all.lazy.filter { $0.lang == lang && !$0.related(by: relation).isEmpty }.prefix(enough).count == enough
    }

    // MARK: - Tur

    /// Tek ilişkiden bir tur. Seviyede yeterli kelime yoksa en yakın seviyelerden tamamlanır.
    /// `known`, `focus`: bkz. `QuizBuilder.targets`. `exclude`: son turlarda sorulan kelimeler.
    func round(_ relation: WordRelation, pool: [Word], known: Set<String>, focus: Set<String>, exclude: Set<String>) -> [QuizQuestion] {
        var askable = pool.filter { canAsk($0, relation) }
        let wanted = Self.roundCount * 2
        if askable.count < wanted {
            let inPool = Set(pool.map(\.id))
            let level = pool.first?.level
            let others = words.shuffled().filter { !inPool.contains($0.id) && canAsk($0, relation) }
            askable += others.sorted { Self.distance($0.level, level) < Self.distance($1.level, level) }.prefix(wanted - askable.count)
        }
        let fresh = askable.filter { !exclude.contains($0.id) }
        let targets = QuizBuilder.targets(from: fresh.count >= Self.roundCount ? fresh : askable, known: known, focus: focus, minimum: Self.roundCount)
        var asked = Set<String>()
        var questions: [QuizQuestion] = []
        for word in targets {
            guard questions.count < Self.roundCount else { break }
            guard let question = question(for: word, relation, pool: pool) else { continue }
            // "big → large" ile "large → big" aynı turda gelmesin.
            let keys = [key(question.prompt), key(question.answer)]
            guard asked.isDisjoint(with: keys) else { continue }
            asked.formUnion(keys)
            questions.append(.multipleChoice(question))
        }
        return questions.shuffled()
    }

    // MARK: - Soru

    func canAsk(_ word: Word, _ relation: WordRelation) -> Bool {
        !answers(for: word, relation).isEmpty
    }

    /// Cevap olabilecek karşılıklar: kelimenin kendisi ve iki listede birden geçenler olamaz.
    private func answers(for word: Word, _ relation: WordRelation) -> [String] {
        let excluded = Set(word.related(by: relation.opposite).map(key)).union([key(word.term), ""])
        return word.related(by: relation).filter { !excluded.contains(key($0)) }
    }

    func question(for word: Word, _ relation: WordRelation, pool: [Word]) -> QuizQuestion.MultipleChoice? {
        let word = source.word(id: word.id) ?? word
        guard let answer = answer(for: word, relation) else { return nil }
        let wrong = distractors(for: word, answer: answer, relation, pool: pool)
        guard wrong.count == 3 else { return nil }
        let options = ([answer] + wrong).shuffled()
        var meanings = [word.term: shown.word(id: word.id)?.meaning ?? word.meaning]
        for option in options where option.showsMeaning {
            if let card = option.card { meanings[option.label] = shown.word(id: card.id)?.meaning ?? card.meaning }
        }
        return .init(prompt: word.term, answer: answer.label, options: options.map(\.label), speakable: true, wordId: word.id,
                     relation: relation, meanings: meanings)
    }

    /// Kartı olan ve soruyla aynı kökten gelmeyen karşılık yeğlenir ("happy" için "unhappy" yerine "sad").
    private func answer(for word: Word, _ relation: WordRelation) -> Option? {
        let own = key(word.term)
        let sense = Sense(word)
        let ranked = answers(for: word, relation).enumerated().map { index, term -> (rank: Int, option: Option) in
            var rank = index + (Self.sharesRoot(own, key(term)) ? 4 : 0)
            guard let card = card(for: term, like: word) else { return (rank + 10, Option(label: term)) }
            var option = Option(label: card.term, card: card)
            // Eş anlamlının kartı başka bir anlamı anlatıyor olabilir: "parade" ile "march" eş anlamlıdır ama
            // "march" kartında "mart" yazar. Şaşırtmasın diye o anlam gösterilmez.
            if relation == .synonym, !sense.overlaps(Sense(card)) {
                option.showsMeaning = false
                rank += 3
            }
            return (rank, option)
        }
        return ranked.min { $0.rank < $1.rank }?.option
    }

    /// Aynı türden kart; yazımı aynı birkaç kart varsa anlamı kelimeye yakın olan.
    /// Dönüşlü fiil ayrı bir fiildir: "se révéler" (ortaya çıkmak) için "révéler" (ortaya çıkarmak) kartı kullanılmaz.
    private func card(for term: String, like word: Word) -> Word? {
        let isReflexive = Word.isReflexive(term, lang: lang)
        let matches = (cards[key(term)] ?? []).filter { $0.pos == word.pos && Word.isReflexive($0.term, lang: lang) == isReflexive }
        guard matches.count > 1 else { return matches.first }
        let sense = Sense(word)
        return matches.first { sense.overlaps(Sense($0)) } ?? matches.first
    }

    private func distractors(for word: Word, answer: Option, _ relation: WordRelation, pool: [Word]) -> [Option] {
        let own = key(word.term), right = key(answer.label)
        // Cevap tanımlıklıysa hepsi tanımlıklı, değilse hepsi tanımlıksız yazılır; yoksa cevap kendini belli eder.
        let hasArticle = Word.bareTerm(answer.label, lang: lang) != answer.label
        let form = shape(of: answer.label)
        let close = neighbourhood(of: [own, right])
        let senses = [Sense(word)] + (answer.card.map { [Sense($0)] } ?? [])
        var used: Set<String> = [own, right]
        var picked: [Option] = []

        func take(_ card: Word) {
            let bare = Word.bareTerm(card.term, lang: lang)
            guard card.pos == word.pos, !hasArticle || bare != card.term, used.insert(key(card.term)).inserted else { return }
            picked.append(Option(label: hasArticle ? card.term : bare, card: card))
        }

        // Ters ilişkiden en çok bir seçenek: kelimeyi tanımak yetmesin, ne sorulduğu da okunsun.
        if Bool.random() {
            let rivals = (synonyms[right] ?? []).union(word.related(by: relation).map(key))
            let trap = word.related(by: relation.opposite).lazy
                .filter { self.key($0) != own && !rivals.contains(self.key($0)) }
                .compactMap { self.card(for: $0, like: word) }
                .first { relation == .synonym || senses[0].overlaps(Sense($0)) }
            if let trap { take(trap) }
        }

        func fill(from candidates: [Word], sameShape: Bool) {
            for candidate in candidates {
                guard picked.count < 3 else { return }
                let card = source.word(id: candidate.id) ?? candidate
                let other = key(card.term)
                guard card.pos == word.pos, !used.contains(other), !close.contains(other),
                      !sameShape || shape(of: card.term) == form,
                      !Self.sharesRoot(other, own), !Self.sharesRoot(other, right) else { continue }
                let sense = Sense(card)
                if senses.contains(where: sense.overlaps) { continue }
                take(card)
            }
        }
        fill(from: pool.shuffled(), sameShape: true)
        if picked.count < 3 {
            let nearby = words.filter { Self.distance($0.level, word.level) <= 1 }.shuffled()
            fill(from: nearby, sameShape: true)
            fill(from: nearby, sameShape: false)
        }
        return picked
    }

    // MARK: - Yakınlık

    /// Eş ve zıt anlam bağlarıyla iki adımda ulaşılan kelimeler (kendileri dahil).
    private func neighbourhood(of keys: [String]) -> Set<String> {
        var close = Set(keys)
        for key in keys {
            let linked = (synonyms[key] ?? []).union(antonyms[key] ?? [])
            close.formUnion(linked)
            for other in linked {
                close.formUnion(synonyms[other] ?? [])
                close.formUnion(antonyms[other] ?? [])
            }
        }
        return close
    }

    private enum Shape { case word, phrase, sentence }

    /// Seçenekler biçimce de benzesin: tek kelime, kısa ifade ("by mistake") ya da cümle ("I'll see what I can do").
    private func shape(of term: String) -> Shape {
        let bare = Word.bareTerm(term, lang: lang)
        let count = bare.split(separator: " ").count
        guard count > 1 else { return .word }
        let isCapitalized = lang != .de && bare.first?.isUppercase == true
        return count > 4 || isCapitalized || bare.last.map { "?!.…".contains($0) } == true ? .sentence : .phrase
    }

    private func key(_ term: String) -> String { Self.key(term, lang) }

    private static func key(_ term: String, _ lang: LearningLanguage) -> String {
        QuizBuilder.normalizedTerm(Word.bareTerm(term, lang: lang))
    }

    /// "hopeful / hopeless", "happy / unhappy".
    private static func sharesRoot(_ a: String, _ b: String) -> Bool {
        if min(a.count, b.count) >= 3, a.contains(b) || b.contains(a) { return true }
        return a.commonPrefix(with: b).count >= 4
    }

    private static func distance(_ a: Level?, _ b: Level?) -> Int {
        abs((a?.index ?? 0) - (b?.index ?? 0))
    }
}

/// Bir kartın anlamının kaba parmak izi: Türkçe anlamdaki kökler ve İngilizce tanımdaki sözcükler.
/// Biri bile ortaksa iki kart anlamca yakın sayılır; yanlış seçeneklerde fazladan elemek zararsızdır.
private struct Sense {
    private let roots: Set<String>
    private let english: Set<String>

    init(_ word: Word) {
        roots = Self.tokens(word.meaning, locale: Self.turkish, ignoring: Self.commonTurkish)
        english = Self.tokens(word.meaningEn ?? "", locale: Self.posix, ignoring: Self.commonEnglish)
            .union(word.lang == .en ? Self.tokens(word.term, locale: Self.posix, ignoring: Self.commonEnglish) : [])
    }

    func overlaps(_ other: Sense) -> Bool {
        if !english.isDisjoint(with: other.english) || !roots.isDisjoint(with: other.roots) { return true }
        // "kök" ile "köken" de yakındır.
        return roots.contains { a in other.roots.contains { b in min(a.count, b.count) >= 3 && (a.hasPrefix(b) || b.hasPrefix(a)) } }
    }

    /// Parantez içi açıklamalar atılır; sözcüklerin ilk beş harfi alınır ("azalmak", "azalma" → "azalm").
    private static func tokens(_ text: String, locale: Locale, ignoring common: Set<String>) -> Set<String> {
        var depth = 0
        var plain = ""
        for character in text.lowercased(with: locale) {
            if character == "(" { depth += 1 } else if character == ")" { depth = max(0, depth - 1); plain += " " } else if depth == 0 { plain.append(character) }
        }
        let all = Set(plain.split { !$0.isLetter }.map { String($0.prefix(5)) })
        let telling = all.subtracting(common)
        // "yapmak" gibi yalnızca genel sözcüklerden oluşan anlamlar da kendi aralarında karşılaştırılır.
        return telling.isEmpty ? all : telling
    }

    private static let turkish = Locale(identifier: "tr")
    private static let posix = Locale(identifier: "en_US_POSIX")

    private static let commonTurkish: Set<String> = [
        "etmek", "olmak", "yapma", "verme", "almak", "gelme", "gitme", "getir", "olara", "olan", "ilgil", "durum", "şekil", "biçim", "hale",
        "bir", "biri", "birin", "çok", "daha", "en", "ne", "bu", "o", "ki", "her", "kendi", "başka", "şey", "kişi", "yer", "yerin", "zaman",
        "kadar", "sonra", "için", "gibi", "ile", "veya", "ya", "da", "de", "e", "a", "i", "ı", "var"
    ]

    private static let commonEnglish: Set<String> = Set([
        "a", "an", "the", "to", "of", "in", "on", "at", "by", "as", "or", "and", "for", "from", "with", "that", "this", "it", "its", "is", "are", "be", "been", "being", "was", "were",
        "something", "someone", "somebody", "person", "people", "thing", "things", "place", "one", "ones", "you", "your", "they", "their", "them", "who", "what", "which", "where", "when", "how",
        "make", "makes", "making", "made", "do", "does", "doing", "done", "have", "has", "having", "get", "give", "take", "put", "go", "come", "become", "use", "used", "way", "very", "also",
        "not", "no", "more", "most", "much", "many", "than", "about", "into", "out", "up", "off", "over", "after", "before", "because", "so", "such", "can", "will", "if", "then",
        "time", "part", "kind", "type", "act", "state", "relating", "especially", "particular", "other", "another", "same", "any", "all", "some", "each", "usually", "often"
    ].map { String($0.prefix(5)) })
}
