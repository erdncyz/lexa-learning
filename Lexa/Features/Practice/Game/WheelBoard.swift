import SwiftUI

/// Harf Çarkı: anlamı verilen kelime, çarktaki harflerin üzerinden parmak kaydırılarak (ya da harflere
/// sırayla dokunularak) yazılır. Eksik harfle bırakmak ücretsizdir; üç yanlış denemede soru kaybedilir.
struct WheelBoard: View {
    let model: WordGameModel
    let question: WordGameModel.Question
    let word: Word

    private struct Tile: Identifiable {
        let id: Int
        let letter: String
    }

    private static let tries = 3

    @State private var tiles: [Tile] = []
    @State private var selected: [Int] = []
    /// İpucuyla açılan harf yerleri.
    @State private var revealed: Set<Int> = []
    @State private var finger: CGPoint?
    @State private var misses = 0
    @State private var hints = 0
    @State private var shakes: CGFloat = 0
    @State private var isWrong = false
    @State private var isFinished = false
    @State private var isSolved = false
    @State private var isTouching = false
    /// Dokunuş başladığında seçili harf sayısı ve parmağın son harfte olup olmadığı.
    @State private var startCount = 0
    @State private var startedOnLast = false

    private var target: [String] { (QuizBuilder.spelling(word)?.core ?? word.term).map(QuizBuilder.capital) }
    private var prefix: String { (QuizBuilder.spelling(word)?.prefix ?? "").trimmingCharacters(in: .whitespaces) }
    private static let ink = Color(hex: 0x1D2230)

    var body: some View {
        VStack(spacing: 12) {
            card
            slots
            HStack(spacing: 12) {
                HintButton(model: model, freeTitle: L10n.text("İpucu: bir harf aç (%@)", "\(model.hintsLeft)"),
                           disabled: isFinished || isWrong, onHint: revealLetter)
                TryDots(left: Self.tries - misses, total: Self.tries)
                    .padding(.horizontal, 12)
                    .frame(height: 30)
                    .background(Capsule().fill(.white.opacity(0.92)))
            }
            wheel
        }
        .onAppear(perform: build)
    }

    private var card: some View {
        VStack(spacing: 7) {
            PuzzleHeader(model: model, question: question)
            if let pos = word.pos, !pos.isEmpty {
                Text(pos)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: 0x6B7380))
            }
            Text(word.meaning)
                .font(LexaFont.display(26))
                .foregroundStyle(Self.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
            Text(model.kind.instruction(forward: true))
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(hex: 0x4A525C))
            PuzzleProgress(progress: model.progress).padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .gamePill(radius: 20)
    }

    // MARK: Harf yerleri

    private var slots: some View {
        let letters = target
        return GeometryReader { geo in
            let gap: CGFloat = 6
            let article: CGFloat = prefix.isEmpty ? 0 : CGFloat(prefix.count) * 12 + 22 + gap
            let side = min(48, (geo.size.width - article - gap * CGFloat(letters.count - 1)) / CGFloat(max(1, letters.count)))
            HStack(spacing: gap) {
                if !prefix.isEmpty {
                    Text(prefix)
                        .font(.custom("Newsreader", fixedSize: 21).weight(.semibold))
                        .foregroundStyle(Self.ink)
                        .padding(.horizontal, 10)
                        .frame(height: side)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(0.85)))
                }
                ForEach(letters.indices, id: \.self) { slot($0, letters: letters, side: side) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(height: 56)
        .modifier(Shake(animatableData: shakes))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(letters.indices.map { shown($0, letters: letters) ?? "_" }.joined(separator: " "))
    }

    private func shown(_ i: Int, letters: [String]) -> String? {
        if isFinished { return letters[i] }
        if selected.indices.contains(i) { return tiles.first { $0.id == selected[i] }?.letter }
        return revealed.contains(i) ? letters[i] : nil
    }

    private func slot(_ i: Int, letters: [String], side: CGFloat) -> some View {
        let letter = shown(i, letters: letters)
        let isTyped = !isFinished && selected.indices.contains(i)
        let fill: Color = isSolved ? Color(hex: 0x3EBB63) : isFinished ? Color(hex: 0xFBD9DB)
            : isTyped ? (isWrong ? Color(hex: 0xE5484D) : Color(hex: 0x3B8BEB)) : letter != nil ? Color(hex: 0xFFE89A) : .white
        let color: Color = isSolved || isTyped ? .white : isFinished ? Color(hex: 0xD63B40) : Self.ink
        return Text(letter ?? " ")
            .font(.system(size: side * 0.56, weight: .black, design: .rounded))
            .foregroundStyle(color)
            .frame(width: side, height: side)
            .background(RoundedRectangle(cornerRadius: side * 0.24, style: .continuous).fill(fill).shadow(color: .black.opacity(0.22), radius: 0, y: 3))
            .overlay(RoundedRectangle(cornerRadius: side * 0.24, style: .continuous).strokeBorder(Self.ink, lineWidth: 2.4))
            .scaleEffect(isSolved ? 1.06 : letter == nil ? 0.94 : 1)
            .animation(.spring(response: 0.26, dampingFraction: 0.55).delay(isSolved ? Double(i) * 0.05 : 0), value: letter)
            .animation(.spring(response: 0.3, dampingFraction: 0.45).delay(Double(i) * 0.05), value: isSolved)
    }

    // MARK: Çark

    private var wheel: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height, geo.size.width > 450 ? 430 : 350)
            ZStack {
                Circle()
                    .fill(Color(hex: 0xFFC93B))
                    .shadow(color: .black.opacity(0.28), radius: 0, y: 6)
                Circle().strokeBorder(Self.ink, lineWidth: 3)
                Circle()
                    .fill(RadialGradient(colors: [.white, Color(hex: 0xF0FBF8), Color(hex: 0xC4EBE3)], center: .center, startRadius: side * 0.08, endRadius: side * 0.47))
                    .overlay(Circle().strokeBorder(Self.ink, lineWidth: 2.5))
                    .padding(side * 0.036)
                Circle()
                    .strokeBorder(Color(hex: 0x3FA79A).opacity(0.28), style: StrokeStyle(lineWidth: 2, dash: [3, 8], dashPhase: 0))
                    .padding(side * 0.27)
                rope(side)
                ForEach(Array(tiles.enumerated()), id: \.element.id) { index, tile in
                    letterTile(tile, side: side).position(center(of: index, side: side))
                }
                hub(side)
                if isSolved { StarBurst(reach: side * 0.55) }
            }
            .frame(width: side, height: side)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { touch($0.location, side: side) }
                .onEnded { lift(at: $0.location, side: side) })
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.bottom, 6)
    }

    /// Seçilen harfleri birleştiren ip; ucu parmağı izler.
    private func rope(_ side: CGFloat) -> some View {
        let points = selected.compactMap { id in tiles.firstIndex { $0.id == id } }.map { center(of: $0, side: side) }
        return Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            points.dropFirst().forEach { path.addLine(to: $0) }
            if let finger, isTouching { path.addLine(to: finger) }
        }
        .stroke(LinearGradient(colors: isWrong ? [Color(hex: 0xFF8C7C), Color(hex: 0xE5484D)] : [Color(hex: 0x7CC4FF), Color(hex: 0x3B7FE0)], startPoint: .top, endPoint: .bottom),
                style: StrokeStyle(lineWidth: side * 0.05, lineCap: .round, lineJoin: .round))
        .allowsHitTesting(false)
    }

    private func letterTile(_ tile: Tile, side: CGFloat) -> some View {
        let isOn = selected.contains(tile.id)
        let d = tileSize(side)
        let colors: [Color] = isOn ? (isWrong ? [Color(hex: 0xFF9A8C), Color(hex: 0xE5484D)] : [Color(hex: 0x6CB8FF), Color(hex: 0x2F78E0)])
            : [Color(hex: 0xFFF6D6), Color(hex: 0xFFD96E)]
        return Text(tile.letter)
            .font(.system(size: d * 0.54, weight: .black, design: .rounded))
            .foregroundStyle(isOn ? .white : Self.ink)
            .frame(width: d, height: d)
            .background(Circle().fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)).shadow(color: .black.opacity(0.24), radius: 0, y: 3))
            .overlay(Circle().strokeBorder(Self.ink, lineWidth: 2.5))
            .scaleEffect(isOn ? 1.13 : 1)
            .animation(.spring(response: 0.24, dampingFraction: 0.5), value: isOn)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tile.letter)
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { typeLetter(tile.id) }
    }

    /// Ortadaki düğme: seçim yokken harfleri karıştırır, varken temizler; kelime bulununca onay işareti olur.
    private func hub(_ side: CGFloat) -> some View {
        Image(systemName: isSolved ? "checkmark" : selected.isEmpty || isTouching ? "shuffle" : "xmark")
            .font(.system(size: side * 0.062, weight: .black))
            .foregroundStyle(isSolved ? .white : Color(hex: 0x1F7F76))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: side * 0.17, height: side * 0.17)
            .background(Circle().fill(Color(hex: isSolved ? 0x3EBB63 : 0xDDF5EF)))
            .overlay(Circle().strokeBorder(Color(hex: isSolved ? 0x1F8F45 : 0x1F7F76), lineWidth: 2.2))
            .opacity(isTouching && !selected.isEmpty ? 0.25 : 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(selected.isEmpty ? L10n.text("Harfleri karıştır") : L10n.text("Seçimi temizle"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { tapHub() }
    }

    private func tileSize(_ side: CGFloat) -> CGFloat { side * (tiles.count > 7 ? 0.185 : 0.21) }

    private func center(of index: Int, side: CGFloat) -> CGPoint {
        let angle = Double(index) / Double(max(1, tiles.count)) * 2 * .pi - .pi / 2
        return CGPoint(x: side / 2 + cos(angle) * side * 0.345, y: side / 2 + sin(angle) * side * 0.345)
    }

    private func tile(at p: CGPoint, side: CGFloat) -> Int? {
        let reach = tileSize(side) * 0.6
        return tiles.indices.first { center(of: $0, side: side).distance(to: p) < reach }.map { tiles[$0].id }
    }

    // MARK: Oyun

    private func build() {
        guard tiles.isEmpty else { return }
        let letters = target
        // İlerleyen sorularda kelimede geçmeyen şaşırtma harfleri eklenir.
        let extra = min(max(0, 9 - letters.count), model.index >= 5 ? 2 : model.index >= 3 ? 1 : 0)
        let decoys = word.lang.alphabet.compactMap { $0.first.map(QuizBuilder.capital) }.filter { $0 != "ß" && !letters.contains($0) }.shuffled().prefix(extra)
        var mixed = letters + decoys
        for _ in 0..<8 where Array(mixed.prefix(letters.count)) == letters { mixed.shuffle() }
        tiles = mixed.enumerated().map { Tile(id: $0.offset, letter: $0.element) }
    }

    private var canPlay: Bool { !isFinished && !isWrong && model.phase == .aiming }

    private func touch(_ p: CGPoint, side: CGFloat) {
        guard canPlay else { return }
        let id = tile(at: p, side: side)
        if !isTouching {
            isTouching = true
            startCount = selected.count
            startedOnLast = id != nil && id == selected.last
        }
        finger = p
        guard let id else { return }
        if let at = selected.firstIndex(of: id) {
            // Parmak bir önceki harfe dönerse son harf bırakılır.
            if at == selected.count - 2 {
                selected.removeLast()
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            }
        } else if selected.count < target.count {
            selected.append(id)
            model.markStarted()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    private func lift(at p: CGPoint, side: CGFloat) {
        guard isTouching else { return }
        isTouching = false
        finger = nil
        guard canPlay else { return }
        let added = selected.count - startCount
        if selected.count == target.count {
            check()
        } else if added >= 2 {
            // Eksik kelime: hak gitmez, harfler bırakılır.
            clear()
        } else if added == 0 {
            if startedOnLast { selected.removeLast() } else if tile(at: p, side: side) == nil { tapHub() }
        }
    }

    private func tapHub() {
        guard canPlay else { return }
        if selected.isEmpty {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { tiles.shuffle() }
        } else {
            clear()
        }
    }

    /// VoiceOver ile harf harf yazma.
    private func typeLetter(_ id: Int) {
        guard canPlay else { return }
        if selected.last == id {
            selected.removeLast()
        } else if !selected.contains(id), selected.count < target.count {
            selected.append(id)
            model.markStarted()
            if selected.count == target.count { check() }
        }
    }

    private func clear() {
        withAnimation(.easeOut(duration: 0.15)) { selected = [] }
    }

    private func check() {
        let attempt = selected.compactMap { id in tiles.first { $0.id == id }?.letter }
        if attempt == target {
            isFinished = true
            isSolved = true
            model.speak(word.term)
            model.resolve(correct: true, bonus: max(0, (Self.tries - misses) * 40 - hints * 30))
            return
        }
        misses += 1
        isWrong = true
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        withAnimation(.linear(duration: 0.4)) { shakes += 1 }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(520))
            isWrong = false
            selected = []
            if misses >= Self.tries {
                isFinished = true
                model.resolve(correct: false)
            }
        }
    }

    private func revealLetter() {
        guard let next = target.indices.first(where: { !revealed.contains($0) }) else { return }
        hints += 1
        selected = []
        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { _ = revealed.insert(next) }
    }
}
