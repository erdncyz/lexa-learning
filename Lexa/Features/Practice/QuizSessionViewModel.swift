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
        /// Eş ya da zıt anlam turu.
        case relations(WordRelation)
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

    /// Sonuç ekranındaki "Bildiklerime ekle" önerisinin durumu.
    enum KnownOffer: Equatable {
        case pending
        case added(Int)
        case skipped
    }

    var knownOffer: KnownOffer = .pending
    /// Doğru cevaplanan kelimeler (ilk görülme sırasıyla).
    private var correctWordIds: [String] = []
    /// Oturumda en az bir kez yanlış cevaplanan kelimeler.
    private var missedWordIds: Set<String> = []
    /// Eşleştirmede yanlış eşlenen kelimeler (mevcut soru).
    private var matchMissedIndices: Set<Int> = []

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
    /// Geçme sınırı yalnızca alıştırma adımlarında vardır.
    var passed: Bool {
        if case .drill = kind { return correct >= Self.drillPassMark }
        return true
    }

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
            matchMissedIndices.insert(word)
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
        case .multipleChoice(let q):
            let ok = isPickedCorrect()
            if ok { correct += 1 }
            if let id = q.wordId { record(id, ok: ok) }
        case .match(let q):
            if !matchHadMistake { correct += 1 }
            for (i, id) in q.wordIds.enumerated() { record(id, ok: !matchMissedIndices.contains(i)) }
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
        matchMissedIndices = []
    }

    private func record(_ id: String, ok: Bool) {
        if ok {
            if !correctWordIds.contains(id) { correctWordIds.append(id) }
        } else {
            missedWordIds.insert(id)
        }
    }

    /// Oturumda her sorulduğunda doğru cevaplanan kelimeler.
    var masteredWordIds: [String] {
        correctWordIds.filter { !missedWordIds.contains($0) }
    }
}

/// Soru üretimi — uygulamayla gelen kelime havuzundan.
enum QuizBuilder {
    private enum DailySlot { case meaning, match, relation(WordRelation) }

    /// Günlük pratik: 5 soru (anlam, eşleştirme, eş anlam, eşleştirme, zıt anlam).
    /// Eş ya da zıt anlamlısı olan kelime çıkmazsa yerine anlam sorusu gelir.
    /// `known`: kullanıcının "Biliyorum" dediği kelimeler soru olarak gelmez (yalnızca çeldirici olabilir).
    /// `focus`: "Öğreneceklerim" kelimeleri; havuzdaysa sorulara öncelikle girer.
    static func daily(pool: [Word], known: Set<String> = [], focus: Set<String> = [], relations: RelationQuiz? = nil) -> [QuizQuestion] {
        var bag = targets(from: pool, known: known, focus: focus, minimum: 9)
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
        func takeRelation(_ relation: WordRelation) -> QuizQuestion? {
            guard let relations else { return nil }
            for (index, word) in bag.enumerated() {
                guard let question = relations.question(for: word, relation, pool: pool) else { continue }
                bag.remove(at: index)
                return .multipleChoice(question)
            }
            return nil
        }
        let plan: [DailySlot] = [.meaning, .match, .relation(.synonym), .match, .relation(.antonym)]
        return plan.compactMap { slot in
            switch slot {
            case .match:
                guard let words = takeDistinctMatchTriplet(), words.count == 3 else { return nil }
                return match(words)
            case .relation(let relation):
                if let question = takeRelation(relation) { return question }
            case .meaning:
                break
            }
            return takeOne().map { forwardChoice(for: $0, pool: pool) }
        }
    }

    /// Alıştırma: 15 soru (5 yabancı→TR, 5 TR→yabancı, 5 eşleştirme), karışık sırada.
    /// Adımın kelimeleri arasında varsa yabancı→TR sorularından biri eş, biri zıt anlam sorusu olur;
    /// bunlar kelimelerin anlamı görüldükten sonra, sona yakın gelir.
    /// Her adım havuzdaki sıradaki `wordsPerStep` yeni kelimeye odaklanır; son adım 5'ten az
    /// kelime içeriyorsa önceki adımlardan farklı tekrar kelimeleriyle 5'e tamamlanır.
    static func drill(pool: [Word], step: Int, wordsPerStep: Int, relations: RelationQuiz? = nil) -> [QuizQuestion] {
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
        var forward = focus.shuffled(using: &generator)
        var late: [QuizQuestion] = []
        for relation in WordRelation.allCases where forward.count > 1 {
            for (index, word) in forward.enumerated() {
                guard let question = relations?.question(for: word, relation, pool: pool) else { continue }
                forward.remove(at: index)
                late.append(.multipleChoice(question))
                break
            }
        }
        for i in 0..<(5 - late.count) {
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
        items.shuffle(using: &generator)
        for question in late {
            items.insert(question, at: Int.random(in: max(0, items.count - 3)...items.count, using: &generator))
        }
        return items
    }

    /// Sapan oyunu: 3 seçenekli sorular (yabancı→TR ve TR→yabancı dönüşümlü).
    /// Kelimeler kullanıcının seviyesindeki tüm havuzdan rastgele gelir; tekrar için
    /// alıştırmada öğrenilenlerden en fazla 2 tanesi karışır. `exclude`: son oyunlarda
    /// sorulanlar (havuz yeterliyse tekrar gelmez).
    /// `known` kelimeler soru olmaz (çeldirici olabilir); `focus` ("Öğreneceklerim") kelimelerinden
    /// en fazla 2 tanesi tekrar olarak öne alınır.
    static func game(pool: [Word], learnedCount: Int, count: Int, exclude: Set<String> = [], known: Set<String> = [], focus: Set<String> = []) -> [WordGameModel.Question] {
        guard pool.count >= 6 else { return [] }
        // Bilinenler havuz yettiği sürece elenir; çok azsa tüm havuza dönülür.
        let unknown = pool.filter { !known.contains($0.id) }
        let candidates = unknown.count >= count ? unknown : pool
        var fresh = candidates.filter { !exclude.contains($0.id) }
        if fresh.count < count { fresh = candidates }
        let learnedIds = Set(pool.prefix(min(learnedCount, pool.count)).map(\.id))
        let focusReview = fresh.filter { focus.contains($0.id) }.shuffled().prefix(2)
        let focusIds = Set(focusReview.map(\.id))
        let learnedReview = fresh.filter { learnedIds.contains($0.id) && !focusIds.contains($0.id) }.shuffled()
            .prefix(max(0, 3 - focusReview.count))
        let review = Array(focusReview) + Array(learnedReview)
        let reviewIds = Set(review.map(\.id))
        let others = fresh.filter { !reviewIds.contains($0.id) }.shuffled().prefix(count - review.count)
        let picks = Array(review + others).shuffled()
        let slots = balancedSlots(count: picks.count, choices: 3)
        return picks.enumerated().compactMap { i, word in
            let isForward = i.isMultiple(of: 2)
            let question = isForward ? forwardChoice(for: word, pool: pool) : backwardChoice(for: word, pool: pool)
            guard case .multipleChoice(let mc) = question else { return nil }
            var options = Array(mc.options.filter { $0 != mc.answer }.prefix(2)).shuffled()
            guard options.count == 2 else { return nil }
            let answerIndex = slots[i]
            options.insert(mc.answer, at: answerIndex)
            return .init(wordId: word.id, prompt: mc.prompt, options: options, answerIndex: answerIndex, isForward: isForward)
        }
    }

    /// Bulmaca oyunlarının soruları: cevap her zaman yabancı kelimedir, seçenekler 3 kelime.
    /// Adam asmacada çok uzun ya da harfsiz ifadeler elenir; dinlemede çeldiriciler sesçe yakın seçilir.
    static func puzzle(_ kind: GameKind, pool: [Word], learnedCount: Int, count: Int, exclude: Set<String> = [], known: Set<String> = [], focus: Set<String> = []) -> [WordGameModel.Question] {
        let select: Selection = { eligible, count in
            let fresh = eligible.filter { !exclude.contains($0.id) }
            return targets(from: fresh.count >= count ? fresh : eligible, known: known, focus: focus, minimum: count)
        }
        switch kind {
        case .bridge: return bridge(pool: pool, count: count, select: select)
        case .wheel: return wheel(pool: pool, count: count, select: select)
        case .memory: return memory(pool: pool, select: select)
        case .search: return search(pool: pool, select: select)
        default: break
        }
        let eligible: [Word] = switch kind {
        case .hangman: pool.filter(isHangmanFriendly)
        case .sentence: pool.filter { sentenceTokens($0) != nil }
        case .speak: pool.filter(isSpeakFriendly)
        default: pool
        }
        guard eligible.count >= 6, pool.count >= 6 else { return [] }
        var words = select(eligible, count)
        // Hızlı turda havuz küçükse kartlar karışık sırayla tekrar eder.
        while kind.isTimed, words.count < count { words += eligible.shuffled() }
        // "Öğreneceklerim" kelimeleri seçime öncelikli girer ama sıra karışır: oyun hep aynı kelimeyle başlamaz.
        let picks = Array(words.prefix(count)).shuffled()
        let slots = balancedSlots(count: picks.count, choices: 3)
        return picks.enumerated().compactMap { i, word in
            switch kind {
            case .sentence:
                guard let example = word.example else { return nil }
                return .init(wordId: word.id, prompt: word.term, options: [example], answerIndex: 0, isForward: true, word: word)
            case .speak:
                return .init(wordId: word.id, prompt: word.term, options: [word.term], answerIndex: 0, isForward: true, word: word)
            case .fast:
                // Yarı yarıya doğru anlam / başka bir kelimenin anlamı. options = [gösterilen, gerçek].
                let showTrue = Bool.random()
                var shown = word.meaning
                if !showTrue, case .multipleChoice(let mc) = forwardChoice(for: word, pool: pool),
                   let wrong = mc.options.first(where: { $0 != mc.answer }) {
                    shown = wrong
                }
                return .init(wordId: word.id, prompt: word.term, options: [shown, word.meaning],
                             answerIndex: shown == word.meaning ? 0 : 1, isForward: true, word: word)
            default:
                break
            }
            let distractors = kind == .listen ? soundAlikes(for: word, pool: pool) : nil
            var options: [String]
            if let distractors, distractors.count == 2 {
                options = distractors
            } else {
                guard case .multipleChoice(let mc) = backwardChoice(for: word, pool: pool) else { return nil }
                options = Array(mc.options.filter { $0 != mc.answer }.prefix(2))
            }
            guard options.count == 2 else { return nil }
            let answerIndex = slots[i]
            options.shuffle()
            options.insert(word.term, at: answerIndex)
            return .init(wordId: word.id, prompt: word.term, options: options, answerIndex: answerIndex, isForward: true, word: word)
        }
    }

    /// Cümle Kur için örnek cümlenin kelimeleri: 3–9 parça, çevirisi olan cümleler.
    static func sentenceTokens(_ word: Word) -> [String]? {
        guard let example = word.example, let translation = word.exampleTr, !translation.isEmpty else { return nil }
        let tokens = example.split(separator: " ").map(String.init)
        return (3...9).contains(tokens.count) ? tokens : nil
    }

    /// Söyle Bakalım: konuşma tanımanın güvenle yakalayabileceği kısa ifadeler (en çok 3 kelime).
    static func isSpeakFriendly(_ word: Word) -> Bool {
        let parts = word.term.split(separator: " ").count
        return parts <= 3 && word.term.filter(\.isLetter).count >= 2
    }

    /// Harf tahminine uygun: en az 3, en çok 14 harf, en fazla iki kelime.
    static func isHangmanFriendly(_ word: Word) -> Bool {
        let letters = word.term.filter(\.isLetter).count
        let parts = word.term.split(whereSeparator: { $0 == " " || $0 == "-" }).count
        return (3...14).contains(letters) && parts <= 2
    }

    /// Dinleme için yazılışı/sesi yakın iki çeldirici: aynı ilk harf ve yakın uzunluk öne alınır.
    private static func soundAlikes(for word: Word, pool: [Word]) -> [String] {
        let target = normalizedTerm(word.term)
        let first = target.first
        var seen: Set<String> = [target]
        func score(_ w: Word) -> Int {
            let t = normalizedTerm(w.term)
            return abs(t.count - target.count) + (t.first == first ? 0 : 3)
        }
        let ranked = pool.shuffled()
            .filter { !normalizedTerm($0.term).isEmpty }
            .sorted { score($0) < score($1) }
        var picks: [String] = []
        for candidate in ranked {
            let key = normalizedTerm(candidate.term)
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            picks.append(candidate.term)
            if picks.count == 2 { break }
        }
        return picks
    }

    /// Soru olacak kelimeler: bilinenler çıkarılır, "Öğreneceklerim" kelimelerinden en fazla 3'ü başa alınır,
    /// kalanı karışık sırada gelir. Bilinmeyen kelime `minimum`'dan azsa tüm havuz kullanılır.
    static func targets(from pool: [Word], known: Set<String>, focus: Set<String>, minimum: Int) -> [Word] {
        let unknown = pool.filter { !known.contains($0.id) }
        let source = unknown.count >= minimum ? unknown : pool
        let front = source.filter { focus.contains($0.id) }.shuffled().prefix(3)
        let frontIds = Set(front.map(\.id))
        return Array(front) + source.filter { !frontIds.contains($0.id) }.shuffled()
    }

    /// Doğru cevabın yeri (yakın / orta / uzak kule) oyun boyunca eşit dağılır;
    /// aynı yer üst üste ikiden fazla gelmez.
    static func balancedSlots(count: Int, choices: Int) -> [Int] {
        let base = (0..<count).map { $0 % choices }
        for _ in 0..<50 {
            let candidate = base.shuffled()
            let hasTriple = candidate.indices.dropFirst(2).contains { candidate[$0] == candidate[$0 - 1] && candidate[$0] == candidate[$0 - 2] }
            if !hasTriple { return candidate }
        }
        return base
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
        return .multipleChoice(.init(prompt: word.term, answer: word.meaning, options: ([word.meaning] + others).shuffled(), speakable: true, wordId: word.id))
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
        return .multipleChoice(.init(prompt: word.meaning, answer: word.term, options: ([word.term] + others).shuffled(), speakable: false, wordId: word.id))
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
        .match(.init(pairs: words.map { ($0.term, $0.meaning) }, meaningOrder: Array(0..<words.count).shuffled(), wordIds: words.map(\.id)))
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
