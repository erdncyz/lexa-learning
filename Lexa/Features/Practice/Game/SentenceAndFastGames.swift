import SwiftUI

// MARK: - Cümle Kur

/// Örnek cümlenin kelimeleri karışık gelir; sırayla dokunarak cümle kurulur.
/// Üstte cümlenin çevirisi ve hedef kelimenin anlamı ipucu olarak durur.
/// İlk denemede doğruysa +100, ikinci denemede +30. İki yanlışta soru kaybedilir.
struct SentenceBoard: View {
    let model: WordGameModel
    let question: WordGameModel.Question
    let word: Word

    private struct Tile: Identifiable, Equatable {
        let id: Int
        let text: String
    }

    private let tokens: [String]
    @State private var tiles: [Tile]
    @State private var placed: [Int] = []
    @State private var tries = 0
    @State private var finished = false
    @State private var shake = 0

    static let maxTries = 2

    init(model: WordGameModel, question: WordGameModel.Question, word: Word) {
        self.model = model
        self.question = question
        self.word = word
        let tokens = QuizBuilder.sentenceTokens(word) ?? (word.example ?? word.term).split(separator: " ").map(String.init)
        self.tokens = tokens
        var shuffled = tokens.enumerated().map { Tile(id: $0.offset, text: $0.element) }
        // Karışık sıra doğru sırayla aynı gelmesin.
        for _ in 0..<8 where shuffled.map(\.text) == tokens && tokens.count > 1 { shuffled.shuffle() }
        if shuffled.map(\.text) == tokens { shuffled.shuffle() }
        _tiles = State(initialValue: shuffled)
    }

    private var placedTexts: [String] { placed.compactMap { id in tiles.first { $0.id == id }?.text } }

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                PuzzleHeader(model: model, question: question)
                Text(model.kind.instruction(forward: true))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0x1D2230))
                if let translation = word.exampleTr {
                    Text(translation)
                        .font(LexaFont.display(20))
                        .foregroundStyle(Color(hex: 0x1D2230))
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    Text(word.term).font(.system(size: 14, weight: .heavy, design: .rounded))
                    Text("=").foregroundStyle(Color(hex: 0x6B7380))
                    Text(word.meaning).font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(Color(hex: 0x3B7FE0))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color(hex: 0xE3EEFC)))
                PuzzleProgress(progress: model.progress).padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .gamePill(radius: 20)

            answerArea
            if !finished {
                HintButton(model: model, freeTitle: L10n.text("İpucu: sıradaki kelime (%@)", "\(model.hintsLeft)"),
                           disabled: finished, onHint: revealNext)
            }
            Spacer(minLength: 0)
            tilePool
        }
    }

    /// Kurulan cümle: kelimelere dokununca geri çıkarlar.
    private var answerArea: some View {
        FlowLayout(spacing: 8) {
            if finished && placedTexts != tokens {
                // Çözülemediyse doğru cümle gösterilir.
                ForEach(Array(tokens.enumerated()), id: \.offset) { _, text in
                    tileLabel(text, style: .answer)
                }
            } else {
                ForEach(placed, id: \.self) { id in
                    if let tile = tiles.first(where: { $0.id == id }) {
                        Button { unplace(id) } label: { tileLabel(tile.text, style: finished ? .solved : .placed) }
                            .buttonStyle(PressableStyle())
                            .disabled(finished)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.55))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color(hex: 0x1D2230).opacity(0.35), style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
        }
        .modifier(Shake(animatableData: CGFloat(shake)))
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: placed)
        .accessibilityElement(children: .combine)
    }

    private var tilePool: some View {
        FlowLayout(spacing: 8) {
            ForEach(tiles) { tile in
                let used = placed.contains(tile.id)
                Button { place(tile.id) } label: { tileLabel(tile.text, style: .pool) }
                    .buttonStyle(PressableStyle())
                    .opacity(used ? 0 : 1)
                    .disabled(used || finished)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .gamePill(radius: 18)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: placed)
    }

    private enum TileStyle { case pool, placed, solved, answer }

    private func tileLabel(_ text: String, style: TileStyle) -> some View {
        let fill: UInt32 = switch style {
        case .pool, .placed: 0xFFFFFF
        case .solved: 0xD9F3E1
        case .answer: 0xFBD9DB
        }
        return Text(text)
            .font(.system(size: 19, weight: .bold, design: .rounded))
            .foregroundStyle(Color(hex: 0x1D2230))
            .padding(.horizontal, 12)
            .frame(minHeight: 42)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(hex: fill))
                .shadow(color: .black.opacity(0.15), radius: 0, y: 2))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color(hex: 0x1D2230), lineWidth: 2))
    }

    private func place(_ id: Int) {
        guard !finished, !placed.contains(id) else { return }
        model.markStarted()
        placed.append(id)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if placed.count == tokens.count { check() }
    }

    private func unplace(_ id: Int) {
        guard !finished else { return }
        placed.removeAll { $0 == id }
    }

    /// İpucu: yanlış yerleşen kısım geri alınır, sıradaki doğru kelime yerleşir.
    private func revealNext() {
        let current = placedTexts
        let keep = zip(current, tokens).prefix { $0 == $1 }.count
        placed = Array(placed.prefix(keep))
        guard keep < tokens.count,
              let tile = tiles.first(where: { $0.text == tokens[keep] && !placed.contains($0.id) }) else { return }
        place(tile.id)
    }

    private func check() {
        if placedTexts == tokens {
            finished = true
            if let example = word.example { model.speak(example) }
            model.resolve(correct: true, bonus: tries == 0 ? 100 : 30)
            return
        }
        tries += 1
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        withAnimation(.linear(duration: 0.4)) { shake += 1 }
        if tries >= Self.maxTries {
            finished = true
            model.resolve(correct: false)
            return
        }
        // Doğru başlangıç kalır, gerisi havuza döner.
        let keep = zip(placedTexts, tokens).prefix { $0 == $1 }.count
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            placed = Array(placed.prefix(keep))
        }
    }
}

/// Yanlış cevapta alanı ya da kartı sallar; değer her artışında bir kez oynar.
struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 4), y: 0))
    }
}

/// Satıra sığmayan öğeleri alt satıra geçiren basit akış yerleşimi.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = arrange(subviews, width: width)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let used = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? used, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews, width: bounds.width)
        for row in rows {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0; var y: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            var row = rows[rows.count - 1]
            let needed = row.items.isEmpty ? size.width : row.width + spacing + size.width
            if needed > width, !row.items.isEmpty {
                let y = row.y + row.height + spacing
                rows.append(Row(items: [index], width: size.width, height: size.height, y: y))
                continue
            }
            row.items.append(index)
            row.width = needed
            row.height = max(row.height, size.height)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.items.isEmpty }
    }
}

// MARK: - Hızlı Tur

/// 60 saniye: kelime ve bir anlam gelir; doğruysa sağa, yanlışsa sola kaydırılır.
/// Doğru +2 sn, yanlış −3 sn. Saat ilk cevapla başlar.
struct FastBoard: View {
    let model: WordGameModel
    let question: WordGameModel.Question
    let word: Word

    @State private var drag: CGSize = .zero

    private var shown: String { question.options[0] }

    var body: some View {
        VStack(spacing: 16) {
            clock
            Spacer(minLength: 0)
            card
                .id(model.round)
                .transition(.asymmetric(insertion: .scale(scale: 0.9).combined(with: .opacity),
                                        removal: .move(edge: (model.lastAnswerCorrect ?? true) ? .trailing : .leading).combined(with: .opacity)))
            // Önceki kartın gerçek anlamı: yanlış bilince ne olduğunu öğrensin.
            if let ok = model.lastAnswerCorrect, model.index > 0, model.questions.indices.contains(model.index - 1) {
                let previous = model.questions[model.index - 1]
                Label("\(previous.prompt) = \(previous.options[1])", systemImage: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(ok ? Color(hex: 0x1F8F45) : Color(hex: 0xD63B40))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(.white.opacity(0.85)))
                    .id(model.round)
                    .transition(.opacity)
            }
            if model.combo >= 2 {
                Label(L10n.text("%@ kombo", "x\(model.combo)"), systemImage: "flame.fill")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xD9701A))
                    .transition(.scale.combined(with: .opacity))
            }
            Spacer(minLength: 0)
            HStack(spacing: 16) {
                answerButton(isTrue: false)
                answerButton(isTrue: true)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: model.round)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: model.combo)
    }

    private var clock: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
            let left = model.timeLeft
            let fraction = left / WordGameModel.timedSeconds
            VStack(spacing: 6) {
                HStack {
                    Label(model.deadline == nil ? L10n.text("Başlamak için kartı kaydır") : L10n.text("%@ sn", "\(Int(left.rounded(.up)))"),
                          systemImage: "timer")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .foregroundStyle(left < 10 && model.deadline != nil ? Color(hex: 0xD63B40) : Color(hex: 0x1D2230))
                        .contentTransition(.numericText())
                    Spacer()
                    Text(L10n.text("%@ doğru", "\(model.correctCount)"))
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(hex: 0x4A525C))
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(hex: 0xEFE7D2))
                        Capsule().fill(left < 10 ? Color(hex: 0xF0435A) : Color(hex: 0x3EAF58))
                            .frame(width: geo.size.width * min(1, max(0, fraction)))
                    }
                }
                .frame(height: 8)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .gamePill(radius: 18)
    }

    private var card: some View {
        let tilt = drag.width / 18
        let leaning: Bool? = abs(drag.width) > 40 ? drag.width > 0 : nil
        return VStack(spacing: 14) {
            Text(model.kind.instruction(forward: true))
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: 0x6B7380))
            Text(word.term)
                .font(LexaFont.display(38))
                .foregroundStyle(Color(hex: 0x1D2230))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
            Rectangle().fill(Color(hex: 0x1D2230).opacity(0.12)).frame(height: 1.5)
            Text(shown)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: 0x3B4250))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 250)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(leaning == true ? Color(hex: 0xD9F3E1) : leaning == false ? Color(hex: 0xFBD9DB) : .white)
                .shadow(color: .black.opacity(0.18), radius: 0, y: 4)
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color(hex: 0x1D2230), lineWidth: 2.5))
        }
        .offset(x: drag.width, y: drag.height * 0.2)
        .rotationEffect(.degrees(tilt))
        .gesture(
            DragGesture()
                .onChanged { drag = $0.translation }
                .onEnded { value in
                    if abs(value.translation.width) > 100 || abs(value.predictedEndTranslation.width) > 220 {
                        answer(isTrue: value.translation.width > 0)
                    }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { drag = .zero }
                }
        )
        .accessibilityElement(children: .combine)
        .accessibilityHint(L10n.text("Doğruysa sağa, yanlışsa sola kaydır"))
    }

    private func answerButton(isTrue: Bool) -> some View {
        Button { answer(isTrue: isTrue) } label: {
            Label(isTrue ? L10n.text("Doğru") : L10n.text("Yanlış"), systemImage: isTrue ? "checkmark" : "xmark")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(hex: isTrue ? 0x3EAF58 : 0xF0435A))
                    .shadow(color: .black.opacity(0.18), radius: 0, y: 3))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(hex: 0x1D2230), lineWidth: 2.5))
        }
        .buttonStyle(PressableStyle())
        .disabled(model.phase != .aiming)
    }

    private func answer(isTrue: Bool) {
        guard model.phase == .aiming else { return }
        let matches = question.answerIndex == 0
        model.resolve(correct: isTrue == matches)
    }
}
