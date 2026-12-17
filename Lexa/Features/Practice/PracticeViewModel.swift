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

    private let app: AppState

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
    var todayScore: Int? { app.data.dailyPractice[todayKey] }
    var isDoneToday: Bool { todayScore != nil }
    var dailyTotal: Int { 5 }

    var streak: Int {
        let days = app.data.dailyPractice
        let calendar = Calendar.current
        var cursor = Date()
        if days[DateKey.string(cursor)] == nil {
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
            if days[DateKey.string(cursor)] == nil { return 0 }
        }
        var count = 0
        while days[DateKey.string(cursor)] != nil, count < 400 {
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
                isDone: app.data.dailyPractice[key] != nil,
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
        // Alıştırmalarla aynı kural: seçilen seviye, az ise en yakın seviyeler.
        let pool = app.words.levelPool(lang: app.data.effectiveLang, level: app.data.effectiveLevel, exam: app.data.effectiveExam)
        let questions = QuizBuilder.daily(pool: pool)
        guard !questions.isEmpty else { return }
        let key = todayKey
        activeSession = QuizSessionViewModel(kind: .daily, questions: questions) { [weak app] correct, _ in
            app?.update { $0.dailyPractice[key] = correct }
        }
    }

    // MARK: Günün kelimesi (bildirimle gelen; widget kelimesinden ayrı)

    var dailyWord: Word? { app.dailyWord(on: Date()) }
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

    var journeyDone: Int { min(app.data.journeyDone, journeyCount) }

    /// Alıştırma kelimeleri (seçilen seviye; az ise en yakın seviyeler).
    private var drillPool: [Word] {
        app.words.levelPool(lang: app.data.effectiveLang, level: app.data.effectiveLevel, exam: app.data.effectiveExam)
    }

    /// Adım sayısı kelime miktarına göre: her adımda 5 yeni kelime, en az 10 adım.
    var journeyCount: Int {
        let wordSteps = (drillPool.count + Self.wordsPerStep - 1) / Self.wordsPerStep
        return max(Self.minimumSteps, wordSteps)
    }

    enum StepStatus { case done, active, locked }

    func status(of step: Int) -> StepStatus {
        step < journeyDone ? .done : step == journeyDone ? .active : .locked
    }

    func startDrill(step: Int) {
        let count = journeyCount
        guard step <= journeyDone, step < count else { return }
        let questions = QuizBuilder.drill(pool: drillPool, step: step, wordsPerStep: Self.wordsPerStep)
        guard !questions.isEmpty else { return }
        activeSession = QuizSessionViewModel(kind: .drill(step: step), questions: questions) { [weak app] correct, _ in
            guard correct >= QuizSessionViewModel.drillPassMark else { return }
            app?.update { data in
                if step == data.journeyDone, data.journeyDone < count {
                    data.journeyDone += 1
                }
            }
        }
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
