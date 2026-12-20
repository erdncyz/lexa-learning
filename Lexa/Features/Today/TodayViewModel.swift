import Foundation
import Observation

@MainActor
@Observable
final class TodayViewModel {
    enum Decision { case known, learn }

    struct SyncSignature: Equatable {
        let lang: LearningLanguage
        let level: Level
        let exam: Exam?
        let refresh: RefreshOption
        let knownCount: Int
        let todayWordId: String?
        let wordsVersion: Int
    }

    private let app: AppState
    private(set) var word: Word?
    private(set) var nextRefreshDate: Date?

    init(app: AppState) {
        self.app = app
    }

    var dateText: String {
        let f = DateFormatter()
        f.locale = AppLanguage.current.locale
        f.setLocalizedDateFormatFromTemplate("d MMMM EEEE")
        return f.string(from: Date()).uppercased(with: AppLanguage.current.locale)
    }

    var level: Level { app.data.effectiveLevel }
    var exam: Exam? { app.data.effectiveExam }
    var nextAvailableLevel: Level? { app.nextAvailableLevel() }
    var levelProgress: LevelProgress? { app.levelProgress() }
    var chipText: String { "\(app.data.effectiveLang.name) · \(app.data.effectiveLevel.rawValue)" }
    var flag: String { app.data.effectiveLang.flag }
    /// Seçili dilin kelimeleri cihazda yok (başka cihazda seçilmiş yeni bir dil; indiriliyor).
    var needsWords: Bool { app.activeLanguageNeedsWords }
    var languageName: String { app.data.effectiveLang.name }
    var isDownloadingWords: Bool { app.preparingLanguage == app.data.effectiveLang || !app.wordsDownloadFailed }

    func retryWords() {
        let lang = app.data.effectiveLang
        Task { _ = await app.prepareLanguage(lang) }
    }

    var syncSignature: SyncSignature {
        SyncSignature(
            lang: app.data.effectiveLang,
            level: app.data.effectiveLevel,
            exam: app.data.effectiveExam,
            refresh: app.data.effectiveRefresh,
            knownCount: app.data.known.count,
            todayWordId: app.data.todayWordId,
            wordsVersion: app.wordsVersion
        )
    }

    var isSaved: Bool { word.map { app.data.saved.contains($0.id) } ?? false }

    var status: Decision? {
        guard let id = word?.id else { return nil }
        if app.data.known.contains(id) { return .known }
        if app.data.learning.contains(id) { return .learn }
        return nil
    }

    /// Görünüm açıldığında, profil/dil/hedef/kelime seti değiştiğinde ve kart süresi dolduğunda çağrılır.
    func refresh(now: Date = Date()) {
        word = app.syncTodayWord(now: now)
        nextRefreshDate = app.nextTodayRefreshDate(now: now)
    }

    func decide(_ decision: Decision) {
        guard let word else { return }
        app.setDecision(decision, for: word)
        if decision == .known { refresh() }
    }

    func toggleSave() {
        guard let word else { return }
        app.toggleSaved(word)
    }

    func speak() {
        guard let word else { return }
        app.speech.speak(word.term, lang: word.lang)
    }

    func advanceToNextLevel() {
        guard let next = nextAvailableLevel else { return }
        app.advanceLevel(to: next)
        refresh()
    }

    func switchToGeneralPool() {
        app.switchToGeneralPool()
        refresh()
    }

    func openWidgets() {
        app.selectedTab = .widgets
    }
}
