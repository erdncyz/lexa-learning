import SwiftUI

/// Hafıza Kartları: kelime ve anlam kartları kapalı durur, iki kart çevrilerek eşler bulunur.
/// Başta kartlar kısa süre açık gösterilir. Her eş puan getirir; deneme hakkı bitince tablo kaybedilir.
struct MemoryBoard: View {
    let model: WordGameModel
    let question: WordGameModel.Question

    private struct Card: Identifiable {
        let id: Int
        let pair: Int
        let isTerm: Bool
        let text: String
    }

    @State private var cards: [Card] = []
    @State private var faceUp: Set<Int> = []
    @State private var matched: Set<Int> = []
    @State private var picks: [Int] = []
    @State private var mismatched: Set<Int> = []
    @State private var misses = 0
    @State private var isDealt = false
    @State private var isPeeking = true
    @State private var isLocked = true
    @State private var isLost = false

    private var allowed: Int { question.words.count <= 4 ? 6 : 9 }

    /// Tablo kaybedilince eşler aynı renkte çerçevelenir (yeşil, bulunan eşlerin rengidir; burada kullanılmaz).
    private static let pairColors: [UInt32] = [0xE4558F, 0x3B8BEB, 0xEBA312, 0x12A5AE, 0x8564E0, 0xE86A33]

    var body: some View {
        VStack(spacing: 12) {
            header
            table
            HintButton(model: model, freeTitle: L10n.text("Kartlara göz at (%@)", "\(model.hintsLeft)"),
                       disabled: isLocked) {
                Task { @MainActor in
                    isLocked = true
                    await peek(seconds: 1.3)
                    isLocked = false
                }
            }
            // Sonuç rozeti bu düğmenin yerinde belirir.
            .opacity(model.feedback == nil ? 1 : 0)
        }
        .task { await deal() }
    }

    private var header: some View {
        VStack(spacing: 8) {
            PuzzleHeader(model: model, question: question)
                .overlay(alignment: .trailing) { TryDots(left: allowed - misses, total: allowed) }
            Text(isPeeking ? L10n.text("Kartların yerini aklında tut!") : model.kind.instruction(forward: true))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: 0x1D2230))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: isPeeking)
            PuzzleProgress(progress: model.progress + Double(matched.count) / Double(max(1, question.words.count * model.total)))
                .animation(.easeOut(duration: 0.3), value: matched.count)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .gamePill(radius: 20)
    }

    // MARK: Kartlar

    private var table: some View {
        GeometryReader { geo in
            let hasHost = cards.count == 8
            let rows = hasHost ? 3 : max(1, (cards.count + 2) / 3), gap: CGFloat = 10
            let width = (geo.size.width - gap * 2) / 3
            let height = min((geo.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows), width * 1.32)
            let size = CGSize(width: width, height: max(40, height))
            VStack(spacing: gap) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<3, id: \.self) { column in
                            let cell = row * 3 + column
                            if hasHost, cell == 4 {
                                host(size)
                            } else {
                                let index = hasHost && cell > 4 ? cell - 1 : cell
                                if cards.indices.contains(index) { cardView(cards[index], size: size) } else { Color.clear.frame(width: size.width, height: size.height) }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Dört çiftlik tabloda ortadaki boş yerde oyunu izleyen yaratık.
    private func host(_ size: CGSize) -> some View {
        Image(uiImage: GameArt.creature(2, dizzy: !mismatched.isEmpty))
            .resizable()
            .scaledToFit()
            .frame(width: size.width * 0.72)
            .scaleEffect(matched.count == question.words.count ? 1.15 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.4), value: matched.count)
            .frame(width: size.width, height: size.height)
            .accessibilityHidden(true)
    }

    private func cardView(_ card: Card, size: CGSize) -> some View {
        let isUp = faceUp.contains(card.id), isMatched = matched.contains(card.pair)
        return Button { tap(card) } label: {
            TurningCard(angle: isUp ? 180 : 0) {
                face(card, size: size)
            } back: {
                Image(uiImage: GameArt.cardBack(size: size))
                    .shadow(color: .black.opacity(0.25), radius: 0, y: 4)
            }
            .frame(width: size.width, height: size.height)
        }
        .buttonStyle(PressableStyle())
        .animation(.easeInOut(duration: 0.38).delay(isPeeking ? Double(card.id) * 0.035 : 0), value: isUp)
        .modifier(Shake(animatableData: mismatched.contains(card.id) ? 1 : 0))
        .animation(.linear(duration: 0.35), value: mismatched)
        .scaleEffect(isMatched && !isLost ? 0.94 : 1)
        .animation(.spring(response: 0.35, dampingFraction: 0.45), value: isMatched)
        .overlay { if isMatched { StarBurst(reach: size.width * 0.75) } }
        .rotationEffect(.degrees(isDealt ? 0 : 24))
        .offset(y: isDealt ? 0 : -640)
        .animation(.spring(response: 0.5, dampingFraction: 0.78).delay(Double(card.id) * 0.045), value: isDealt)
        .zIndex(isMatched ? 1 : 0)
        .accessibilityLabel(isUp ? card.text : L10n.text("Kapalı kart %@", "\(card.id + 1)"))
        .accessibilityAddTraits(isMatched ? .isSelected : [])
    }

    private func face(_ card: Card, size: CGSize) -> some View {
        let isMatched = matched.contains(card.pair)
        let ring = ringColor(card)
        let room = size.width - 30
        return VStack(spacing: 5) {
            Image(systemName: isMatched ? "checkmark.circle.fill" : (card.isTerm ? "character.book.closed.fill" : "lightbulb.fill"))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(ring)
            if card.isTerm {
                Text(card.text)
                    .font(.custom("Newsreader", fixedSize: BoardText.size(card.text, width: room, base: size.width > 140 ? 27 : 21, font: BoardText.serif)).weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            } else {
                Text(card.text)
                    .font(.system(size: BoardText.size(card.text, width: room, base: size.width > 140 ? 19 : 15) { WordGameScene.roundedFont(size: $0, weight: .bold) }, weight: .bold, design: .rounded))
                    .lineLimit(5)
                    .minimumScaleFactor(0.55)
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Color(hex: 0x1D2230))
        .padding(.horizontal, 7)
        .padding(.vertical, 8)
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(isMatched ? Color(hex: 0xE4F8E9) : (card.isTerm ? Color(hex: 0xF3F9FF) : Color(hex: 0xFFF9EC)))
            .shadow(color: .black.opacity(0.25), radius: 0, y: 4))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(ring, lineWidth: 4))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color(hex: 0x2A1B5E), lineWidth: 1.5))
    }

    private func ringColor(_ card: Card) -> Color {
        if matched.contains(card.pair) { return Color(hex: 0x2FB45A) }
        if mismatched.contains(card.id) { return Color(hex: 0xE5484D) }
        if isLost { return Color(hex: Self.pairColors[card.pair % Self.pairColors.count]) }
        return card.isTerm ? Color(hex: 0x3B8BEB) : Color(hex: 0xF09A1A)
    }

    // MARK: Oyun

    private func deal() async {
        guard cards.isEmpty else { return }
        let deck = question.words.enumerated().flatMap { pair, word in
            [(pair, true, word.term), (pair, false, word.meaning)]
        }.shuffled()
        cards = deck.enumerated().map { Card(id: $0.offset, pair: $0.element.0, isTerm: $0.element.1, text: $0.element.2) }
        try? await Task.sleep(for: .milliseconds(80))
        isDealt = true
        try? await Task.sleep(for: .milliseconds(850))
        await peek(seconds: cards.count > 8 ? 3.6 : 2.6)
        isLocked = false
    }

    /// Bütün kartları kısa süre gösterip kapatır.
    private func peek(seconds: Double) async {
        isPeeking = true
        faceUp = Set(cards.map(\.id))
        try? await Task.sleep(for: .seconds(seconds))
        faceUp = Set(cards.filter { matched.contains($0.pair) || picks.contains($0.id) }.map(\.id))
        try? await Task.sleep(for: .milliseconds(450))
        isPeeking = false
    }

    private func tap(_ card: Card) {
        guard !isLocked, !faceUp.contains(card.id), model.phase == .aiming else { return }
        model.markStarted()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        faceUp.insert(card.id)
        picks.append(card.id)
        guard picks.count == 2 else { return }
        let pair = (cards[picks[0]], cards[picks[1]])
        picks = []
        isLocked = true
        Task { @MainActor in await judge(pair.0, pair.1) }
    }

    private func judge(_ a: Card, _ b: Card) async {
        try? await Task.sleep(for: .milliseconds(430))
        guard a.pair == b.pair else {
            misses += 1
            mismatched = [a.id, b.id]
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            try? await Task.sleep(for: .milliseconds(800))
            mismatched = []
            if misses >= allowed {
                isLost = true
                faceUp = Set(cards.map(\.id))
                model.resolve(correct: false)
            } else {
                faceUp.subtract([a.id, b.id])
                isLocked = false
            }
            return
        }
        matched.insert(a.pair)
        model.addPoints(50)
        model.speak(question.words[a.pair].term)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        guard matched.count == question.words.count else {
            isLocked = false
            return
        }
        try? await Task.sleep(for: .milliseconds(750))
        model.resolve(correct: true, bonus: (allowed - misses) * 15)
    }
}

/// Dikey eksende dönen kart: 90 dereceye kadar arkası, sonrasında yüzü görünür.
private struct TurningCard<Front: View, Back: View>: View, Animatable {
    var angle: Double
    let front: Front
    let back: Back

    init(angle: Double, @ViewBuilder front: () -> Front, @ViewBuilder back: () -> Back) {
        self.angle = angle
        self.front = front()
        self.back = back()
    }

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            back.opacity(angle < 90 ? 1 : 0)
            front.rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0)).opacity(angle < 90 ? 0 : 1)
        }
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        // Dönerken kart masadan hafifçe kalkar.
        .scaleEffect(1 + 0.08 * sin(angle / 180 * .pi))
    }
}
