import Foundation
import Observation
import UIKit

/// Kelime oyunlarının ortak kuralları: 8 soru, 3 can, her soruda 3 atış.
/// Doğru cevabın üstündeki karakteri vurmak puan kazandırır; yanlışı vurmak ya da
/// hiçbir hedefe değmeyen her atış bir can götürür. Tablo oyunlarında (`GameKind.isBoard`)
/// 3 tablo vardır; bulunan her kelime ayrıca puan getirir.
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
        /// Bulmaca oyunlarında ipucu, harf ve ses için sorulan kelimenin tamamı.
        var word: Word? = nil
        /// Tablo oyunlarında bu soruda sorulan kelimelerin tamamı.
        var words: [Word] = []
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
        /// Bulmaca oyunlarında yanlış cevap ya da tükenen tahmin hakkı.
        case notSolved(answer: String)
        /// Tablo oyunlarında süre ya da deneme hakkı bitti; kalan kelimeler tabloda gösterilir.
        case boardLost
    }

    static let questionCount = 8
    static let maxLives = 3
    static let shotsPerQuestion = 3
    /// Harf Tahmini'nde oyun başına ücretsiz ipucu; bitince ödüllü reklamla yenisi alınır.
    static let freeHints = 2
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
    /// Kalan ipucu hakkı (Harf Tahmini).
    private(set) var hintsLeft = freeHints
    /// Hızlı turda sürenin bittiği an; ilk kart cevaplanınca başlar.
    private(set) var deadline: Date?
    /// Cevaplanan kart sayısı (süreli oyunda "Doğru x/y" için).
    private(set) var attempts = 0
    /// Süreli oyunda son cevabın kısa göstergesi (rozet yerine kart üzerinde yanıp söner).
    private(set) var lastAnswerCorrect: Bool?

    static let timedSeconds: TimeInterval = 60
    static let timedBonus: TimeInterval = 2
    static let timedPenalty: TimeInterval = 3

    var timeLeft: TimeInterval {
        guard let deadline else { return Self.timedSeconds }
        return max(0, deadline.timeIntervalSinceNow)
    }
    /// Her soru yüklemesinde artar; sahne buna bakarak hedefleri yeniden kurar.
    private(set) var round = 0
    /// Çıkış sorusu açıkken sahne ve tablo saatleri durur.
    var isPaused = false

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
    var answeredCount: Int {
        if kind.isTimed { return attempts }
        return phase == .finished ? min(index + 1, total) : index
    }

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

    func speak(_ text: String) {
        speaker(text)
    }

    /// Bir ipucu hakkı harcar; hak yoksa `false`.
    func useHint() -> Bool {
        guard phase == .aiming, hintsLeft > 0 else { return false }
        hintsLeft -= 1
        hasFiredOnce = true
        return true
    }

    /// Ödüllü reklam izlendi: bir ipucu hakkı eklenir.
    func grantHint() {
        hintsLeft += 1
    }

    // MARK: Bulmaca oyunlarından gelen sonuç

    /// Bulmaca sorusu çözüldü ya da çözülemedi. `bonus`, az ipucu/az hata için ek puandır.
    func resolve(correct: Bool, bonus: Int = 0) {
        guard phase == .aiming, let q = current else { return }
        missFeedbackTask?.cancel()
        hasFiredOnce = true
        if kind.isTimed {
            resolveTimed(correct: correct)
            return
        }
        phase = .resolving
        if correct {
            combo += 1
            let points = 100 + max(0, bonus) + max(0, combo - 1) * 25
            score += points
            correctCount += 1
            feedback = .correct(points: points)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            combo = 0
            lives -= 1
            feedback = kind.isBoard ? .boardLost : .notSolved(answer: q.options[q.answerIndex])
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        // Tablo kaybedilince kalan kelimelere bakacak kadar süre tanınır.
        scheduleAdvance(after: correct ? 1.9 : (kind.isBoard ? 4 : 2.8))
    }

    /// Tablo oyunlarında bulunan her eş ya da kelime: soru bitmeden puan yazılır.
    func addPoints(_ points: Int) {
        guard phase == .aiming else { return }
        hasFiredOnce = true
        score += points
    }

    // MARK: Süreli oyun

    /// İlk kartta saat başlar; süre bitince oyun biter.
    func startClockIfNeeded() {
        guard kind.isTimed, deadline == nil, phase == .aiming else { return }
        deadline = .now.addingTimeInterval(Self.timedSeconds)
        scheduleTimeout()
    }

    private func scheduleTimeout() {
        advanceTask?.cancel()
        advanceTask = Task { @MainActor [weak self] in
            while let self, !Task.isCancelled, self.phase != .finished {
                if self.timeLeft <= 0 {
                    self.finish()
                    return
                }
                try? await Task.sleep(for: .milliseconds(200))
            }
        }
    }

    /// Doğru: puan + 2 sn; yanlış: kombo sıfırlanır, 3 sn gider. Can kullanılmaz, kart hemen değişir.
    private func resolveTimed(correct: Bool) {
        startClockIfNeeded()
        attempts += 1
        lastAnswerCorrect = correct
        if correct {
            combo += 1
            score += 50 + min(combo - 1, 10) * 10
            correctCount += 1
            deadline = deadline?.addingTimeInterval(Self.timedBonus)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } else {
            combo = 0
            deadline = deadline?.addingTimeInterval(-Self.timedPenalty)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        if index >= total - 1 || timeLeft <= 0 {
            finish()
            return
        }
        index += 1
        round += 1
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
    /// `bonus`: tam isabet gibi oyuna özel ek puan.
    func hit(target: Int, bonus: Int = 0) {
        guard phase == .aiming, let q = current else { return }
        missFeedbackTask?.cancel()
        hasFiredOnce = true
        phase = .resolving
        if target == q.answerIndex {
            combo += 1
            let points = 100 + shotsLeft * 50 + max(0, combo - 1) * 25 + bonus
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
        guard phase != .finished else { return }
        advanceTask?.cancel()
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
        hintsLeft = Self.freeHints
        deadline = nil
        attempts = 0
        lastAnswerCorrect = nil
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
