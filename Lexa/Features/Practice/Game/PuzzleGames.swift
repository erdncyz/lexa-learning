import SwiftUI

/// Bulmaca oyunları (Harf Tahmini, Bilmece, Dinle ve Bul): SpriteKit sahnesi yerine
/// soru kartının altında SwiftUI ile çizilir. Can, puan, reklamla devam ve liderlik
/// tablosu `WordGameModel` üzerinden diğer oyunlarla aynı çalışır.
struct PuzzleBoard: View {
    let model: WordGameModel

    var body: some View {
        if let q = model.current, let word = q.word {
            if model.kind.isTimed {
                // Hızlı tur kartı kendi geçişini yönetir; saat her kartta yeniden kurulmasın.
                FastBoard(model: model, question: q, word: word)
            } else {
                Group {
                    switch model.kind {
                    case .hangman: HangmanBoard(model: model, question: q, word: word)
                    case .riddle: RiddleBoard(model: model, question: q, word: word)
                    case .sentence: SentenceBoard(model: model, question: q, word: word)
                    case .speak: SpeakBoard(model: model, question: q, word: word)
                    case .memory: MemoryBoard(model: model, question: q)
                    case .wheel: WheelBoard(model: model, question: q, word: word)
                    case .search: SearchBoard(model: model, question: q)
                    default: ListenBoard(model: model, question: q, word: word)
                    }
                }
                // Her soruda yerel durum (tahminler, açılan ipuçları) sıfırlansın.
                .id(model.round)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
            }
        }
    }
}

// MARK: - Ortak parçalar

struct PuzzleHeader: View {
    let model: WordGameModel
    let question: WordGameModel.Question

    var body: some View {
        HStack {
            Text(L10n.text("SORU %@/%@", "\(model.index + 1)", "\(model.total)"))
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(Color(hex: 0x6B7380))
            Spacer()
            // Tablo oyunlarında tek bir kelime sorulmaz; kaydedilecek kelime belirsiz kalır.
            if !model.kind.isBoard {
                Button(action: model.toggleSaveCurrent) {
                    Image(systemName: model.isCurrentSaved ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(model.isCurrentSaved ? Color(hex: 0xF2A100) : Color(hex: 0x6B7380))
                        .frame(width: 30, height: 30)
                }
                .accessibilityLabel(model.isCurrentSaved ? L10n.text("Kelimelerim’den çıkar") : L10n.text("Kelimelerim’e kaydet"))
            }
        }
    }
}

struct PuzzleProgress: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0xEFE7D2))
                Capsule().fill(Color(hex: 0xF2C230))
                    .frame(width: geo.size.width * max(0.04, progress))
            }
        }
        .frame(height: 6)
    }
}

/// Seçenek düğmesi: cevaplandıktan sonra doğru yeşil, seçilen yanlış kırmızı olur.
private struct OptionButton: View {
    let text: String
    let state: State
    let action: () -> Void

    enum State { case idle, correct, wrong, dimmed }

    var body: some View {
        Button(action: action) {
            HStack {
                Text(text)
                    .font(LexaFont.display(22))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                switch state {
                case .correct: Image(systemName: "checkmark.circle.fill")
                case .wrong: Image(systemName: "xmark.circle.fill")
                default: EmptyView()
                }
            }
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 58)
            // Gölge yalnız karta: yazıya verilirse harfler çift görünür.
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(fill)
                .shadow(color: .black.opacity(0.18), radius: 0, y: 3))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(hex: 0x1D2230), lineWidth: 2.5))
            .opacity(state == .dimmed ? 0.55 : 1)
        }
        .buttonStyle(PressableStyle())
        .disabled(state != .idle)
    }

    private var fill: Color {
        switch state {
        case .correct: Color(hex: 0xD9F3E1)
        case .wrong: Color(hex: 0xFBD9DB)
        default: .white
        }
    }

    private var foreground: Color {
        switch state {
        case .correct: Color(hex: 0x1F8F45)
        case .wrong: Color(hex: 0xD63B40)
        default: Color(hex: 0x1D2230)
        }
    }
}

private func optionState(_ index: Int, picked: Int?, answer: Int) -> OptionButton.State {
    guard let picked else { return .idle }
    if index == answer { return .correct }
    return index == picked ? .wrong : .dimmed
}

// MARK: - Harf Tahmini

/// Anlam verilir, kelime harf harf tahmin edilir. Her yanlış harf bir balonu patlatır;
/// balonlar bitmeden kelime bulunursa kalan balon başına ek puan.
private struct HangmanBoard: View {
    let model: WordGameModel
    let question: WordGameModel.Question
    let word: Word

    static let balloonCount = 5
    private static let balloonColors: [UInt32] = [0xF0435A, 0x3B8BEB, 0xF2C230, 0x3EAF58, 0x9B6BE0]

    @State private var guessed: Set<String> = []
    @State private var wrong = 0
    @State private var finished = false

    private var lang: LearningLanguage { word.lang }
    /// Tahmin edilecek harfler (aksanlar yok sayılır: "a" tahmini "á"yı da açar).
    private var needed: Set<String> { Set(word.term.filter(\.isLetter).map(Self.key)) }
    private var solved: Bool { needed.isSubset(of: guessed) }

    static func key(_ c: Character) -> String {
        String(c).folding(options: [.diacriticInsensitive], locale: nil).lowercased()
    }

    /// Dilin alfabesi (katalogdan). Kelimede alfabede olmayan bir harf varsa klavyeye eklenir,
    /// böylece her kelime çözülebilir kalır.
    private var keys: [String] {
        var letters: [String] = []
        var seen = Set<String>()
        for letter in lang.alphabet.map({ $0.folding(options: [.diacriticInsensitive], locale: nil).lowercased() })
            where !letter.isEmpty && seen.insert(letter).inserted {
            letters.append(letter)
        }
        if word.term.contains("ß"), seen.insert("ß").inserted { letters.append("ß") }
        for letter in needed.sorted() where seen.insert(letter).inserted {
            letters.append(letter)
        }
        return letters
    }

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 8) {
                PuzzleHeader(model: model, question: question)
                if let pos = word.pos, !pos.isEmpty {
                    Text(pos)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: 0x6B7380))
                }
                Text(word.meaning)
                    .font(LexaFont.display(26))
                    .foregroundStyle(Color(hex: 0x1D2230))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
                Text(model.kind.instruction(forward: true))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x4A525C))
                PuzzleProgress(progress: model.progress).padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .gamePill(radius: 20)

            balloons
            slots
            HintButton(model: model, freeTitle: L10n.text("İpucu: bir harf aç (%@)", "\(model.hintsLeft)"),
                       disabled: finished, onHint: revealHint)
                .padding(.top, 6)
            Spacer(minLength: 0)
            keyboard
        }
    }

    private var balloons: some View {
        HStack(spacing: 10) {
            ForEach(0..<Self.balloonCount, id: \.self) { i in
                let popped = i >= Self.balloonCount - wrong
                Image(uiImage: GameArt.balloon(Self.balloonColors[i], width: 40))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 30)
                    .scaleEffect(popped ? 0.3 : 1)
                    .opacity(popped ? 0 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.5), value: popped)
            }
        }
        .frame(height: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("%@ tahmin hakkı kaldı", "\(Self.balloonCount - wrong)"))
    }

    /// Kelimenin harf kutuları. Boşluk ve noktalama baştan görünür.
    private var slots: some View {
        let chars = Array(word.term)
        let letterCount = max(1, chars.count)
        return GeometryReader { geo in
            let size = min(36, (geo.size.width - CGFloat(letterCount - 1) * 4) / CGFloat(letterCount))
            HStack(spacing: 4) {
                ForEach(Array(chars.enumerated()), id: \.offset) { _, c in
                    if c.isLetter {
                        let shown = guessed.contains(Self.key(c)) || finished
                        let missed = finished && !guessed.contains(Self.key(c))
                        Text(shown ? display(c) : " ")
                            .font(.system(size: size * 0.62, weight: .heavy, design: .rounded))
                            .foregroundStyle(missed ? Color(hex: 0xD63B40) : Color(hex: 0x1D2230))
                            .frame(width: size, height: size * 1.25)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white))
                            .overlay(alignment: .bottom) {
                                Capsule().fill(Color(hex: 0x1D2230)).frame(height: 3)
                            }
                            .animation(.spring(response: 0.25), value: shown)
                    } else if c == " " {
                        Color.clear.frame(width: size * 0.5, height: size * 1.25)
                    } else {
                        Text(String(c))
                            .font(.system(size: size * 0.62, weight: .heavy, design: .rounded))
                            .foregroundStyle(Color(hex: 0x1D2230))
                            .frame(height: size * 1.25)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(height: 50)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(word.term.map { c in c.isLetter && !guessed.contains(Self.key(c)) && !finished ? "_" : c }))
    }

    private func display(_ c: Character) -> String {
        c == "ß" ? "ß" : String(c).uppercased()
    }

    private var keyboard: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
            ForEach(keys, id: \.self) { key in
                let used = guessed.contains(key)
                let hit = used && needed.contains(key)
                Button {
                    guess(key)
                } label: {
                    Text(key == "ß" ? "ß" : key.uppercased())
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(used ? (hit ? .white : Color(hex: 0x9AA3AD)) : Color(hex: 0x1D2230))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(used ? (hit ? Color(hex: 0x3EAF58) : Color(hex: 0xE4E7EB)) : .white))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color(hex: 0x1D2230).opacity(used ? 0.25 : 1), lineWidth: 2))
                }
                .buttonStyle(PressableStyle())
                .disabled(used || finished)
                .accessibilityLabel(key)
            }
        }
        .padding(10)
        .gamePill(radius: 18)
    }

    /// Henüz bulunmamış harflerden birini açar (yanlış sayılmaz).
    private func revealHint() {
        guard let key = needed.subtracting(guessed).randomElement() else { return }
        guess(key)
    }

    private func guess(_ key: String) {
        guard !finished, !guessed.contains(key) else { return }
        guessed.insert(key)
        model.markStarted()
        if needed.contains(key) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if solved {
                finished = true
                model.speak(word.term)
                model.resolve(correct: true, bonus: (Self.balloonCount - wrong) * 30)
            }
        } else {
            wrong += 1
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            if wrong >= Self.balloonCount {
                finished = true
                model.resolve(correct: false)
            }
        }
    }
}

// MARK: - Bilmece

/// İpuçları sırayla açılır: boşluklu örnek cümle, okunuş, ilk harf, anlam.
/// Kapalı kalan her ipucu 50 ek puan.
private struct RiddleBoard: View {
    let model: WordGameModel
    let question: WordGameModel.Question
    let word: Word

    @State private var revealed = 1
    @State private var picked: Int?

    private var clues: [(symbol: String, text: String)] {
        var list: [(String, String)] = []
        if let example = word.example,
           let range = example.range(of: word.term, options: [.caseInsensitive, .diacriticInsensitive]) {
            list.append(("text.quote", example.replacingCharacters(in: range, with: "_____")))
        }
        if let ipa = word.ipa, !ipa.isEmpty {
            list.append(("waveform", L10n.text("Okunuşu: %@", ipa)))
        }
        let letters = word.term.filter(\.isLetter)
        if let first = letters.first {
            list.append(("character.cursor.ibeam", L10n.text("%@ ile başlar · %@ harf", String(first).uppercased(), "\(letters.count)")))
        }
        list.append(("lightbulb.fill", L10n.text("Anlamı: %@", word.meaning)))
        return list
    }

    var body: some View {
        let clues = clues
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                PuzzleHeader(model: model, question: question)
                Text(model.kind.instruction(forward: true))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x1D2230))
                ForEach(Array(clues.prefix(revealed).enumerated()), id: \.offset) { i, clue in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: clue.symbol)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Color(hex: 0x3B7FE0))
                            .frame(width: 20)
                        Text(clue.text)
                            .font(i == 0 ? LexaFont.display(19) : .system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(hex: 0x1D2230))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                if revealed < clues.count, picked == nil {
                    HintButton(model: model, freeTitle: L10n.text("Yeni ipucu aç (%@) · −50", "\(model.hintsLeft)"),
                               disabled: false) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { revealed += 1 }
                    }
                    .frame(maxWidth: .infinity)
                }
                PuzzleProgress(progress: model.progress).padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .gamePill(radius: 20)

            Spacer(minLength: 0)

            VStack(spacing: 10) {
                ForEach(question.options.indices, id: \.self) { i in
                    OptionButton(text: question.options[i], state: optionState(i, picked: picked, answer: question.answerIndex)) {
                        choose(i, clueCount: clues.count)
                    }
                }
            }
        }
    }

    private func choose(_ index: Int, clueCount: Int) {
        guard picked == nil else { return }
        picked = index
        let correct = index == question.answerIndex
        if correct { model.speak(word.term) }
        model.resolve(correct: correct, bonus: (clueCount - revealed) * 50)
    }
}

// MARK: - Dinle ve Bul

/// Kelime sesli okunur, yazılışı sesçe yakın üç seçenekten doğru olanı seçilir.
/// Tekrar dinlemeden bilinirse ek puan.
private struct ListenBoard: View {
    let model: WordGameModel
    let question: WordGameModel.Question
    let word: Word

    @State private var plays = 0
    @State private var picked: Int?
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 12) {
                PuzzleHeader(model: model, question: question)
                Button(action: play) {
                    ZStack {
                        Circle().fill(Color(hex: 0x3B7FE0).opacity(0.18))
                            .scaleEffect(pulse ? 1.18 : 1)
                        Circle().fill(Color(hex: 0x3B7FE0))
                            .padding(14)
                        Image(systemName: "speaker.wave.3.fill")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 120, height: 120)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(L10n.text("Kelimeyi dinle"))
                Text(picked == nil ? model.kind.instruction(forward: true) : word.meaning)
                    .font(picked == nil ? .system(size: 16, weight: .semibold, design: .rounded) : LexaFont.display(22))
                    .foregroundStyle(Color(hex: picked == nil ? 0x4A525C : 0x1D2230))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if picked == nil {
                    Text(plays <= 1 ? L10n.text("Tekrar dinlemeden bilirsen +100") : L10n.text("Tekrar dinledin, ek puan azaldı"))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: 0x6B7380))
                }
                PuzzleProgress(progress: model.progress).padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .gamePill(radius: 20)

            Spacer(minLength: 0)

            VStack(spacing: 10) {
                ForEach(question.options.indices, id: \.self) { i in
                    OptionButton(text: question.options[i], state: optionState(i, picked: picked, answer: question.answerIndex)) {
                        choose(i)
                    }
                }
            }
        }
        .task {
            // Kart yerleşince kelime kendiliğinden okunur.
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, plays == 0 else { return }
            play()
        }
    }

    private func play() {
        plays += 1
        if plays > 1 { model.markStarted() }
        model.speak(word.term)
        withAnimation(.easeOut(duration: 0.25)) { pulse = true }
        withAnimation(.easeIn(duration: 0.35).delay(0.25)) { pulse = false }
    }

    private func choose(_ index: Int) {
        guard picked == nil else { return }
        picked = index
        let correct = index == question.answerIndex
        // İlk dinleme ücretsiz: tekrar dinlemeden +100, bir tekrarla +50.
        model.resolve(correct: correct, bonus: max(0, 3 - plays) * 50)
    }
}

// MARK: - İpucu düğmesi

/// Bulmaca oyunlarının ortak ipucu düğmesi: oyun başına ücretsiz hak (`WordGameModel.freeHints`),
/// hak bitince ödüllü reklamla yeni ipucu. Reklam yoksa düğme pasifleşir.
struct HintButton: View {
    let model: WordGameModel
    let freeTitle: String
    let disabled: Bool
    let onHint: () -> Void

    @State private var adFailed = false
    private let ads = RewardedAds.shared

    var body: some View {
        let free = model.hintsLeft > 0
        let canWatch = !free && ads.isAvailable
        VStack(spacing: 4) {
            Button {
                if free {
                    if model.useHint() { onHint() }
                } else {
                    adFailed = false
                    ads.present { earned in
                        guard earned else { adFailed = true; return }
                        model.grantHint()
                        if model.useHint() { onHint() }
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: free ? "lightbulb.fill" : (ads.isReady ? "play.rectangle.fill" : "hourglass"))
                        .font(.system(size: 16, weight: .bold))
                    Text(free ? freeTitle : (canWatch ? L10n.text("Reklam izle, ipucu al") : L10n.text("İpucu hakkın bitti")))
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(free ? Color(hex: 0x8A5A00) : .white)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Capsule().fill(free ? Color(hex: 0xFFE89A) : Color(hex: 0xF0435A)))
                .overlay(Capsule().strokeBorder(Color(hex: 0x1D2230), lineWidth: 2))
                .opacity(free || (canWatch && ads.isReady) ? 1 : 0.55)
            }
            .buttonStyle(PressableStyle())
            .disabled(disabled || model.phase != .aiming || (!free && (!canWatch || !ads.isReady || ads.isPresenting)))
            if adFailed {
                Text(L10n.text("Reklam tamamlanmadı, ipucu verilmedi."))
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: 0xD63B40))
            }
        }
        .onAppear { ads.preload() }
    }
}
