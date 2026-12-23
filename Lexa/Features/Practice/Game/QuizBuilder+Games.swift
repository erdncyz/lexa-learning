import Foundation

/// Köprü Kur, Hafıza Kartları, Harf Çarkı ve Kelime Avı oyunlarının soruları.
extension QuizBuilder {
    /// Uygun kelimelerden soru sırasını seçer (son sorulanlar ve bilinenler elenmiş, öğrenilecekler önde).
    typealias Selection = (_ eligible: [Word], _ count: Int) -> [Word]

    // MARK: Yazım

    /// Terimin yazılacak kısmı: baştaki tanımlık ya da "to / sich / se" ayrılır, geriye tek kelime
    /// kalmalıdır. "die Reise" → ("die ", "Reise"); "ice cream" → nil.
    static func spelling(_ word: Word) -> (prefix: String, core: String)? {
        let term = word.term.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = term.lowercased()
        let particle = particles[word.lang.rawValue]?.first { lowered.hasPrefix($0) && term.count > $0.count }
        let prefix = String(term.prefix(particle?.count ?? 0))
        let core = String(term.dropFirst(prefix.count))
        guard !core.isEmpty, core.allSatisfy(\.isLetter) else { return nil }
        return (prefix, core)
    }

    private static let particles: [String: [String]] = [
        "en": ["the ", "a ", "an ", "to "],
        "de": ["der ", "die ", "das ", "sich "],
        "es": ["el ", "la ", "los ", "las ", "un ", "una "],
        "fr": ["le ", "la ", "les ", "l’", "l'", "un ", "une ", "se ", "s’", "s'"]
    ]

    /// Harf çarkında ve harf tablosunda görünen büyük harf ("ß" büyütülünce iki harf olur; olduğu gibi kalır).
    static func capital(_ letter: Character) -> String {
        letter == "ß" ? "ß" : String(letter).uppercased()
    }

    // MARK: Köprü Kur

    /// Örnek cümlede kelimenin geçtiği yer: çekimsiz ve tam kelime olarak. Karta sığmayan
    /// uzun cümleler ve kalasa sığmayan uzun kelimeler elenir.
    static func blank(in word: Word) -> Range<String.Index>? {
        guard let example = word.example, example.count <= 65, let core = spelling(word)?.core, core.count <= 14 else { return nil }
        var start = example.startIndex
        while let range = example.range(of: core, options: .caseInsensitive, range: start..<example.endIndex) {
            let before = range.lowerBound > example.startIndex ? example[example.index(before: range.lowerBound)] : " "
            let after = range.upperBound < example.endIndex ? example[range.upperBound] : " "
            if !before.isLetter, !after.isLetter { return range }
            start = range.upperBound
        }
        return nil
    }

    /// Boşluğun soru metnindeki karşılığı; kart bunu çizgi, cevaptan sonra kelime olarak gösterir.
    static let blankMark = "____"

    static func bridge(pool: [Word], count: Int, select: Selection) -> [WordGameModel.Question] {
        let eligible = pool.filter { blank(in: $0) != nil }
        guard eligible.count >= 6 else { return [] }
        let words = Array(select(eligible, count).prefix(count)).shuffled()
        let slots = balancedSlots(count: words.count, choices: 3)
        return words.enumerated().compactMap { i, word in
            guard let example = word.example, let range = blank(in: word), let core = spelling(word)?.core else { return nil }
            var options = planks(for: word, core: core, sentence: example, pool: eligible)
            guard options.count == 2 else { return nil }
            options.insert(core, at: slots[i])
            return .init(wordId: word.id, prompt: example.replacingCharacters(in: range, with: blankMark),
                         options: options, answerIndex: slots[i], isForward: false, word: word)
        }
    }

    /// Yanlış kalaslar: aynı türden, yakın uzunlukta, anlamı ayrı iki kelime.
    private static func planks(for word: Word, core: String, sentence: String, pool: [Word]) -> [String] {
        let meaning = meaningTokens(word.meaning)
        let related = Set(word.synonyms.map(normalizedTerm))
        var used: Set<String> = [normalizedTerm(core)]
        let ranked = pool.shuffled().prefix(400).compactMap { candidate -> (word: Word, core: String, score: Int)? in
            guard candidate.id != word.id, let other = spelling(candidate)?.core else { return nil }
            return (candidate, other, (candidate.pos == word.pos ? 0 : 20) + abs(other.count - core.count))
        }.sorted { $0.score < $1.score }
        var result: [String] = []
        for candidate in ranked {
            let key = normalizedTerm(candidate.core)
            guard !used.contains(key), !related.contains(key), !related.contains(normalizedTerm(candidate.word.term)),
                  meaning.isDisjoint(with: meaningTokens(candidate.word.meaning)),
                  sentence.range(of: candidate.core, options: .caseInsensitive) == nil else { continue }
            used.insert(key)
            result.append(candidate.core)
            if result.count == 2 { break }
        }
        return result
    }

    // MARK: Harf Çarkı

    /// Çarka 3–8 harf sığar; kelimeler oyun ilerledikçe uzar.
    static func wheel(pool: [Word], count: Int, select: Selection) -> [WordGameModel.Question] {
        let eligible = pool.filter { (3...8).contains(spelling($0)?.core.count ?? 0) }
        guard eligible.count >= 6 else { return [] }
        return select(eligible, count).prefix(count)
            .sorted { (spelling($0)?.core.count ?? 0) < (spelling($1)?.core.count ?? 0) }
            .map { .init(wordId: $0.id, prompt: $0.term, options: [$0.term], answerIndex: 0, isForward: true, word: $0) }
    }

    // MARK: Tablolar

    /// Hafıza kartları: 4, 6 ve 6 çift. Karta sığan kısa anlamlar seçilir; açıklama dili uzun
    /// tanımlar kullanıyorsa havuzdaki en kısa anlamlara dönülür.
    static func memory(pool: [Word], select: Selection) -> [WordGameModel.Question] {
        let sizes = [4, 6, 6]
        var eligible = pool.filter { word in
            let longest = word.meaning.split(separator: " ").map(\.count).max() ?? 0
            return word.term.count <= 18 && word.meaning.count <= 28 && longest <= 13
        }
        if eligible.count < 40 {
            eligible = Array(pool.sorted { $0.meaning.count + $0.term.count < $1.meaning.count + $1.term.count }.prefix(60))
        }
        return boards(sizes, eligible: eligible, select: select) { _, _ in false }
    }

    /// Kelime avı: tablo başına 4 kelime (3–8 harf). Biri ötekinin içinde geçen kelimeler aynı tabloya girmez.
    static func search(pool: [Word], select: Selection) -> [WordGameModel.Question] {
        var eligible = pool.filter { (3...8).contains(spelling($0)?.core.count ?? 0) }
        let short = eligible.filter { $0.meaning.count <= 32 }
        if short.count >= 40 { eligible = short }
        return boards([4, 4, 4], eligible: eligible, select: select) { a, b in
            guard let first = spelling(a)?.core.lowercased(), let second = spelling(b)?.core.lowercased() else { return true }
            return first.contains(second) || second.contains(first)
        }
    }

    /// Kelimeleri tablolara böler; bir tabloda aynı yazım ya da ortak anlam bulunmaz.
    /// Havuz küçükse kelimeler sonraki tablolarda tekrar edebilir.
    private static func boards(_ sizes: [Int], eligible: [Word], select: Selection,
                               clash: (Word, Word) -> Bool) -> [WordGameModel.Question] {
        guard eligible.count >= 6 else { return [] }
        let needed = sizes.reduce(0, +)
        var queue = Array(select(eligible, needed).prefix(needed * 4))
        return sizes.compactMap { size in
            var board: [Word] = []
            var terms = Set<String>()
            var meanings = Set<String>()
            func fits(_ word: Word) -> Bool {
                guard board.count < size, !terms.contains(normalizedTerm(word.term)),
                      meanings.isDisjoint(with: meaningTokens(word.meaning)) else { return false }
                return !board.contains { clash($0, word) }
            }
            func place(_ word: Word) {
                board.append(word)
                terms.insert(normalizedTerm(word.term))
                meanings.formUnion(meaningTokens(word.meaning))
            }
            queue.removeAll { word in
                guard fits(word) else { return false }
                place(word)
                return true
            }
            for word in eligible.shuffled() where board.count < size && fits(word) { place(word) }
            guard board.count == size else { return nil }
            return .init(wordId: board[0].id, prompt: "", options: [board.map(\.term).joined(separator: ", ")],
                         answerIndex: 0, isForward: true, word: board[0], words: board)
        }
    }
}
