import AVFoundation
import Speech
import SwiftUI

/// Mikrofonu dinleyip söyleneni canlı olarak yazıya çevirir (Söyle Bakalım).
/// Önce telefonda tanımayı dener; o dil için cihazda model yoksa Apple'ın sunucusuna geçer.
@MainActor
@Observable
final class SpeechListener {
    enum State: Equatable { case idle, listening, finishing, denied, unavailable }

    private(set) var state: State = .idle
    /// Konuşurken anlık güncellenir (dikte gibi).
    private(set) var transcript = ""
    /// Mikrofon seviyesi 0…1; dalga animasyonu için.
    private(set) var level: Double = 0

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var tapInstalled = false
    @ObservationIgnored private var recognizer: SFSpeechRecognizer?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var maxTimer: Task<Void, Never>?
    @ObservationIgnored private var silenceTimer: Task<Void, Never>?
    @ObservationIgnored private var onFinish: ((String) -> Void)?
    @ObservationIgnored private var matcher: ((String) -> Bool)?
    @ObservationIgnored private var onDevice = false
    @ObservationIgnored private var generation = 0

    /// Konuştuktan sonra bu kadar sessizlik olursa dinleme biter.
    static let silenceGap: Duration = .milliseconds(1300)

    /// Dinlemeyi başlatır. `matches` doğru söylendiğinde erken bitirir; `onFinish` bir kez,
    /// duyulan son metinle çağrılır (eşleşme, sessizlik, dokunma ya da süre dolması).
    func start(language: String, seconds: Double = 7,
               matches: @escaping (String) -> Bool,
               onFinish: @escaping (String) -> Void) async {
        cancel()
        #if DEBUG
        if let demo = UserDefaults.standard.string(forKey: "lexaSpeechDemo") {
            await runDemo(demo, matches: matches, onFinish: onFinish)
            return
        }
        #endif
        guard await Self.requestPermissions() else {
            state = .denied
            return
        }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: language)), recognizer.isAvailable else {
            NSLog("[Lexa] speech: recognizer unavailable for %@", language)
            state = .unavailable
            return
        }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            state = .unavailable
            return
        }

        // Her dinlemede yeni motor: giriş biçimi oturum kayıt moduna geçtikten sonra okunmalı.
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            NSLog("[Lexa] speech: no microphone input (%d ch, %.0f Hz)", format.channelCount, format.sampleRate)
            state = .unavailable
            return
        }
        self.engine = engine
        self.recognizer = recognizer
        self.onFinish = onFinish
        self.matcher = matches
        transcript = ""
        level = 0
        onDevice = recognizer.supportsOnDeviceRecognition
        let request = makeRequest()
        Self.installTap(on: input, format: format, target: TapTarget(listener: self))
        tapInstalled = true
        engine.prepare()
        do {
            try engine.start()
        } catch {
            NSLog("[Lexa] speech: engine start failed: %@", error.localizedDescription)
            stopAudio()
            self.request = nil
            state = .unavailable
            return
        }
        state = .listening
        beginRecognition(with: request)
        maxTimer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    #if DEBUG
    /// Simülatörde konuşma tanıma yok: `-lexaSpeechDemo "metin"` ile dikteyi taklit eder.
    private func runDemo(_ text: String, matches: @escaping (String) -> Bool, onFinish: @escaping (String) -> Void) async {
        self.onFinish = onFinish
        self.matcher = matches
        transcript = ""
        state = .listening
        for word in text.split(separator: " ") {
            for _ in 0..<4 {
                level = Double.random(in: 0.3...0.9)
                try? await Task.sleep(for: .milliseconds(120))
            }
            guard state == .listening else { return }
            transcript = transcript.isEmpty ? String(word) : transcript + " " + word
            if matches(transcript) {
                try? await Task.sleep(for: .milliseconds(500))
                complete()
                return
            }
        }
        level = 0
        try? await Task.sleep(for: .seconds(1.5))
        guard state == .listening else { return }
        stop()
    }
    #endif

    /// Kullanıcı mikrofona tekrar dokundu ya da sessizlik oldu: son sonucu kısa süre bekleyip bitir.
    func stop() {
        guard state == .listening else { return }
        state = .finishing
        stopAudio()
        request?.endAudio()
        let current = generation
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard let self, self.generation == current, self.state == .finishing else { return }
            self.complete()
        }
    }

    /// Sonuç bildirmeden durdur (soru değişti, ekran kapandı).
    func cancel() {
        onFinish = nil
        complete()
    }

    // MARK: Tanıma

    private func makeRequest() -> SFSpeechAudioBufferRecognitionRequest {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = onDevice
        request.taskHint = .dictation
        self.request = request
        return request
    }

    private func beginRecognition(with request: SFSpeechAudioBufferRecognitionRequest) {
        guard let recognizer else { return }
        generation += 1
        let current = generation
        task = Self.recognize(with: recognizer, request: request) { [weak self] text, isFinal, failed in
            Task { @MainActor in self?.received(text, isFinal: isFinal, failed: failed, generation: current) }
        }
    }

    fileprivate func append(_ buffer: AVAudioPCMBuffer) {
        request?.append(buffer)
    }

    fileprivate func updateLevel(_ value: Double) {
        guard state == .listening else { return }
        level = level * 0.6 + value * 0.4
    }

    private func received(_ text: String?, isFinal: Bool, failed: Bool, generation: Int) {
        guard generation == self.generation, state == .listening || state == .finishing else { return }
        if failed && transcript.isEmpty && onDevice && state == .listening {
            // Cihazda bu dil için model yok: sunucu tanımasıyla aynı dinlemeye devam et.
            onDevice = false
            task?.cancel()
            beginRecognition(with: makeRequest())
            return
        }
        if failed && transcript.isEmpty && state == .listening {
            // Tanıyıcı hiç başlayamadı (ör. simülatör): deneme hakkı yemesin.
            onFinish = nil
            complete()
            state = .unavailable
            return
        }
        if let text, !text.isEmpty, text != transcript {
            transcript = text
            scheduleSilenceStop()
        }
        if isFinal || failed || (matcher?(transcript) ?? false) {
            complete()
        }
    }

    private func scheduleSilenceStop() {
        silenceTimer?.cancel()
        silenceTimer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.silenceGap)
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    private func stopAudio() {
        if let engine {
            if engine.isRunning { engine.stop() }
            if tapInstalled { engine.inputNode.removeTap(onBus: 0) }
        }
        tapInstalled = false
        engine = nil
        level = 0
    }

    private func complete() {
        maxTimer?.cancel()
        silenceTimer?.cancel()
        maxTimer = nil
        silenceTimer = nil
        generation += 1
        stopAudio()
        request?.endAudio()
        task?.cancel()
        request = nil
        task = nil
        matcher = nil
        let wasActive = state == .listening || state == .finishing
        if wasActive { state = .idle }
        if wasActive { try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers) }
        let finish = onFinish
        onFinish = nil
        finish?(transcript)
    }

    /// Ses iş parçacığından ana aktöre güvenli köprü.
    private final class TapTarget: @unchecked Sendable {
        weak var listener: SpeechListener?
        init(listener: SpeechListener) { self.listener = listener }
    }

    // Ses ve tanıma geri çağrıları arka plan iş parçacığında gelir; ana aktöre bağlı olmamalılar.
    private nonisolated static func installTap(on input: AVAudioInputNode, format: AVAudioFormat, target: TapTarget) {
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            var peak: Float = 0
            if let data = buffer.floatChannelData?[0] {
                for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(data[i])) }
            }
            let value = Double(min(1, peak * 4))
            Task { @MainActor in
                target.listener?.append(buffer)
                target.listener?.updateLevel(value)
            }
        }
    }

    private nonisolated static func recognize(with recognizer: SFSpeechRecognizer,
                                              request: SFSpeechAudioBufferRecognitionRequest,
                                              handler: @escaping @Sendable (String?, Bool, Bool) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            if let error { NSLog("[Lexa] speech error: %@", error.localizedDescription) }
            handler(result?.bestTranscription.formattedString, result?.isFinal ?? false, error != nil)
        }
    }

    private static func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard speech == .authorized else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    /// Karşılaştırma için: küçük harf, aksansız, yalnız harf/rakam ve tek boşluk.
    nonisolated static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        let cleaned = folded.map { $0.isLetter || $0.isNumber ? $0 : " " }
        return String(cleaned).split(separator: " ").joined(separator: " ")
    }

    /// Söylenen metin hedef ifadeyi içeriyor mu? ("pain killer" ile "painkiller" de eşleşir.)
    nonisolated static func heard(_ transcript: String, matches term: String) -> Bool {
        let said = normalize(transcript)
        let target = normalize(term)
        guard !target.isEmpty else { return false }
        if " \(said) ".contains(" \(target) ") { return true }
        return said.replacingOccurrences(of: " ", with: "").contains(target.replacingOccurrences(of: " ", with: ""))
    }
}

// MARK: - Söyle Bakalım

/// Kelime görünür; kullanıcı önce doğru telaffuzu dinleyebilir, sonra mikrofona söyler.
/// 3 deneme hakkı var: ilk denemede +100, ikincide +50. Bitince soru kaybedilir.
struct SpeakBoard: View {
    let model: WordGameModel
    let question: WordGameModel.Question
    let word: Word

    static let maxTries = 3

    @State private var listener = SpeechListener()
    @State private var tries = 0
    @State private var finished = false
    @State private var lastHeard: String?
    @State private var success = false
    @State private var pulse = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 10) {
                PuzzleHeader(model: model, question: question)
                Text(model.kind.instruction(forward: true))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
                HStack(spacing: 10) {
                    Text(word.term)
                        .font(LexaFont.display(36))
                        .foregroundStyle(Color(hex: 0x1D2230))
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                    Button { model.speak(word.term) } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color(hex: 0x3B7FE0)))
                    }
                    .accessibilityLabel(L10n.text("%@, dinle", word.term))
                }
                if let ipa = word.ipa, !ipa.isEmpty {
                    Text(ipa)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(Color(hex: 0x6B7380))
                }
                Text(word.meaning)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x1D2230))
                    .multilineTextAlignment(.center)
                PuzzleProgress(progress: model.progress).padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .gamePill(radius: 20)

            Spacer(minLength: 0)
            status
            micButton
            triesDots
            Spacer(minLength: 0)
            if !finished, listener.state != .denied {
                Button(L10n.text("Şu an konuşamıyorum, geç")) { skip() }
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
                    .padding(.bottom, 4)
            }
        }
        .onDisappear { listener.cancel() }
    }

    @ViewBuilder
    private var status: some View {
        switch listener.state {
        case .denied:
            VStack(spacing: 8) {
                Text(L10n.text("Bu oyun için mikrofon ve konuşma tanıma izni gerekiyor."))
                    .multilineTextAlignment(.center)
                Button(L10n.text("Ayarları Aç")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .font(.system(size: 15, weight: .heavy, design: .rounded))
            }
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(Color(hex: 0xD63B40))
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.85)))
        case .unavailable:
            statusText(L10n.text("Konuşma tanıma şu an kullanılamıyor. Biraz sonra tekrar dene."), color: 0xD63B40)
        case .listening, .finishing, .idle:
            dictationBox
        }
    }

    /// Dikte kutusu: konuşurken söylenen canlı yazılır, bitince sonuç rengiyle kalır.
    private var dictationBox: some View {
        let live = listener.state == .listening || listener.state == .finishing
        let text = live ? listener.transcript : (lastHeard ?? "")
        let color: UInt32 = live || lastHeard == nil ? 0x1D2230 : success ? 0x1F8F45 : 0xD63B40
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(boxTitle(live: live, empty: text.isEmpty))
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .kerning(0.8)
                    .textCase(.uppercase)
                    .foregroundStyle(Color(hex: live || lastHeard == nil ? 0x6B7380 : color))
                Spacer(minLength: 0)
                if listener.state == .listening { LevelBars(level: listener.level) }
                if !live, lastHeard != nil {
                    Image(systemName: success ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(Color(hex: color))
                }
            }
            Group {
                if text.isEmpty {
                    Text(placeholder(live: live))
                        .foregroundStyle(Color(hex: 0x9AA3AD))
                } else {
                    Text(text).foregroundStyle(Color(hex: color))
                        + Text(listener.state == .listening ? " |" : "").foregroundStyle(Color(hex: 0x3B7FE0))
                }
            }
            .font(.system(size: 24, weight: .bold, design: .rounded))
            .lineLimit(3)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.interpolate)
            .animation(.easeOut(duration: 0.15), value: text)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.white.opacity(0.9))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color(hex: listener.state == .listening ? 0xF0435A : 0x1D2230).opacity(listener.state == .listening ? 0.8 : 0.25),
                                  lineWidth: 2))
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }

    private func boxTitle(live: Bool, empty: Bool) -> String {
        switch listener.state {
        case .listening: return L10n.text("Dinliyorum")
        case .finishing: return L10n.text("Kontrol ediliyor")
        default:
            if success { return L10n.text("Harika telaffuz!") }
            if lastHeard != nil { return empty ? L10n.text("Bir şey duyamadım") : L10n.text("Duyduğum") }
            return L10n.text("Söylediğin burada yazılacak")
        }
    }

    private func placeholder(live: Bool) -> String {
        if live { return L10n.text("Konuşmaya başla…") }
        if lastHeard != nil { return L10n.text("Tekrar dene, biraz daha yüksek sesle") }
        return L10n.text("Mikrofona dokun ve “%@” de", word.term)
    }

    private func statusText(_ text: String, color: UInt32) -> some View {
        Text(text)
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .foregroundStyle(Color(hex: color))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(.white.opacity(0.85)))
    }

    private var micButton: some View {
        let listening = listener.state == .listening
        return Button(action: toggleListening) {
            ZStack {
                Circle().fill(Color(hex: listening ? 0xF0435A : 0x3EAF58).opacity(0.22))
                    .scaleEffect(listening ? (pulse ? 1.06 : 1) + listener.level * 0.14 : 1)
                    .animation(.easeOut(duration: 0.12), value: listener.level)
                Circle().fill(Color(hex: listening ? 0xF0435A : 0x3EAF58))
                    .padding(16)
                    .overlay(Circle().strokeBorder(Color(hex: 0x1D2230), lineWidth: 2.5).padding(16))
                Image(systemName: listening ? "stop.fill" : "mic.fill")
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(.white)
            }
            .frame(width: 140, height: 140)
        }
        .buttonStyle(PressableStyle())
        .disabled(finished || listener.state == .denied)
        .opacity(finished ? 0.5 : 1)
        .accessibilityLabel(listening ? L10n.text("Dinlemeyi bitir") : L10n.text("Söylemeye başla"))
        .onChange(of: listening) { _, now in
            if now {
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true }
            } else {
                pulse = false
            }
        }
    }

    private var triesDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<Self.maxTries, id: \.self) { i in
                Circle()
                    .fill(i < Self.maxTries - tries ? Color(hex: 0x3B7FE0) : Color(hex: 0xD9D2C3))
                    .frame(width: 10, height: 10)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("%@ deneme hakkı kaldı", "\(Self.maxTries - tries)"))
    }

    private func toggleListening() {
        if listener.state == .listening {
            listener.stop()
            return
        }
        guard listener.state != .finishing else { return }
        model.markStarted()
        let term = word.term
        Task {
            await listener.start(language: word.lang.speechCode,
                                 matches: { SpeechListener.heard($0, matches: term) },
                                 onFinish: { evaluate($0) })
        }
    }

    private func evaluate(_ heard: String) {
        guard !finished else { return }
        if SpeechListener.heard(heard, matches: word.term) {
            success = true
            finished = true
            lastHeard = heard
            model.resolve(correct: true, bonus: max(0, 2 - tries) * 50)
            return
        }
        tries += 1
        lastHeard = heard
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        if tries >= Self.maxTries {
            finished = true
            model.speak(word.term)
            model.resolve(correct: false)
        }
    }

    private func skip() {
        listener.cancel()
        finished = true
        model.resolve(correct: false)
    }
}

/// Konuşurken mikrofon seviyesini gösteren küçük çubuklar.
private struct LevelBars: View {
    let level: Double
    private let weights: [Double] = [0.5, 0.85, 1, 0.7, 0.45]

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(weights.indices, id: \.self) { i in
                Capsule()
                    .fill(Color(hex: 0xF0435A))
                    .frame(width: 4, height: 4 + 16 * min(1, level * weights[i] * 1.6))
            }
        }
        .frame(height: 20)
        .animation(.easeOut(duration: 0.1), value: level)
        .accessibilityHidden(true)
    }
}
