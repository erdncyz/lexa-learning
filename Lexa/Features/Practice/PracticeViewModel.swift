import Foundation
import Observation

@MainActor
@Observable
final class PracticeViewModel {
    enum Pane: Hashable { case daily, drills }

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
    private(set) var notifiedDailyWordId: String?
    private(set) var dailyWordNotice: String?

    private let app: AppState

    private struct PoolKey: Equatable {
        let wordsVersion: Int
        let lang: LearningLanguage
        let level: Level
        let exam: Exam?
    }

    @ObservationIgnored private var cachedPoolKey: PoolKey?
    @ObservationIgnored private var cachedDrillPool: [Word] = []

    init(app: AppState) {
        self.app = app
        #if DEBUG
        if UserDefaults.standard.string(forKey: "lexaDemo") == "drills" { pane = .drills }
        if UserDefaults.standard.string(forKey: "lexaDemo") == "practice",
           UserDefaults.standard.bool(forKey: "lexaResult") {
            let question = QuizQuestion.multipleChoice(.init(prompt: "cozy", answer: "rahat", options: ["rahat"], speakable: false))
            let demo = QuizSessionViewModel(kind: .daily, questions: Array(repeating: question, count: 5)) { _, _ in }
            for _ in 0..<demo.total {
                demo.pick(0)
                demo.advance()
            }
            activeSession = demo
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
        let questions = QuizBuilder.daily(pool: pool)
        guard !questions.isEmpty else { return }
        let key = todayKey
        let lang = app.data.effectiveLang
        activeSession = QuizSessionViewModel(kind: .daily, questions: questions) { [weak app] correct, _ in
            app?.update { $0.recordDailyPractice(score: correct, lang: lang, day: key) }
        }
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
        let questions = QuizBuilder.drill(pool: drillPool, step: step, wordsPerStep: Self.wordsPerStep)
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
