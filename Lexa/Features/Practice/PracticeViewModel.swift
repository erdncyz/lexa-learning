import Foundation
import Observation

@MainActor
@Observable
final class PracticeViewModel {
    enum Pane: Hashable { case daily, drills, game }

    struct WeekDay: Identifiable {
        let id: String
        let short: String
        let dayNumber: Int
        let isDone: Bool
        let isToday: Bool
    }

    /// Her alıştırma adımı bu kadar yeni kelime tanıtır.
    static let wordsPerStep = 5
    /// Kelime az olsa da yol en az bu kadar adım (fazlası tekrar adımıdır).
    static let minimumSteps = 10

    /// Yolun yatay konumları: ilk 10 adım tasarımdaki gibi, sonrası aynı zikzakla devam eder.
    private static let designedX: [CGFloat] = [0.16, 0.40, 0.64, 0.80, 0.64, 0.40, 0.16, 0.40, 0.64, 0.40]
    private static let zigzagX: [CGFloat] = [0.16, 0.40, 0.64, 0.80, 0.64, 0.40]

    static func journeyX(_ step: Int) -> CGFloat {
        step < designedX.count ? designedX[step] : zigzagX[(step - designedX.count) % zigzagX.count]
    }

    var pane: Pane = .daily
    var activeSession: QuizSessionViewModel?
    var activeGame: WordGameModel? {
        didSet { if activeGame == nil { refreshGameBests() } }
    }
    /// Oyun başına rekorlar (oyun ekranı kapanınca tazelenir).
    private(set) var gameBests: [GameKind: Int] = [:]
    private(set) var notifiedDailyWordId: String?
    private(set) var dailyWordNotice: String?

    private let app: AppState

    private struct PoolKey: Equatable {
        let wordsVersion: Int
        let lang: LearningLanguage
        let level: Level
        let exam: Exam?
    }

    private struct RelationKey: Equatable {
        let wordsVersion: Int
        let lang: LearningLanguage
        let explanation: ExplanationLanguage
    }

    @ObservationIgnored private var cachedRelationQuiz: (key: RelationKey, quiz: RelationQuiz)?
    /// Bu açılışta eş/zıt anlam turlarında sorulanlar; yeterince kelime kaldıkça yeni turda tekrar gelmez.
    @ObservationIgnored private var askedRelations: Set<String> = []

    @ObservationIgnored private var cachedPoolKey: PoolKey?
    @ObservationIgnored private var cachedDrillPool: [Word] = []

    init(app: AppState) {
        self.app = app
        #if DEBUG
        if UserDefaults.standard.string(forKey: "lexaDemo") == "drills" { pane = .drills }
        if UserDefaults.standard.string(forKey: "lexaDemo") == "game" {
            pane = .game
            if UserDefaults.standard.bool(forKey: "lexaPlay") {
                let kind = UserDefaults.standard.string(forKey: "lexaGame").flatMap(GameKind.init(rawValue:)) ?? .slingshot
                Task { @MainActor [weak self] in
                    // Test banner'ı açıkken oyun banner'ının yüklenmesine süre tanınır
                    // (`-lexaBannerWait 0`: beklemeden açar, reklam hazır olmadan açılışı dener).
                    GameBannerCache.shared.preload()
                    if LexaAds.bannerTest {
                        let defaults = UserDefaults.standard
                        let wait = defaults.object(forKey: "lexaBannerWait") != nil ? defaults.double(forKey: "lexaBannerWait") : 3
                        try? await Task.sleep(for: .seconds(wait))
                    }
                    self?.startGame(kind)
                }
            }
        }
        if UserDefaults.standard.string(forKey: "lexaDemo") == "practice",
           UserDefaults.standard.string(forKey: "lexaRelations") == nil,
           UserDefaults.standard.bool(forKey: "lexaResult") {
            // Gerçek kelimelerle tamamen doğru cevaplanmış günlük pratik (sonuçtaki "Biliyorum" önerisi görünsün).
            var questions = QuizBuilder.daily(pool: drillPool, known: Set(app.data.known), relations: relationQuiz)
            if questions.isEmpty {
                questions = Array(repeating: .multipleChoice(.init(prompt: "cozy", answer: "rahat", options: ["rahat"], speakable: false)), count: 5)
            }
            let demo = QuizSessionViewModel(kind: .daily, questions: questions) { _, _ in }
            for question in questions {
                switch question {
                case .multipleChoice(let q):
                    demo.pick(q.options.firstIndex(of: q.answer) ?? 0)
                case .match(let q):
                    for i in q.pairs.indices {
                        demo.selectWord(i)
                        if let position = q.meaningOrder.firstIndex(of: i) { demo.selectMeaning(at: position) }
                    }
                }
                demo.advance()
            }
            activeSession = demo
        }
        if let raw = UserDefaults.standard.string(forKey: "lexaRelations"), let relation = WordRelation(rawValue: raw) {
            // Ekran her hesaplandığında yeni bir model kurulur; turu yalnızca ekranda kalan model başlatsın.
            Task { @MainActor [weak self] in
                self?.startRelations(relation)
                // `-lexaPick right|wrong`: ilk soruyu cevaplar (cevaptan sonraki görünüm); `-lexaResult YES` ile turun tamamını.
                guard let session = self?.activeSession, let pick = UserDefaults.standard.string(forKey: "lexaPick") else { return }
                while !session.finished, case .multipleChoice(let q) = session.current {
                    session.pick(q.options.firstIndex { ($0 == q.answer) == (pick == "right") } ?? 0)
                    guard UserDefaults.standard.bool(forKey: "lexaResult") else { return }
                    session.advance()
                }
            }
        }
        #endif
    }

    // MARK: Günlük pratik

    var todayKey: String { DateKey.string(Date()) }
    var todayScore: Int? { app.data.dailyScore(for: app.data.effectiveLang, day: todayKey) }
    var isDoneToday: Bool { todayScore != nil }
    var dailyTotal: Int { 5 }

    var streak: Int {
        let limit = app.data.dailyPractice.count
        guard limit > 0 else { return 0 }
        let calendar = Calendar.current
        var cursor = Date()
        if !app.data.hasAnyDailyPractice(on: DateKey.string(cursor)) {
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
            if !app.data.hasAnyDailyPractice(on: DateKey.string(cursor)) { return 0 }
        }
        var count = 0
        while app.data.hasAnyDailyPractice(on: DateKey.string(cursor)), count < limit {
            count += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
        }
        return count
    }

    func week(for today: Date) -> [WeekDay] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let monday = calendar.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let labels = [L10n.text("Pzt"), L10n.text("Sal"), L10n.text("Çar"), L10n.text("Per"), L10n.text("Cum"), L10n.text("Cmt"), L10n.text("Paz")]
        return labels.enumerated().map { offset, label in
            let day = calendar.date(byAdding: .day, value: offset, to: monday)!
            let key = DateKey.string(day)
            return WeekDay(
                id: key, short: label, dayNumber: calendar.component(.day, from: day),
                isDone: app.data.hasAnyDailyPractice(on: key),
                isToday: calendar.isDate(day, inSameDayAs: today)
            )
        }
    }

    var successRateText: String {
        guard let score = todayScore else { return "—" }
        return L10n.percent(Int((Double(score) / Double(dailyTotal) * 100).rounded()))
    }

    func startDaily() {
        guard !isDoneToday else { return }
        let pool = drillPool
        let questions = QuizBuilder.daily(pool: pool, known: Set(app.data.known), focus: Set(app.data.learning), relations: relationQuiz)
        guard !questions.isEmpty else { return }
        let key = todayKey
        let lang = app.data.effectiveLang
        activeSession = QuizSessionViewModel(kind: .daily, questions: questions) { [weak app] correct, _ in
            app?.update { $0.recordDailyPractice(score: correct, lang: lang, day: key) }
        }
    }

    // MARK: Eş ve zıt anlam

    /// Yalnız dil, kelime sürümü veya açıklama dili değiştiğinde yeniden kurulur.
    private var relationQuiz: RelationQuiz {
        let key = RelationKey(wordsVersion: app.wordsVersion, lang: app.data.effectiveLang, explanation: app.words.explanation)
        if let cached = cachedRelationQuiz, cached.key == key { return cached.quiz }
        let quiz = RelationQuiz(lang: key.lang, source: app.baseWords, shown: app.words)
        cachedRelationQuiz = (key, quiz)
        return quiz
    }

    /// Öğrenilen dilde sunulan turlar.
    var relationRounds: [WordRelation] {
        WordRelation.allCases.filter { RelationQuiz.isOffered($0, lang: app.data.effectiveLang, in: app.words) }
    }

    func startRelations(_ relation: WordRelation) {
        let questions = relationQuiz.round(relation, pool: drillPool, known: Set(app.data.known), focus: Set(app.data.learning),
                                           exclude: askedRelations)
        guard !questions.isEmpty else { return }
        for case .multipleChoice(let question) in questions {
            if let id = question.wordId { askedRelations.insert(id) }
        }
        activeSession = QuizSessionViewModel(kind: .relations(relation), questions: questions) { _, _ in }
    }

    // MARK: Sonuçta "Biliyorum" önerisi

    /// Oturumda doğru bilinen ve henüz "Biliyorum" denmemiş kelimeler.
    func knownCandidates(in session: QuizSessionViewModel) -> [Word] {
        let known = Set(app.data.known)
        return session.masteredWordIds
            .filter { !known.contains($0) }
            .compactMap { app.word(id: $0) }
    }

    func markKnown(_ words: [Word], in session: QuizSessionViewModel) {
        let count = app.markKnown(words)
        session.knownOffer = count > 0 ? .added(count) : .skipped
    }

    // MARK: Günün kelimesi (bildirimle gelen; widget kelimesinden ayrı)

    func openNotifiedDailyWord(id: String?) {
        guard let id, !id.isEmpty else {
            notifiedDailyWordId = nil
            dailyWordNotice = nil
            return
        }
        if app.word(id: id) != nil {
            notifiedDailyWordId = id
            dailyWordNotice = nil
        } else {
            notifiedDailyWordId = nil
            dailyWordNotice = L10n.text("Bildirimdeki kelime artık listede yok, bugünün kelimesi gösteriliyor.")
        }
    }

    var dailyWord: Word? {
        if let id = notifiedDailyWordId, let word = app.word(id: id) {
            return word
        }
        return app.dailyWord(on: Date())
    }

    var isDailySaved: Bool { dailyWord.map { app.data.saved.contains($0.id) } ?? false }
    var dailyStatus: TodayViewModel.Decision? {
        guard let id = dailyWord?.id else { return nil }
        if app.data.known.contains(id) { return .known }
        if app.data.learning.contains(id) { return .learn }
        return nil
    }

    func decideDaily(_ decision: TodayViewModel.Decision) {
        guard let word = dailyWord else { return }
        app.setDecision(decision, for: word)
        if decision == .known, notifiedDailyWordId == word.id {
            notifiedDailyWordId = nil
            dailyWordNotice = nil
        }
    }

    func toggleDailySave() {
        guard let word = dailyWord else { return }
        app.toggleSaved(word)
    }

    func speakDaily() {
        guard let word = dailyWord else { return }
        app.speech.speak(word.term, lang: word.lang)
    }

    // MARK: Alıştırmalar

    /// Havuz yalnız dil, seviye, sınav veya kelime sürümü değiştiğinde bir kez hesaplanır.
    private var drillPool: [Word] {
        let key = PoolKey(
            wordsVersion: app.wordsVersion,
            lang: app.data.effectiveLang,
            level: app.data.effectiveLevel,
            exam: app.data.effectiveExam
        )
        if cachedPoolKey == key { return cachedDrillPool }
        let pool = app.words.levelPool(lang: key.lang, level: key.level, exam: key.exam)
        cachedPoolKey = key
        cachedDrillPool = pool
        return pool
    }

    var journeyDone: Int { min(app.data.currentJourneyDone, journeyCount) }

    /// Adım sayısı kelime miktarına göre: her adımda 5 yeni kelime, en az 10 adım.
    var journeyCount: Int {
        let wordSteps = (drillPool.count + Self.wordsPerStep - 1) / Self.wordsPerStep
        return max(Self.minimumSteps, wordSteps)
    }

    /// Yol, bu kadar adımlık bölümlere ayrılır; ekranda yalnızca açılmış bölümler ve bir sonraki bölüm görünür.
    static let stepsPerUnit = 10

    /// Toplam bölüm sayısı (seçili seviyenin kelime havuzuna göre değişir).
    var unitCount: Int { (journeyCount + Self.stepsPerUnit - 1) / Self.stepsPerUnit }
    /// Kullanıcının şu an bulunduğu bölüm (0 tabanlı).
    var currentUnit: Int { min(journeyDone / Self.stepsPerUnit, max(0, unitCount - 1)) }
    /// Bir bölümdeki adım aralığı.
    func unitSteps(_ unit: Int) -> Range<Int> {
        let start = unit * Self.stepsPerUnit
        return start..<min(start + Self.stepsPerUnit, journeyCount)
    }
    /// Yolda tanıtılan kelime sayısı.
    var learnedWordCount: Int { min(journeyDone * Self.wordsPerStep, drillPool.count) }
    /// Yolun ait olduğu seviye/sınav etiketi (ör. "B1" veya "IELTS").
    var journeyTag: String { app.data.effectiveExam?.tag ?? app.data.effectiveLevel.rawValue }
    var journeyTagName: String { app.data.effectiveExam?.name ?? app.data.effectiveLevel.name }
    var journeyTagColor: String { app.data.effectiveLevel.rawValue }

    enum StepStatus { case done, active, locked }

    func status(of step: Int) -> StepStatus {
        Self.status(of: step, done: journeyDone)
    }

    static func status(of step: Int, done: Int) -> StepStatus {
        step < done ? .done : step == done ? .active : .locked
    }

    func startDrill(step: Int) {
        let count = journeyCount
        guard step <= journeyDone, step < count else { return }
        let key = app.data.currentJourneyKey
        let questions = QuizBuilder.drill(pool: drillPool, step: step, wordsPerStep: Self.wordsPerStep, relations: relationQuiz)
        guard !questions.isEmpty else { return }
        var sessionRef: QuizSessionViewModel?
        let session = QuizSessionViewModel(kind: .drill(step: step), questions: questions) { [weak app] correct, _ in
            guard correct >= QuizSessionViewModel.drillPassMark else {
                sessionRef?.drillOutcome = .failed
                return
            }
            guard let app else { return }
            let doneBefore = app.data.journeyDone(for: key)
            if step == doneBefore, doneBefore < count {
                let doneAfter = doneBefore + 1
                app.update { data in
                    data.setJourneyDone(doneAfter, for: key)
                }
                sessionRef?.drillOutcome = doneAfter >= count ? .completedJourney : .unlockedNext
            } else {
                sessionRef?.drillOutcome = .replayed
            }
        }
        sessionRef = session
        activeSession = session
    }

    // MARK: Sapan oyunu

    func gameBest(_ kind: GameKind) -> Int { gameBests[kind] ?? WordGameModel.storedBest(kind) }

    private func refreshGameBests() {
        gameBests = Dictionary(uniqueKeysWithValues: GameKind.allCases.map { ($0, WordGameModel.storedBest($0)) })
    }
    var canPlayGame: Bool { drillPool.count >= 6 }

    /// Öğrenilen dilde sunulan oyunlar (katalogda gizlenenler hariç).
    var games: [GameKind] {
        _ = app.catalogRevision
        return app.data.effectiveLang.games
    }

    /// Son oyunlarda sorulan kelimeler; yeni oyunda (havuz yettiği sürece) tekrar gelmez.
    /// Uygulama kapanıp açılınca da hatırlanır (aynı kelimeler tekrar başa gelmesin).
    @ObservationIgnored private var recentGameWords: [String] = UserDefaults.standard.stringArray(forKey: PracticeViewModel.recentGameWordsKey) ?? [] {
        didSet { UserDefaults.standard.set(recentGameWords, forKey: Self.recentGameWordsKey) }
    }
    private static let recentGameWordsKey = "lexa.game.recentWords"

    /// Liderlik tablosunda görünen kimlik (misafirde anonim tablo oturumu).
    var leaderboardIdentity: Leaderboard.Identity? { Leaderboard.shared.identity(for: app) }

    var displayName: String { Leaderboard.displayName(app) ?? "" }

    /// Adı olmayan kullanıcıya oyuna girmeden önce ad sorulur (liderlik tablosu için).
    var namePromptGame: GameKind?

    func requestGame(_ kind: GameKind) {
        if Leaderboard.displayName(app) == nil {
            namePromptGame = kind
        } else {
            startGame(kind)
        }
    }

    /// Ad kaydedilir, tabloya katılınır ve bekleyen oyun açılır.
    func saveName(_ name: String, then kind: GameKind?) {
        app.update { $0.displayName = name }
        Task { await Leaderboard.shared.nameSaved(app, join: true) }
        if let kind {
            // Ad sayfası kapanırken oyun ekranı açılsın.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                self.startGame(kind)
            }
        }
    }

    func prepareLeaderboard() async {
        if app.isGuest { await Leaderboard.shared.prepareGuest() }
    }

    func startGame(_ kind: GameKind = .slingshot) {
        let pool = drillPool
        let learned = journeyDone * Self.wordsPerStep
        let make = { [weak self] () -> [WordGameModel.Question] in
            let recent = Set(self?.recentGameWords ?? [])
            // Her turda güncel listeler okunur: oyun içinde "Biliyorum" denen kelime bir sonraki turda gelmez.
            let known = Set(self?.app.data.known ?? [])
            let focus = Set(self?.app.data.learning ?? [])
            let questions = kind.hasOwnQuestions
                ? QuizBuilder.puzzle(kind, pool: pool, learnedCount: learned, count: kind.questionCount, exclude: recent, known: known, focus: focus)
                : QuizBuilder.game(pool: pool, learnedCount: learned, count: WordGameModel.questionCount, exclude: recent, known: known, focus: focus)
            if let self {
                // Hızlı turun 60 kartı listeyi doldurmasın: her oyundan en çok 8 kelime hatırlanır.
                // Tablo oyunlarında tablodaki kelimelerin hepsi sorulmuş sayılır.
                let asked = kind.isBoard
                    ? questions.flatMap { $0.words.map(\.id) }
                    : questions.prefix(WordGameModel.questionCount).map(\.wordId)
                self.recentGameWords = Array((self.recentGameWords + asked).suffix(WordGameModel.questionCount * 4))
            }
            return questions
        }
        let game = WordGameModel(
            kind: kind,
            makeQuestions: make,
            speak: { [weak self] text in self?.speak(text) },
            isSaved: { [weak app] id in app?.data.saved.contains(id) ?? false },
            toggleSave: { [weak app] id in
                guard let app, let word = app.word(id: id) else { return }
                app.toggleSaved(word)
            }
        )
        guard game.total > 0 else { return }
        game.leaderboardIdentity = leaderboardIdentity
        game.onFinish = { [weak self] points in
            Leaderboard.shared.submit(points, identity: self?.leaderboardIdentity)
        }
        activeGame = game
    }

    func canContinue(after step: Int) -> Bool {
        step + 1 < journeyCount && journeyDone >= step + 1
    }

    func speak(_ text: String) {
        app.speech.speak(text, lang: app.data.effectiveLang)
    }
}

enum DateKey {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func string(_ date: Date) -> String { formatter.string(from: date) }
}
