import Foundation
import Observation

/// Günlük pratik ve alıştırmaların ortak soru akışı.
/// Çoktan seçmeli: seçim anında kontrol edilir. Eşleştirme: önce kelime, sonra anlam.
@MainActor
@Observable
final class QuizSessionViewModel {
    enum Kind: Equatable {
        case daily
        case drill(step: Int)
    }

    enum DrillOutcome: Equatable {
        case unlockedNext
        case completedJourney
        case replayed
        case failed
    }

    struct Flash: Equatable {
        let word: Int
        let meaning: Int
    }

    let kind: Kind
    private(set) var questions: [QuizQuestion]
    private(set) var index = 0
    private(set) var picked: Int?
    private(set) var matched: Set<Int> = []
    private(set) var wordPick: Int?
    private(set) var flash: Flash?
    private(set) var matchHadMistake = false
    private(set) var correct = 0
    private(set) var finished = false
    var drillOutcome: DrillOutcome = .failed

    private let onFinish: (Int, Int) -> Void

    static let drillPassMark = 12

    init(kind: Kind, questions: [QuizQuestion], onFinish: @escaping (_ correct: Int, _ total: Int) -> Void) {
        self.kind = kind
        self.questions = questions
        self.onFinish = onFinish
    }

    var total: Int { questions.count }
    var current: QuizQuestion? { questions.indices.contains(index) ? questions[index] : nil }
    var progress: Double { total == 0 ? 0 : Double(index + 1) / Double(total) }
    var isLast: Bool { index >= total - 1 }
    var passed: Bool { kind == .daily || correct >= Self.drillPassMark }

    var canAdvance: Bool {
        guard !finished else { return false }
        switch current {
        case .multipleChoice: return picked != nil
        case .match(let q): return matched.count == q.pairs.count
        case nil: return false
        }
    }

    var nextLabel: String {
        if case .match = current, kind == .daily { return L10n.text("Devam Et") }
        return isLast ? L10n.text("Sonuçları Gör") : L10n.text("Sonraki Soru")
    }

    // MARK: Çoktan seçmeli

    func pick(_ option: Int) {
        guard !finished, picked == nil, case .multipleChoice = current else { return }
        picked = option
    }

    func isPickedCorrect() -> Bool {
        guard let picked, case .multipleChoice(let q) = current else { return false }
        return q.options[picked] == q.answer
    }

    // MARK: Eşleştirme

    func selectWord(_ i: Int) {
        guard !finished, flash == nil, !matched.contains(i) else { return }
        wordPick = wordPick == i ? nil : i
    }

    func selectMeaning(at position: Int) {
        guard !finished, flash == nil, let word = wordPick, case .match(let q) = current else { return }
        let pairIndex = q.meaningOrder[position]
        if pairIndex == word {
            matched.insert(word)
            wordPick = nil
        } else {
            matchHadMistake = true
            flash = Flash(word: word, meaning: position)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                self.flash = nil
                self.wordPick = nil
            }
        }
    }

    var matchHint: String? {
        guard case .match(let q) = current else { return nil }
        if flash != nil { return L10n.text("Bu eşleşme değil. Yeniden dene.") }
        if matched.count == q.pairs.count {
            return matchHadMistake ? L10n.text("Eşleşmeler tamam.") : L10n.text("Harika, ilk denemede bildin!")
        }
        return wordPick == nil ? nil : L10n.text("Şimdi anlamı seç.")
    }

    // MARK: Akış

    func advance() {
        guard !finished, canAdvance else { return }
        switch current {
        case .multipleChoice: if isPickedCorrect() { correct += 1 }
        case .match: if !matchHadMistake { correct += 1 }
        case nil: break
        }
        if isLast {
            finished = true
            onFinish(correct, total)
            return
        }
        index += 1
        picked = nil
        matched = []
        wordPick = nil
        flash = nil
        matchHadMistake = false
    }
}

/// Soru üretimi — uygulamayla gelen kelime havuzundan.
enum QuizBuilder {
    /// Günlük pratik: 5 soru (ÇS, eşleştir, ÇS, eşleştir, ÇS).
    static func daily(pool: [Word]) -> [QuizQuestion] {
        var bag = pool.shuffled()
        guard bag.count >= 9 else { return [] }
        func takeOne() -> Word? {
            guard !bag.isEmpty else { return nil }
            return bag.removeFirst()
        }
        func takeDistinctMatchTriplet() -> [Word]? {
            var chosen: [Word] = []
            var usedTerms = Set<String>()
            var usedTokens = Set<String>()
            var consumedIndices: [Int] = []
            for (idx, candidate) in bag.enumerated() {
                let termKey = normalizedTerm(candidate.term)
                let tokens = meaningTokens(candidate.meaning)
                guard !usedTerms.contains(termKey), usedTokens.isDisjoint(with: tokens) else { continue }
                chosen.append(candidate)
                usedTerms.insert(termKey)
                usedTokens.formUnion(tokens)
                consumedIndices.append(idx)
                if chosen.count == 3 { break }
            }
            if chosen.count == 3 {
                for idx in consumedIndices.reversed() { bag.remove(at: idx) }
                return chosen
            }
            // Çok dar havuzda katı kural yetmezse havuzun tamamından tamamla.
            return buildMatchTriplet(anchor: bag.first, from: pool)
        }
        let plan: [Bool] = [true, false, true, false, true]
        return plan.compactMap { isMC in
            if isMC {
                guard let w = takeOne() else { return nil }
                return forwardChoice(for: w, pool: pool)
            }
            guard let words = takeDistinctMatchTriplet(), words.count == 3 else { return nil }
            return match(words)
        }
    }

    /// Alıştırma: 15 soru (5 yabancı→TR, 5 TR→yabancı, 5 eşleştirme), karışık sırada.
    /// Her adım havuzdaki sıradaki `wordsPerStep` yeni kelimeye odaklanır; son adım 5'ten az
    /// kelime içeriyorsa önceki adımlardan farklı tekrar kelimeleriyle 5'e tamamlanır.
    static func drill(pool: [Word], step: Int, wordsPerStep: Int) -> [QuizQuestion] {
        guard pool.count >= 8 else { return [] }
        var generator = SeededGenerator(seed: UInt64(step * 7919 + Int.random(in: 0...999)))
        let start = step * wordsPerStep
        let fresh = start < pool.count ? Array(pool[start..<min(start + wordsPerStep, pool.count)]) : []
        let review = Array(pool[..<min(start, pool.count)])

        var focus = fresh
        if focus.count < wordsPerStep {
            let freshIds = Set(focus.map(\.id))
            let fillersSource = review.isEmpty ? pool.filter { !freshIds.contains($0.id) } : review.filter { !freshIds.contains($0.id) }
            let needed = min(wordsPerStep - focus.count, fillersSource.count)
            focus.append(contentsOf: fillersSource.shuffled(using: &generator).prefix(needed))
        }
        if focus.isEmpty {
            focus = Array(pool.shuffled(using: &generator).prefix(wordsPerStep))
        }
        let matchSet = fresh.isEmpty ? pool : (fresh + review)

        var items: [QuizQuestion] = []
        let forward = focus.shuffled(using: &generator)
        for i in 0..<5 {
            let w = forward[i % forward.count]
            items.append(forwardChoice(for: w, pool: pool))
        }
        let backward = focus.shuffled(using: &generator)
        for i in 0..<5 {
            let w = backward[i % backward.count]
            items.append(backwardChoice(for: w, pool: pool))
        }
        for i in 0..<5 {
            let anchor = focus[i % focus.count]
            let candidates = (matchSet.count >= 3 ? matchSet : pool).shuffled(using: &generator)
            let triplet = buildMatchTriplet(anchor: anchor, from: candidates, fallback: pool.shuffled(using: &generator)) ?? [anchor]
            items.append(match(triplet))
        }
        return items.shuffled(using: &generator)
    }

    /// Yabancı kelime → Türkçe anlam: aynı yabancı terimi veya aynı Türkçe anlamı paylaşan
    /// çeldiriciler elenir, böylece tek doğru yanıt kalır.
    private static func forwardChoice(for word: Word, pool: [Word]) -> QuizQuestion {
        let answerTerm = normalizedTerm(word.term)
        var usedTokens = meaningTokens(word.meaning)
        var others: [String] = []
        for candidate in pool.shuffled() {
            guard normalizedTerm(candidate.term) != answerTerm else { continue }
            let tokens = meaningTokens(candidate.meaning)
            guard usedTokens.isDisjoint(with: tokens) else { continue }
            others.append(candidate.meaning)
            usedTokens.formUnion(tokens)
            if others.count == 3 { break }
        }
        if others.count < 3 {
            let seen = Set([word.meaning] + others)
            let extra = pool.map(\.meaning).filter { !seen.contains($0) }.shuffled().prefix(3 - others.count)
            others.append(contentsOf: extra)
        }
        return .multipleChoice(.init(prompt: word.term, answer: word.meaning, options: ([word.meaning] + others).shuffled(), speakable: true))
    }

    /// Türkçe anlam → yabancı kelime: aynı Türkçe anlamı paylaşan tüm eş anlamlılar
    /// (ör. `bike` ve `bicycle` → "bisiklet") yanlış seçeneklerden çıkarılır.
    private static func backwardChoice(for word: Word, pool: [Word]) -> QuizQuestion {
        let answerTokens = meaningTokens(word.meaning)
        var usedTerms: Set<String> = [normalizedTerm(word.term)]
        var others: [String] = []
        for candidate in pool.shuffled() {
            let candTerm = normalizedTerm(candidate.term)
            guard !usedTerms.contains(candTerm) else { continue }
            guard answerTokens.isDisjoint(with: meaningTokens(candidate.meaning)) else { continue }
            others.append(candidate.term)
            usedTerms.insert(candTerm)
            if others.count == 3 { break }
        }
        if others.count < 3 {
            let extra = pool.filter { !usedTerms.contains(normalizedTerm($0.term)) }.map(\.term).shuffled().prefix(3 - others.count)
            others.append(contentsOf: extra)
        }
        return .multipleChoice(.init(prompt: word.meaning, answer: word.term, options: ([word.term] + others).shuffled(), speakable: false))
    }

    /// Eşleştirme üçlüsü: hem yabancı terimler hem Türkçe anlamlar kesin olarak benzersizdir.
    private static func buildMatchTriplet(anchor: Word?, from primary: [Word], fallback: [Word] = []) -> [Word]? {
        guard let anchor else { return nil }
        var chosen: [Word] = [anchor]
        var usedTerms: Set<String> = [normalizedTerm(anchor.term)]
        var usedTokens = meaningTokens(anchor.meaning)

        func collect(from source: [Word]) {
            for candidate in source {
                guard chosen.count < 3 else { break }
                guard candidate.id != anchor.id else { continue }
                let termKey = normalizedTerm(candidate.term)
                let tokens = meaningTokens(candidate.meaning)
                guard !usedTerms.contains(termKey), usedTokens.isDisjoint(with: tokens) else { continue }
                chosen.append(candidate)
                usedTerms.insert(termKey)
                usedTokens.formUnion(tokens)
            }
        }

        collect(from: primary)
        if chosen.count < 3, !fallback.isEmpty {
            collect(from: fallback)
        }
        if chosen.count < 3 {
            let existingIds = Set(chosen.map(\.id))
            let extra = (primary + fallback).filter { !existingIds.contains($0.id) }.prefix(3 - chosen.count)
            chosen.append(contentsOf: extra)
        }
        return chosen.count == 3 ? chosen : nil
    }

    static func normalizedTerm(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: Locale(identifier: "en_US_POSIX"))
    }

    static func meaningTokens(_ text: String) -> Set<String> {
        let tr = Locale(identifier: "tr")
        let full = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: tr)
        var tokens: Set<String> = full.isEmpty ? [] : [full]
        let parts = full.components(separatedBy: CharacterSet(charactersIn: ",;/"))
        for part in parts {
            let clean = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { tokens.insert(clean) }
        }
        return tokens
    }

    private static func match(_ words: [Word]) -> QuizQuestion {
        .match(.init(pairs: words.map { ($0.term, $0.meaning) }, meaningOrder: Array(0..<words.count).shuffled()))
    }
}

/// Tekrarlanabilir karıştırma için basit üreteç.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
