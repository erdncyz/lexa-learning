import Foundation
import Observation
import UIKit

/// Kelime oyunlarının ortak kuralları: 8 soru, 3 can, her soruda 3 atış.
/// Doğru cevabın üstündeki karakteri vurmak puan kazandırır; yanlışı vurmak ya da
/// hiçbir hedefe değmeyen her atış bir can götürür.
@MainActor
@Observable
final class WordGameModel {
    struct Question: Equatable {
        /// Sorulan kelime (kaydetmek için).
        let wordId: String
        let prompt: String
        let options: [String]
        let answerIndex: Int
        /// Soru yabancı kelimeyse true (seslendirilebilir, seçenekler Türkçe anlam).
        let isForward: Bool
    }

    enum Phase: Equatable { case aiming, resolving, finished }

    enum Feedback: Equatable {
        case correct(points: Int)
        case wrong(answer: String)
        case outOfShots(answer: String)
        /// Mermi hiçbir hedefe değmedi; can gitti, aynı soruda yeni atış var.
        case missed
        /// Doğru cevap kaçtı (balon uçtu, meyve yere düştü).
        case escaped(answer: String)
    }

    static let questionCount = 8
    static let maxLives = 3
    static let shotsPerQuestion = 3
    static func storedBest(_ kind: GameKind) -> Int { UserDefaults.standard.integer(forKey: kind.bestKey) }

    let kind: GameKind

    private(set) var questions: [Question]
    private(set) var index = 0
    private(set) var lives = maxLives
    private(set) var score = 0
    private(set) var correctCount = 0
    private(set) var shotsLeft = shotsPerQuestion
    private(set) var phase: Phase = .aiming
    private(set) var feedback: Feedback?
    private(set) var combo = 0
    private(set) var best: Int
    private(set) var isNewBest = false
    private(set) var hasFiredOnce = false
    /// Bu oyunda reklamla can kazanıldı mı? (Oyun başına bir kez.)
    private(set) var hasRevived = false
    /// Her soru yüklemesinde artar; sahne buna bakarak hedefleri yeniden kurar.
    private(set) var round = 0

    @ObservationIgnored private let makeQuestions: () -> [Question]
    @ObservationIgnored private let speaker: (String) -> Void
    @ObservationIgnored private let savedCheck: (String) -> Bool
    @ObservationIgnored private let saveToggle: (String) -> Void
    /// Oyun bitince kazanılan (henüz bildirilmemiş) puanla çağrılır: liderlik tablosu.
    @ObservationIgnored var onFinish: (Int) -> Void = { _ in }
    /// Sonuç ekranından liderlik tablosunu açmak için (misafirde nil).
    @ObservationIgnored var leaderboardIdentity: Leaderboard.Identity?
    /// Reklamla devam edilen oyunda puan ikinci kez sayılmasın.
    @ObservationIgnored private var reportedScore = 0
    @ObservationIgnored private var advanceTask: Task<Void, Never>?
    @ObservationIgnored private var missFeedbackTask: Task<Void, Never>?

    init(kind: GameKind = .slingshot,
         makeQuestions: @escaping () -> [Question],
         speak: @escaping (String) -> Void,
         isSaved: @escaping (String) -> Bool = { _ in false },
         toggleSave: @escaping (String) -> Void = { _ in }) {
        self.kind = kind
        self.best = Self.storedBest(kind)
        self.makeQuestions = makeQuestions
        self.speaker = speak
        self.savedCheck = isSaved
        self.saveToggle = toggleSave
        self.questions = makeQuestions()
    }

    var current: Question? { questions.indices.contains(index) ? questions[index] : nil }
    var total: Int { questions.count }
    var progress: Double { total == 0 ? 0 : Double(index) / Double(total) }
    /// Oyunda sorulan soru sayısı (canlar erken bitse de doğru sayılır).
    var answeredCount: Int { phase == .finished ? min(index + 1, total) : index }

    /// Sorudaki kelime Kelimelerim'de mi? (Kullanıcı verisi gözlemlendiği için anında güncellenir.)
    var isCurrentSaved: Bool { current.map { savedCheck($0.wordId) } ?? false }

    func toggleSaveCurrent() {
        guard let q = current else { return }
        saveToggle(q.wordId)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func speakPrompt() {
        guard let q = current, q.isForward else { return }
        speaker(q.prompt)
    }

    // MARK: Sahneden gelen olaylar

    func shotFired() {
        guard phase == .aiming, shotsLeft > 0 else { return }
        shotsLeft -= 1
        hasFiredOnce = true
    }

    /// Atışsız oyunlarda (meyve) oyuncu ilk hareketini yaptı: ipucu gizlenir.
    func markStarted() {
        if !hasFiredOnce { hasFiredOnce = true }
    }

    /// Mermi bir hedefe (karaktere ya da altındaki kulesine) çarptı.
    func hit(target: Int) {
        guard phase == .aiming, let q = current else { return }
        phase = .resolving
        if target == q.answerIndex {
            combo += 1
            let points = 100 + shotsLeft * 50 + max(0, combo - 1) * 25
            score += points
            correctCount += 1
            feedback = .correct(points: points)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            combo = 0
            lives -= 1
            feedback = .wrong(answer: q.options[q.answerIndex])
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        scheduleAdvance(after: target == q.answerIndex ? 1.7 : 2.4)
    }

    /// Mermi hiçbir hedefe değmeden durdu ya da ekrandan çıktı: bir can gider.
    /// Can ve atış kaldıysa `true` döner (sahne aynı soru için yeni mermiyi yükler).
    @discardableResult
    func missed() -> Bool {
        guard phase == .aiming, let q = current else { return false }
        combo = 0
        lives -= 1
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        missFeedbackTask?.cancel()
        if lives > 0, shotsLeft > 0 {
            feedback = .missed
            missFeedbackTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1.3))
                guard !Task.isCancelled, let self, self.feedback == .missed else { return }
                self.feedback = nil
            }
            return true
        }
        phase = .resolving
        feedback = .outOfShots(answer: q.options[q.answerIndex])
        scheduleAdvance(after: 2.4)
        return false
    }

    /// Doğru cevap oyuncu yetişemeden kaçtı: bir can gider, sıradaki soruya geçilir.
    func timedOut() {
        guard phase == .aiming, let q = current else { return }
        missFeedbackTask?.cancel()
        phase = .resolving
        combo = 0
        lives -= 1
        feedback = .escaped(answer: q.options[q.answerIndex])
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        scheduleAdvance(after: 2.4)
    }

    // MARK: Akış

    private func scheduleAdvance(after seconds: Double) {
        advanceTask?.cancel()
        advanceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.advance()
        }
    }

    private func advance() {
        missFeedbackTask?.cancel()
        feedback = nil
        if lives <= 0 || index >= total - 1 {
            finish()
            return
        }
        index += 1
        shotsLeft = Self.shotsPerQuestion
        phase = .aiming
        round += 1
    }

    private func finish() {
        phase = .finished
        if score > reportedScore {
            onFinish(score - reportedScore)
            reportedScore = score
        }
        if score > best {
            best = score
            isNewBest = true
            UserDefaults.standard.set(score, forKey: kind.bestKey)
        }
    }

    /// Canlar bittiğinde, soru kaldıysa ve bu oyunda daha önce kullanılmadıysa reklamla devam edilebilir.
    var canRevive: Bool {
        phase == .finished && lives <= 0 && !hasRevived && index < total - 1
    }

    /// Ödüllü reklam izlendi: 1 canla sıradaki sorudan devam edilir.
    func revive() {
        guard canRevive else { return }
        hasRevived = true
        lives = 1
        index += 1
        shotsLeft = Self.shotsPerQuestion
        combo = 0
        feedback = nil
        phase = .aiming
        round += 1
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func restart() {
        advanceTask?.cancel()
        missFeedbackTask?.cancel()
        hasRevived = false
        reportedScore = 0
        questions = makeQuestions()
        index = 0
        lives = Self.maxLives
        score = 0
        correctCount = 0
        shotsLeft = Self.shotsPerQuestion
        combo = 0
        feedback = nil
        isNewBest = false
        phase = .aiming
        round += 1
    }

    func cancel() {
        advanceTask?.cancel()
        missFeedbackTask?.cancel()
    }
}

extension WordGameModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
