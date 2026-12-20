import AppIntents
import AVFoundation

/// Telaffuz: AVSpeechSynthesizer (cihazda, ücretsiz, çevrim dışı).
@MainActor
final class SpeechService: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = SpeechService()
    private let synthesizer = AVSpeechSynthesizer()
    private var lastUtterance: AVSpeechUtterance?
    private var finishWaiter: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Konuşmayı başlatır ve bitene kadar bekler. Widget intent'i bunu kullanır: intent erken
    /// biterse sistem süreci askıya alır ve ses yarıda kesilir (ya da hiç duyulmaz).
    func speakAndWait(_ parts: [String], language: String, rate: Float = 0.45, timeout: Duration = .seconds(20)) async {
        speak(parts, language: language, rate: rate)
        guard let last = lastUtterance else { return }
        await withCheckedContinuation { continuation in
            finishWaiter = continuation
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                if self.lastUtterance === last { self.resumeWaiter() }
            }
        }
    }

    private func resumeWaiter() {
        finishWaiter?.resume()
        finishWaiter = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if utterance === self.lastUtterance { self.resumeWaiter() }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if utterance === self.lastUtterance { self.resumeWaiter() }
        }
    }

    func speak(_ parts: [String], language: String, rate: Float = 0.45) {
        // Önceki konuşmayı bekleyen varsa serbest bırak.
        resumeWaiter()
        lastUtterance = nil
        synthesizer.stopSpeaking(at: .immediate)
        // Sessiz modda da telaffuzu çal, arka plandaki müziği kesme.
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, options: .mixWithOthers)
            try session.setActive(true)
        } catch {
            // Oturum ayarlanamazsa mevcut ses ayarlarıyla yine de dene.
            NSLog("Seslendirme oturumu ayarlanamadı: %@", error.localizedDescription)
        }

        let voice = AVSpeechSynthesisVoice(language: language)
        for part in parts where !part.isEmpty {
            let utterance = AVSpeechUtterance(string: part)
            utterance.voice = voice
            utterance.rate = rate
            utterance.postUtteranceDelay = 0.25
            synthesizer.speak(utterance)
            lastUtterance = utterance
        }
    }
}

struct SpeakWidgetWord: AudioPlaybackIntent {
    static var title: LocalizedStringResource = "Kelimeyi dinle"
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Kelime") var term: String
    @Parameter(title: "Cümle") var example: String?
    @Parameter(title: "Dil") var language: String

    init() {}

    init(term: String, example: String?, language: String) {
        self.term = term
        self.example = example
        self.language = language
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await SpeechService.shared.speakAndWait([term, example].compactMap { $0 }, language: language)
        return .result()
    }
}
