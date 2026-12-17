import AppIntents
import AVFoundation

/// Telaffuz: AVSpeechSynthesizer (cihazda, ücretsiz, çevrim dışı).
@MainActor
final class SpeechService {
    static let shared = SpeechService()
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ parts: [String], language: String, rate: Float = 0.45) {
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
        SpeechService.shared.speak([term, example].compactMap { $0 }, language: language)
        return .result()
    }
}
