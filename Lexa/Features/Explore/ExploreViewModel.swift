import Foundation
import Observation

enum ExploreRoute: Hashable {
    case collection(CollectionKind)
    /// Listedeki (Kelimelerim / Öğreneceklerim / Bildiklerim) bir kelimenin ayrıntıları.
    case word(String)
    case newDeck
    case deck(String)
    case deckCard(String)
    case deckStudy(String)
}

enum LevelFilter: Hashable, Identifiable {
    case all
    case level(Level)
    case custom

    var id: String {
        switch self {
        case .all: "all"
        case .level(let level): level.rawValue
        case .custom: "custom"
        }
    }

    var title: String {
        switch self {
        case .all: L10n.text("Tümü")
        case .level(let level): level.rawValue
        case .custom: L10n.text("Özel")
        }
    }

    var level: Level? {
        if case .level(let level) = self { return level }
        return nil
    }

    func matches(_ word: Word) -> Bool {
        switch self {
        case .all: true
        case .level(let level): word.level == level
        case .custom: word.level == nil
        }
    }
}

enum CollectionKind: Hashable {
    case saved, toLearn, known

    var title: String {
        switch self {
        case .saved: L10n.text("Kelimelerim")
        case .toLearn: L10n.text("Öğreneceklerim")
        case .known: L10n.text("Bildiklerim")
        }
    }

    var subtitle: String {
        switch self {
        case .saved: L10n.text("Kaydettiğin kelimeler")
        case .toLearn: L10n.text("Öğrenmek istediğin kelimeler")
        case .known: L10n.text("“Biliyorum” dediğin kelimeler")
        }
    }

    var emptyMessage: String {
        switch self {
        case .saved: L10n.text("Aramada veya Bugün kartında kaydettiğin kelimeler burada birikir.")
        case .toLearn: L10n.text("Bugün ekranında “Öğreneceğim” dediğin kelimeler burada birikir.")
        case .known: L10n.text("Bugün veya Pratik’te “Biliyorum” dediğin kelimeler burada görünür.")
        }
    }

    func removalLabel(for word: Word) -> String {
        switch self {
        case .saved: L10n.text("%@ kelimesini Kelimelerim’den çıkar", word.term)
        case .toLearn: L10n.text("%@ kelimesini Öğreneceklerim’den çıkar", word.term)
        case .known: L10n.text("%@ kelimesini Bildiklerim’den çıkar", word.term)
        }
    }
}

@MainActor
@Observable
final class ExploreViewModel {
    enum RemoteState: Equatable {
        case idle
        case loading
        case found(Word)
        case failed(String)
    }

    var path: [ExploreRoute] = []
    var query = "" {
        didSet { scheduleSearch() }
    }
    private(set) var localResults: [Word] = []
    private(set) var remote: RemoteState = .idle

    let app: AppState
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(app: AppState) {
        self.app = app
        #if DEBUG
        path = ExploreRoute.debugLaunchPath
        #endif
    }

    var isSearching: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var lang: LearningLanguage { app.data.effectiveLang }
    var wordsVersion: Int { app.wordsVersion }

    // MARK: Arama

    /// Öğrenme dili veya kelime deposu değiştiğinde açık aramayı tazeler, eski dilin isteklerini iptal eder.
    func refreshSearch() {
        searchTask?.cancel()
        searchTask = nil
        if isSearching {
            scheduleSearch()
        } else {
            localResults = []
            remote = .idle
        }
    }

    /// Yerel sonuçlar anında; tam eşleşme yoksa 400 ms sonra çevrim içi sözlüğe sorulur.
    private func scheduleSearch() {
        searchTask?.cancel()
        let searchLang = lang
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        localResults = app.words.search(term, lang: searchLang, custom: app.data.customWords)
        guard term.count >= 2 else {
            remote = .idle
            return
        }
        let loweredQuery = term.lowercased(with: searchLang.locale)
        let exact = localResults.contains { $0.term.lowercased(with: searchLang.locale) == loweredQuery }
        guard !exact else {
            remote = .idle
            return
        }
        remote = .loading
        let preferred = app.data.effectiveExplainLang
        let explanation: ExplanationLanguage = preferred.isAvailable(for: searchLang) ? preferred : .tr
        searchTask = Task { [weak self, dictionary = app.dictionary, words = app.baseWords] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self,
                  self.lang == searchLang,
                  self.query.trimmingCharacters(in: .whitespacesAndNewlines) == term else { return }
            do {
                let word = try await dictionary.lookup(term, lang: searchLang, explanation: explanation, words: words)
                guard !Task.isCancelled,
                      self.lang == searchLang,
                      self.query.trimmingCharacters(in: .whitespacesAndNewlines) == term else { return }
                self.remote = .found(word)
            } catch {
                guard !Task.isCancelled,
                      self.lang == searchLang,
                      self.query.trimmingCharacters(in: .whitespacesAndNewlines) == term else { return }
                self.remote = .failed(error.localizedDescription)
            }
        }
    }

    func clearSearch() {
        query = ""
    }

    // MARK: Kaydetme

    func isSaved(_ word: Word) -> Bool { app.data.saved.contains(word.id) }

    private static let maxCustomWords = 2000

    func toggleSave(_ word: Word) {
        let wasSaved = isSaved(word)
        if !wasSaved,
           app.words.word(id: word.id) == nil,
           !app.data.customWords.contains(where: { $0.id == word.id }),
           app.data.customWords.count >= Self.maxCustomWords {
            app.showToast(ToastMessage(
                title: L10n.text("Özel kelime sınırına ulaştın"),
                detail: L10n.text("Yeni kart eklemek için kullanmadığın özel kartları temizleyebilirsin."),
                symbol: "exclamationmark.circle",
                duration: 3
            ))
            return
        }
        app.update { data in
            if wasSaved {
                data.saved.removeAll { $0 == word.id }
            } else {
                // Çevrim içi sözlükten gelen kelimeyi kalıcı hale getir.
                if app.words.word(id: word.id) == nil, !data.customWords.contains(where: { $0.id == word.id }) {
                    data.customWords.append(word)
                }
                data.saved.append(word.id)
            }
        }
    }

    func speak(_ word: Word) {
        app.speech.speak(word.term, lang: word.lang)
    }

    // MARK: Koleksiyonlar

    func words(in kind: CollectionKind) -> [Word] {
        let ids: [String]
        switch kind {
        case .saved: ids = app.data.saved
        case .toLearn: ids = app.data.learning
        case .known: ids = app.data.known.reversed()
        }
        let activeLang = lang
        var seen = Set<String>()
        return ids.compactMap { id in
            guard seen.insert(id).inserted,
                  let word = app.word(id: id),
                  word.lang == activeLang else { return nil }
            return word
        }
    }

    func levelFilters(for words: [Word]) -> [(filter: LevelFilter, count: Int)] {
        var counts: [Level: Int] = [:]
        var customCount = 0
        for word in words {
            if let level = word.level {
                counts[level, default: 0] += 1
            } else {
                customCount += 1
            }
        }
        var items: [(LevelFilter, Int)] = [(.all, words.count)]
        // Dilin seviyeleri (katalog sırasıyla) + listede olup dilin listesinde olmayan seviyeler.
        let offered = app.levelOptions(for: lang)
        let extra = counts.keys.filter { !offered.contains($0) }.sorted()
        for level in offered + extra {
            items.append((.level(level), counts[level, default: 0]))
        }
        if customCount > 0 {
            items.append((.custom, customCount))
        }
        return items
    }

    func remove(_ word: Word, from kind: CollectionKind) {
        app.update { data in
            switch kind {
            case .saved: data.saved.removeAll { $0 == word.id }
            case .toLearn: data.learning.removeAll { $0 == word.id }
            case .known: data.known.removeAll { $0 == word.id }
            }
        }
    }

    // MARK: Kelime ayrıntısı

    func word(id: String) -> Word? { app.word(id: id) }

    func decision(for word: Word) -> TodayViewModel.Decision? {
        if app.data.known.contains(word.id) { return .known }
        if app.data.learning.contains(word.id) { return .learn }
        return nil
    }

    func setDecision(_ decision: TodayViewModel.Decision, for word: Word) {
        app.setDecision(decision, for: word)
    }

    // MARK: Desteler

    var decks: [Deck] { app.data.decks }

    func deck(_ id: String) -> Deck? { app.data.decks.first { $0.id == id } }

    func cards(of deck: Deck) -> [Word] { deck.wordIds.compactMap(app.word(id:)) }

    func createDeck(named name: String) -> String? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        guard !clean.isEmpty else { return nil }
        let deck = Deck(name: String(clean.prefix(40)))
        app.update { $0.decks.append(deck) }
        app.showToast(ToastMessage(title: L10n.text("“%@” destesi oluşturuldu", deck.name), symbol: "square.stack"))
        return deck.id
    }

    func addCard(to deckId: String, draft: CardDraft) {
        guard app.data.customWords.count < Self.maxCustomWords else {
            app.showToast(ToastMessage(
                title: L10n.text("Özel kelime sınırına ulaştın"),
                detail: L10n.text("Yeni kart eklemek için kullanmadığın özel kartları temizleyebilirsin."),
                symbol: "exclamationmark.circle",
                duration: 3
            ))
            return
        }
        let word = Word(
            id: "custom:\(UUID().uuidString)",
            lang: lang,
            term: draft.word.trimmingCharacters(in: .whitespaces),
            pos: draft.pos.isEmpty ? nil : draft.pos.lowercased(with: Locale(identifier: "tr")),
            meaning: draft.meaning.trimmingCharacters(in: .whitespaces),
            example: draft.example.isEmpty ? nil : draft.example,
            exampleTr: draft.exampleTr.isEmpty ? nil : draft.exampleTr,
            isCustom: true
        )
        app.update { data in
            data.customWords.append(word)
            if let i = data.decks.firstIndex(where: { $0.id == deckId }) {
                data.decks[i].wordIds.append(word.id)
            }
        }
        app.showToast(ToastMessage(title: L10n.text("Kelime kartı kaydedildi"), detail: word.term, symbol: "checkmark"))
    }

    func deleteDeck(_ id: String) {
        app.update { data in
            let removedWordIds = Set(data.decks.first(where: { $0.id == id })?.wordIds ?? [])
            data.decks.removeAll { $0.id == id }
            guard !removedWordIds.isEmpty else { return }
            // Başka destede veya koleksiyonlarda kullanılmayan desteye özel kartları da temizle.
            var stillReferenced = Set(data.decks.flatMap(\.wordIds))
            stillReferenced.formUnion(data.saved)
            stillReferenced.formUnion(data.learning)
            stillReferenced.formUnion(data.known)
            data.customWords.removeAll { word in
                word.isCustom && removedWordIds.contains(word.id) && !stillReferenced.contains(word.id)
            }
        }
        refreshSearch()
    }
}

struct CardDraft {
    static let partsOfSpeech = ["İsim", "Fiil", "Sıfat", "Zarf", "Diğer"]

    var word = ""
    var meaning = ""
    var pos = ""
    var example = ""
    var exampleTr = ""

    var isReady: Bool {
        !word.trimmingCharacters(in: .whitespaces).isEmpty && !meaning.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
